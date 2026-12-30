#include "benchmark.h"

#include <algorithm>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <exception>
#include <fcntl.h>
#include <mutex>
#include <pthread.h>
#include <string>
#include <thread>
#include <unistd.h>
#include <utility>
#include <vector>

#include "core/cdi_json.h"

#ifndef O_DIRECT
#define O_DIRECT 0
#endif

namespace diskinfo {
namespace {

using SteadyClock = std::chrono::steady_clock;

constexpr uint64_t kAlignment = 4096;
constexpr uint64_t kMiB = 1024 * 1024;
constexpr uint64_t kGiB = 1024 * kMiB;
constexpr uint64_t kFillChunk = kMiB;
constexpr int kMaxSpecs = 8;
constexpr int kMaxWorkers = 512;
constexpr int kMaxBlockBytes = 16 * 1024 * 1024;

enum class JobState {
  kIdle,
  kRunning,
  kCompleted,
  kCancelled,
  kError,
};

enum class JobPhase {
  kIdle,
  kFill,
  kFlush,
  kWarmup,
  kRun,
  kInterval,
  kCleanup,
  kDone,
  kCancelled,
  kError,
};

const char* StateName(JobState state) {
  switch (state) {
    case JobState::kIdle:
      return "idle";
    case JobState::kRunning:
      return "running";
    case JobState::kCompleted:
      return "completed";
    case JobState::kCancelled:
      return "cancelled";
    case JobState::kError:
      return "error";
  }
  return "idle";
}

const char* PhaseName(JobPhase phase) {
  switch (phase) {
    case JobPhase::kIdle:
      return "idle";
    case JobPhase::kFill:
      return "fill";
    case JobPhase::kFlush:
      return "flush";
    case JobPhase::kWarmup:
      return "warmup";
    case JobPhase::kRun:
      return "run";
    case JobPhase::kInterval:
      return "interval";
    case JobPhase::kCleanup:
      return "cleanup";
    case JobPhase::kDone:
      return "done";
    case JobPhase::kCancelled:
      return "cancelled";
    case JobPhase::kError:
      return "error";
  }
  return "idle";
}

struct TestSpec {
  bool random = false;
  uint32_t blockBytes = 4096;
  int queue = 1;
  int threads = 1;

  int Workers() const {
    return queue * threads;
  }
};

struct Job {
  int fd = -1;
  uint64_t fileSizeBytes = 0;
  int testCount = 3;
  int measureSeconds = 5;
  int intervalSeconds = 5;
  std::string cleanupPath;
  std::vector<TestSpec> specs;
};

// Best-effort durability for the directory entry created/deleted by a
// benchmark. A clean filesystem unmount remains the only complete guarantee;
// this reduces the window in which a forced USB detach can lose metadata.
void SyncParentDirectory(const std::string& path) {
  if (path.empty()) {
    return;
  }
  std::string parent(".");
  const size_t slash = path.find_last_of('/');
  if (slash == 0) {
    parent = "/";
  } else if (slash != std::string::npos) {
    parent = path.substr(0, slash);
  }
  const int dirFd = open(parent.c_str(), O_RDONLY | O_DIRECTORY);
  if (dirFd >= 0) {
    fsync(dirFd);
    close(dirFd);
  }
}

// Removes the temporary file on every path out of the benchmark, including
// cancellation and errors. The ArkTS side usually unlinks it much earlier;
// this second attempt also covers a backgrounded page whose polling timer has
// been suspended.
struct PathCleanup {
  explicit PathCleanup(std::string value) : path(std::move(value)) {
  }

  void Disarm() {
    path.clear();
  }

  ~PathCleanup() {
    if (!path.empty()) {
      unlink(path.c_str());
      SyncParentDirectory(path);
    }
  }

  std::string path;
};

struct ResultSlot {
  bool valid = false;
  double throughput = 0.0;
  double iops = 0.0;
  double latencyUs = 0.0;
};

struct RunOutcome {
  bool ok = false;
  bool cancelled = false;
  int error = 0;
  uint64_t bytes = 0;
  uint64_t ops = 0;
  int64_t latencyNs = 0;
  int requestedWorkers = 0;
  int effectiveWorkers = 0;
};

int64_t MillisecondsBetween(SteadyClock::time_point from,
                            SteadyClock::time_point to) {
  return std::chrono::duration_cast<std::chrono::milliseconds>(to - from)
      .count();
}

std::string ErrnoText(const char* action, int error) {
  char buffer[256];
  const char* description = std::strerror(error);
  if (description == nullptr) {
    description = "unknown error";
  }
  std::snprintf(buffer, sizeof(buffer), "%s: %s (%d)", action, description,
                error);
  return std::string(buffer);
}

bool ParseUint(const std::string& token, uint64_t minValue, uint64_t maxValue,
               uint64_t* value) {
  if (token.empty()) {
    return false;
  }
  uint64_t parsed = 0;
  for (char c : token) {
    if (c < '0' || c > '9') {
      return false;
    }
    parsed = parsed * 10 + static_cast<uint64_t>(c - '0');
    if (parsed > maxValue) {
      return false;
    }
  }
  if (parsed < minValue) {
    return false;
  }
  *value = parsed;
  return true;
}

bool ParseSpecEntry(const std::string& entry, TestSpec* spec) {
  std::string fields[4];
  size_t start = 0;
  for (int i = 0; i < 4; ++i) {
    const size_t comma = entry.find(',', start);
    if (i < 3) {
      if (comma == std::string::npos) {
        return false;
      }
      fields[i] = entry.substr(start, comma - start);
      start = comma + 1;
    } else {
      if (comma != std::string::npos) {
        return false;
      }
      fields[i] = entry.substr(start);
    }
  }

  uint64_t random = 0;
  uint64_t block = 0;
  uint64_t queue = 0;
  uint64_t threads = 0;
  if (!ParseUint(fields[0], 0, 1, &random) ||
      !ParseUint(fields[1], kAlignment, kMaxBlockBytes, &block) ||
      !ParseUint(fields[2], 1, 32, &queue) ||
      !ParseUint(fields[3], 1, 16, &threads)) {
    return false;
  }
  if ((block & (block - 1)) != 0 || block % kAlignment != 0) {
    return false;
  }
  if (queue * threads == 0 || queue * threads > kMaxWorkers) {
    return false;
  }

  spec->random = random != 0;
  spec->blockBytes = static_cast<uint32_t>(block);
  spec->queue = static_cast<int>(queue);
  spec->threads = static_cast<int>(threads);
  return true;
}

bool ParseSpecs(const std::string& text, std::vector<TestSpec>* specs,
                std::string* error) {
  specs->clear();
  if (text.empty()) {
    *error = "no test specifications";
    return false;
  }
  size_t start = 0;
  while (start <= text.size()) {
    const size_t semicolon = text.find(';', start);
    const std::string entry =
        text.substr(start, semicolon == std::string::npos
                               ? std::string::npos
                               : semicolon - start);
    if (entry.empty()) {
      if (semicolon == std::string::npos) {
        break;
      }
      *error = "empty test specification";
      return false;
    }
    TestSpec spec;
    if (!ParseSpecEntry(entry, &spec)) {
      *error = "invalid test specification: " + entry;
      return false;
    }
    if (static_cast<int>(specs->size()) >= kMaxSpecs) {
      *error = "too many test specifications";
      return false;
    }
    specs->push_back(spec);
    if (semicolon == std::string::npos) {
      break;
    }
    start = semicolon + 1;
  }
  if (specs->empty()) {
    *error = "no test specifications";
    return false;
  }
  return true;
}

uint64_t NextRandom(uint64_t* state) {
  uint64_t x = *state;
  x ^= x >> 12;
  x ^= x << 25;
  x ^= x >> 27;
  *state = x;
  return x * 2685821657736338717ULL;
}

void FillPattern(void* buffer, size_t bytes, uint64_t seed) {
  auto* out = static_cast<uint8_t*>(buffer);
  uint64_t state = seed == 0 ? 0x9e3779b97f4a7c15ULL : seed;
  size_t index = 0;
  while (index < bytes) {
    const uint64_t value = NextRandom(&state);
    for (int shift = 0; shift < 64 && index < bytes; shift += 8) {
      out[index++] = static_cast<uint8_t>((value >> shift) & 0xff);
    }
  }
}

bool ReadOrWrite(int fd, bool write, void* buffer, size_t bytes,
                 uint64_t offset) {
  size_t done = 0;
  while (done < bytes) {
    ssize_t n;
    do {
      if (write) {
        n = pwrite(fd, static_cast<uint8_t*>(buffer) + done, bytes - done,
                   static_cast<off_t>(offset + done));
      } else {
        n = pread(fd, static_cast<uint8_t*>(buffer) + done, bytes - done,
                  static_cast<off_t>(offset + done));
      }
    } while (n < 0 && errno == EINTR);
    if (n < 0) {
      return false;
    }
    if (n == 0) {
      errno = EIO;
      return false;
    }
    done += static_cast<size_t>(n);
  }
  return true;
}

struct StartGate {
  std::mutex mutex;
  std::condition_variable condition;
  int ready = 0;
  bool go = false;
};

struct WorkerContext {
  int fd = -1;
  bool write = false;
  bool random = false;
  uint32_t blockBytes = 0;
  uint64_t fileSizeBytes = 0;
  SteadyClock::time_point deadline;
  const std::atomic<bool>* cancel = nullptr;
  std::atomic<int>* error = nullptr;
  StartGate* gate = nullptr;
  int index = 0;
  int workerCount = 1;
  uint64_t seed = 0;
  uint64_t bytes = 0;
  uint64_t ops = 0;
  int64_t latencyNs = 0;
};

void* IoThreadMain(void* raw) {
  WorkerContext* context = static_cast<WorkerContext*>(raw);
  {
    std::unique_lock<std::mutex> lock(context->gate->mutex);
    ++context->gate->ready;
    context->gate->condition.notify_all();
    context->gate->condition.wait(lock, [context]() {
      return context->gate->go;
    });
  }

  void* buffer = nullptr;
  if (posix_memalign(&buffer, kAlignment, context->blockBytes) != 0 ||
      buffer == nullptr) {
    int expected = 0;
    context->error->compare_exchange_strong(expected, ENOMEM);
    return nullptr;
  }
  FillPattern(buffer, context->blockBytes, context->seed);

  const uint64_t blocks = context->fileSizeBytes / context->blockBytes;
  if (blocks == 0) {
    std::free(buffer);
    int expected = 0;
    context->error->compare_exchange_strong(expected, EINVAL);
    return nullptr;
  }

  uint64_t rangeStart = (blocks * static_cast<uint64_t>(context->index)) /
                        static_cast<uint64_t>(context->workerCount);
  uint64_t rangeEnd = (blocks * static_cast<uint64_t>(context->index + 1)) /
                      static_cast<uint64_t>(context->workerCount);
  if (rangeStart >= rangeEnd) {
    rangeStart = static_cast<uint64_t>(context->index) % blocks;
    rangeEnd = rangeStart + 1;
  }
  uint64_t cursor = rangeStart;
  uint64_t randomState = context->seed | 1ULL;

  while (!context->cancel->load(std::memory_order_relaxed)) {
    if (context->error->load(std::memory_order_relaxed) != 0) {
      break;
    }
    const SteadyClock::time_point now = SteadyClock::now();
    if (now >= context->deadline) {
      break;
    }

    uint64_t blockIndex;
    if (context->random) {
      blockIndex = NextRandom(&randomState) % blocks;
    } else {
      blockIndex = cursor;
      ++cursor;
      if (cursor >= rangeEnd) {
        cursor = rangeStart;
      }
    }
    const uint64_t offset = blockIndex * context->blockBytes;
    const bool ok = ReadOrWrite(context->fd, context->write, buffer,
                                context->blockBytes, offset);
    const SteadyClock::time_point after = SteadyClock::now();
    if (!ok) {
      int expected = 0;
      context->error->compare_exchange_strong(expected,
                                              errno == 0 ? EIO : errno);
      break;
    }
    ++context->ops;
    context->bytes += context->blockBytes;
    context->latencyNs +=
        std::chrono::duration_cast<std::chrono::nanoseconds>(after - now)
            .count();
  }

  std::free(buffer);
  return nullptr;
}

RunOutcome ExecuteRun(const Job& job, const TestSpec& spec, bool write,
                      int workerLimit, const std::atomic<bool>& cancel) {
  RunOutcome outcome;
  outcome.requestedWorkers = spec.Workers();
  const int target =
      std::max(1, std::min(outcome.requestedWorkers, workerLimit));

  StartGate gate;
  std::atomic<int> ioError{0};
  std::vector<WorkerContext> contexts(static_cast<size_t>(target));
  std::vector<pthread_t> threads(static_cast<size_t>(target));
  for (int i = 0; i < target; ++i) {
    WorkerContext& context = contexts[static_cast<size_t>(i)];
    context.fd = job.fd;
    context.write = write;
    context.random = spec.random;
    context.blockBytes = spec.blockBytes;
    context.fileSizeBytes = job.fileSizeBytes;
    context.cancel = &cancel;
    context.error = &ioError;
    context.gate = &gate;
    context.seed =
        (static_cast<uint64_t>(i) + 1) * 0x9e3779b97f4a7c15ULL ^
        static_cast<uint64_t>(SteadyClock::now().time_since_epoch().count());
  }

  pthread_attr_t attributes;
  const int attrError = pthread_attr_init(&attributes);
  if (attrError != 0) {
    outcome.error = attrError;
    return outcome;
  }
  const int stackError = pthread_attr_setstacksize(&attributes, 256 * 1024);
  if (stackError != 0) {
    pthread_attr_destroy(&attributes);
    outcome.error = stackError;
    return outcome;
  }

  int created = 0;
  for (int i = 0; i < target; ++i) {
    const int result =
        pthread_create(&threads[static_cast<size_t>(i)], &attributes,
                       IoThreadMain, &contexts[static_cast<size_t>(i)]);
    if (result != 0) {
      outcome.error = result;
      break;
    }
    ++created;
  }
  pthread_attr_destroy(&attributes);

  if (created == 0) {
    outcome.ok = false;
    if (outcome.error == 0) {
      outcome.error = EAGAIN;
    }
    return outcome;
  }

  {
    std::unique_lock<std::mutex> lock(gate.mutex);
    for (int i = 0; i < created; ++i) {
      WorkerContext& context = contexts[static_cast<size_t>(i)];
      context.index = i;
      context.workerCount = created;
    }
    gate.condition.wait(lock, [&gate, created]() {
      return gate.ready >= created;
    });
    const SteadyClock::time_point start = SteadyClock::now();
    const SteadyClock::time_point deadline =
        cancel.load(std::memory_order_relaxed)
            ? start
            : start + std::chrono::seconds(job.measureSeconds);
    for (int i = 0; i < created; ++i) {
      contexts[static_cast<size_t>(i)].deadline = deadline;
    }
    gate.go = true;
    gate.condition.notify_all();
  }

  for (int i = 0; i < created; ++i) {
    pthread_join(threads[static_cast<size_t>(i)], nullptr);
  }

  outcome.effectiveWorkers = created;
  for (int i = 0; i < created; ++i) {
    const WorkerContext& context = contexts[static_cast<size_t>(i)];
    outcome.bytes += context.bytes;
    outcome.ops += context.ops;
    outcome.latencyNs += context.latencyNs;
  }
  const int ioErr = ioError.load(std::memory_order_relaxed);
  outcome.cancelled = cancel.load(std::memory_order_relaxed);
  if (ioErr != 0) {
    outcome.ok = false;
    outcome.error = ioErr;
  } else {
    outcome.ok = true;
  }
  return outcome;
}

class BenchmarkManager {
 public:
  BenchmarkManager() = default;

  std::string Start(int fd, uint64_t fileSizeBytes, int testCount,
                    int measureSeconds, int intervalSeconds,
                    const std::string& specText,
                    const std::string& cleanupPath,
                    const std::string& openPath) {
    std::lock_guard<std::mutex> startLock(startMutex_);

    std::vector<TestSpec> specs;
    std::string error;
    if (!ParseSpecs(specText, &specs, &error)) {
      return ErrorJson(error);
    }
    if (fd < 0) {
      return ErrorJson("invalid file descriptor");
    }
    if (fileSizeBytes < kMiB || fileSizeBytes > 64 * kGiB ||
        fileSizeBytes % kAlignment != 0) {
      return ErrorJson(
          "test size must be between 1 MiB and 64 GiB and aligned to 4 KiB");
    }
    if (testCount < 1 || testCount > 9) {
      return ErrorJson("test count must be between 1 and 9");
    }
    if (measureSeconds < 1 || measureSeconds > 120) {
      return ErrorJson("measure time must be between 1 and 120 seconds");
    }
    if (intervalSeconds < 0 || intervalSeconds > 300) {
      return ErrorJson("interval must be between 0 and 300 seconds");
    }
    if (static_cast<int>(specs.size()) > kMaxSpecs) {
      return ErrorJson("too many test specifications");
    }
    for (const TestSpec& spec : specs) {
      if (fileSizeBytes < spec.blockBytes) {
        return ErrorJson("test size must be at least one test block");
      }
    }

    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (state_ == JobState::kRunning) {
        return ErrorJson("another benchmark is already running");
      }
    }

    // Prefer a native O_DIRECT open on the resolved path. HarmonyOS's
    // OpenMode.UNCACHE does not necessarily expose O_DIRECT to fcntl, and on
    // internal storage a buffered 4K random run can hit cache at many GB/s.
    // Fall back to the descriptor supplied by ArkTS when O_DIRECT is not
    // supported by the filesystem.
    int duplicate = -1;
    bool openedDirect = false;
    if (O_DIRECT != 0 && !openPath.empty()) {
      duplicate = open(openPath.c_str(), O_RDWR | O_DIRECT);
    }
    if (duplicate >= 0) {
      openedDirect = true;
    } else {
      duplicate = dup(fd);
      if (duplicate < 0) {
        return ErrorJson(ErrnoText("could not duplicate test file", errno));
      }
    }
    const int descriptorFlags = fcntl(duplicate, F_GETFD);
    if (descriptorFlags >= 0) {
      fcntl(duplicate, F_SETFD, descriptorFlags | FD_CLOEXEC);
    }
    const int statusFlags = fcntl(duplicate, F_GETFL);
    const bool directIo = openedDirect ||
                          (statusFlags >= 0 && (statusFlags & O_DIRECT) != 0);

    Job job;
    job.fd = duplicate;
    job.fileSizeBytes = fileSizeBytes;
    job.testCount = testCount;
    job.measureSeconds = measureSeconds;
    job.intervalSeconds = intervalSeconds;
    job.cleanupPath = cleanupPath;
    job.specs = specs;

    cancel_.store(false, std::memory_order_release);
    {
      std::lock_guard<std::mutex> lock(mutex_);
      state_ = JobState::kRunning;
      phase_ = JobPhase::kFill;
      error_.clear();
      specs_ = specs;
      fileSizeBytes_ = fileSizeBytes;
      testCount_ = testCount;
      intervalSeconds_ = intervalSeconds;
      measureSeconds_ = measureSeconds;
      totalTests_ = static_cast<int>(specs.size()) * 2;
      completedTests_ = 0;
      currentTestIndex_ = -1;
      currentWrite_ = false;
      currentRun_ = 0;
      fillBytes_.store(0, std::memory_order_relaxed);
      jobStarted_ = SteadyClock::now();
      phaseStarted_ = jobStarted_;
      phaseDurationMs_ = 0;
      plannedMs_ = 0;
      results_.assign(static_cast<size_t>(totalTests_), ResultSlot());
      requestedWorkers_ = MaxWorkers(specs);
      effectiveWorkers_ = 0;
      degraded_ = false;
      degradedRequestedWorkers_ = 0;
      degradedEffectiveWorkers_ = 0;
      directIo_ = directIo;
      activeCleanupPath_ = cleanupPath;
    }

    PathCleanup cleanupGuard(cleanupPath);
    try {
      std::thread(&BenchmarkManager::RunJob, this, std::move(job)).detach();
      cleanupGuard.Disarm();
    } catch (const std::exception& exception) {
      FinishJob(duplicate, JobState::kError, JobPhase::kError,
                std::string("could not start benchmark thread: ") +
                    exception.what());
      return ErrorJson("could not start benchmark thread");
    }
    return "{\"ok\":true}";
  }

  std::string StatusJson() {
    std::lock_guard<std::mutex> lock(mutex_);
    const SteadyClock::time_point now = SteadyClock::now();
    const int64_t elapsedMs =
        state_ == JobState::kIdle ? 0 : MillisecondsBetween(jobStarted_, now);
    int64_t phaseElapsedMs = 0;
    if (state_ == JobState::kRunning) {
      phaseElapsedMs = MillisecondsBetween(phaseStarted_, now);
      if (phaseDurationMs_ > 0 && phaseElapsedMs > phaseDurationMs_) {
        phaseElapsedMs = phaseDurationMs_;
      }
      if (phaseElapsedMs < 0) {
        phaseElapsedMs = 0;
      }
    }
    double progress = 0.0;
    if (state_ == JobState::kCompleted) {
      progress = 1.0;
    } else if (state_ == JobState::kRunning && plannedMs_ > 0) {
      progress = static_cast<double>(elapsedMs) /
                 static_cast<double>(plannedMs_);
      progress = std::max(0.0, std::min(0.999, progress));
    } else if (state_ == JobState::kCancelled ||
               state_ == JobState::kError) {
      if (plannedMs_ > 0) {
        progress = static_cast<double>(elapsedMs) /
                   static_cast<double>(plannedMs_);
        progress = std::max(0.0, std::min(0.999, progress));
      }
    }
    const uint64_t filled =
        fillBytes_.load(std::memory_order_relaxed);
    const double fillProgress =
        fileSizeBytes_ == 0
            ? 0.0
            : (state_ == JobState::kCompleted
                   ? 1.0
                   : std::min(1.0, static_cast<double>(filled) /
                                       static_cast<double>(fileSizeBytes_)));

    std::string out;
    out.reserve(2048);
    out += "{\"state\":\"";
    out += StateName(state_);
    out += "\",\"phase\":\"";
    out += PhaseName(phase_);
    out += "\",\"error\":\"";
    out += cdi::JsonEscape(error_);
    out += "\",\"testIndex\":";
    out += std::to_string(currentTestIndex_);
    out += ",\"direction\":\"";
    out += currentWrite_ ? "write" : (currentTestIndex_ >= 0 ? "read" : "");
    out += "\",\"run\":";
    out += std::to_string(currentRun_);
    out += ",\"testCount\":";
    out += std::to_string(testCount_);
    out += ",\"totalTests\":";
    out += std::to_string(totalTests_);
    out += ",\"completedTests\":";
    out += std::to_string(completedTests_);
    out += ",\"specCount\":";
    out += std::to_string(specs_.size());
    out += ",\"fileSizeBytes\":";
    out += std::to_string(fileSizeBytes_);
    out += ",\"fillBytes\":";
    out += std::to_string(filled);
    out += ",\"fillProgress\":";
    out += FormatDouble(fillProgress, 4);
    out += ",\"progress\":";
    out += FormatDouble(progress, 4);
    out += ",\"elapsedMs\":";
    out += std::to_string(elapsedMs);
    out += ",\"phaseElapsedMs\":";
    out += std::to_string(phaseElapsedMs);
    out += ",\"phaseDurationMs\":";
    out += std::to_string(phaseDurationMs_);
    out += ",\"plannedMs\":";
    out += std::to_string(plannedMs_);
    out += ",\"requestedWorkers\":";
    out += std::to_string(requestedWorkers_);
    out += ",\"effectiveWorkers\":";
    out += std::to_string(effectiveWorkers_);
    out += ",\"degraded\":";
    out += degraded_ ? "true" : "false";
    out += ",\"degradedRequestedWorkers\":";
    out += std::to_string(degradedRequestedWorkers_);
    out += ",\"degradedEffectiveWorkers\":";
    out += std::to_string(degradedEffectiveWorkers_);
    out += ",\"directIo\":";
    out += directIo_ ? "true" : "false";
    out += ",\"results\":[";
    for (size_t i = 0; i < results_.size(); ++i) {
      if (i > 0) {
        out += ",";
      }
      const ResultSlot& result = results_[i];
      const bool write = i >= specs_.size();
      const size_t specIndex = write ? i - specs_.size() : i;
      out += "{\"index\":";
      out += std::to_string(i);
      out += ",\"specIndex\":";
      out += std::to_string(specIndex);
      out += ",\"direction\":\"";
      out += write ? "write" : "read";
      out += "\",\"valid\":";
      out += result.valid ? "true" : "false";
      out += ",\"throughputBytesPerSecond\":";
      out += FormatDouble(result.throughput, 3);
      out += ",\"iops\":";
      out += FormatDouble(result.iops, 3);
      out += ",\"latencyUs\":";
      out += FormatDouble(result.latencyUs, 3);
      out += "}";
    }
    out += "]}";
    return out;
  }

  void Cancel() {
    cancel_.store(true, std::memory_order_release);
  }

 private:
  static std::string ErrorJson(const std::string& message) {
    return "{\"ok\":false,\"message\":\"" + cdi::JsonEscape(message) + "\"}";
  }

  static std::string FormatDouble(double value, int precision) {
    char buffer[64];
    std::snprintf(buffer, sizeof(buffer), "%.*f", precision, value);
    return std::string(buffer);
  }

  static int MaxWorkers(const std::vector<TestSpec>& specs) {
    int maxWorkers = 0;
    for (const TestSpec& spec : specs) {
      maxWorkers = std::max(maxWorkers, spec.Workers());
    }
    return maxWorkers;
  }

  void BeginPhase(JobPhase phase, int testIndex, bool write, int run,
                  int64_t durationMs) {
    std::lock_guard<std::mutex> lock(mutex_);
    phase_ = phase;
    currentTestIndex_ = testIndex;
    currentWrite_ = write;
    currentRun_ = run;
    phaseDurationMs_ = durationMs;
    phaseStarted_ = SteadyClock::now();
  }

  void RecordResult(int index, double throughput, double iops,
                    double latencyUs) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (index < 0 || index >= static_cast<int>(results_.size())) {
      return;
    }
    ResultSlot& result = results_[static_cast<size_t>(index)];
    if (!result.valid || throughput > result.throughput) {
      result.throughput = throughput;
      result.iops = iops;
    }
    if (!result.valid || latencyUs < result.latencyUs) {
      result.latencyUs = latencyUs;
    }
    result.valid = true;
  }

  void NoteWorkers(int requested, int effective) {
    std::lock_guard<std::mutex> lock(mutex_);
    requestedWorkers_ = requested;
    effectiveWorkers_ = effective;
    if (effective < requested) {
      if (!degraded_ || requested > degradedRequestedWorkers_ ||
          (requested == degradedRequestedWorkers_ &&
           effective < degradedEffectiveWorkers_)) {
        degraded_ = true;
        degradedRequestedWorkers_ = requested;
        degradedEffectiveWorkers_ = effective;
      }
    }
  }

  void IncrementCompletedTests() {
    std::lock_guard<std::mutex> lock(mutex_);
    ++completedTests_;
  }

  bool FillFile(int fd, uint64_t fileSize, const std::atomic<bool>& cancel) {
    void* buffer = nullptr;
    if (posix_memalign(&buffer, kAlignment, kFillChunk) != 0 ||
        buffer == nullptr) {
      fillError_ = ENOMEM;
      return false;
    }
    FillPattern(buffer, kFillChunk, 0x6a09e667f3bcc909ULL);
    uint64_t offset = 0;
    bool ok = true;
    while (offset < fileSize) {
      if (cancel.load(std::memory_order_relaxed)) {
        fillCancelled_ = true;
        ok = false;
        break;
      }
      const size_t chunk = static_cast<size_t>(
          std::min<uint64_t>(kFillChunk, fileSize - offset));
      if (!ReadOrWrite(fd, true, buffer, chunk, offset)) {
        fillError_ = errno == 0 ? EIO : errno;
        ok = false;
        break;
      }
      offset += chunk;
      fillBytes_.store(offset, std::memory_order_relaxed);
    }
    std::free(buffer);
    return ok;
  }

  static int64_t FixedTestDurationMs(const Job& job) {
    const int64_t tests = static_cast<int64_t>(job.specs.size()) * 2;
    const int64_t runsPerTest = static_cast<int64_t>(job.testCount) + 1;
    const int64_t measure =
        static_cast<int64_t>(job.measureSeconds) * 1000;
    const int64_t interval =
        static_cast<int64_t>(job.intervalSeconds) * 1000;
    return tests * runsPerTest * measure +
           std::max<int64_t>(0, tests - 1) * interval;
  }

  void SetPlannedDuration(int64_t fixedDurationMs) {
    std::lock_guard<std::mutex> lock(mutex_);
    plannedMs_ = MillisecondsBetween(jobStarted_, SteadyClock::now()) +
                 fixedDurationMs;
  }

  void FinishJob(int fd, JobState state, JobPhase phase,
                 const std::string& error) {
    std::string cleanupPath;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      cleanupPath = activeCleanupPath_;
    }
    if (fd >= 0 || !cleanupPath.empty()) {
      // Publish an explicit finalization phase so the UI can show that the
      // result is not ready to eject while writes, unlink and directory
      // metadata sync are still in flight.
      std::lock_guard<std::mutex> lock(mutex_);
      phase_ = JobPhase::kCleanup;
      phaseStarted_ = SteadyClock::now();
      phaseDurationMs_ = 0;
    }
    if (fd >= 0) {
      // Persist write-test data and metadata before cleanup. This does not
      // replace a clean filesystem unmount, but removes one source of dirty
      // state when the test file is later removed.
      fdatasync(fd);
    }
    bool cleanupDone = cleanupPath.empty();
    if (!cleanupPath.empty()) {
      // Keep the file descriptor open across unlink and the parent-directory
      // sync so the backing filesystem remains busy while cleanup metadata is
      // still in flight. Close only after all native cleanup work is done.
      // The system is not required to honor this as an ejection lock; it only
      // narrows the window in which a removal could race the final metadata.
      const int unlinked = unlink(cleanupPath.c_str());
      if (unlinked == 0) {
        SyncParentDirectory(cleanupPath);
        cleanupDone = true;
      } else if (errno == ENOENT) {
        SyncParentDirectory(cleanupPath);
        cleanupDone = true;
      }
    }
    if (fd >= 0) {
      close(fd);
    }
    if (!cleanupDone) {
      // Some external/FUSE providers reject unlinking an open file. Retry
      // once after close, before publishing the terminal state, and sync the
      // parent if the removal finally succeeds. The PathCleanup destructor
      // and the ArkTS fallback remain as later safety nets.
      const int retry = unlink(cleanupPath.c_str());
      if (retry == 0 || errno == ENOENT) {
        SyncParentDirectory(cleanupPath);
      }
    }
    std::lock_guard<std::mutex> lock(mutex_);
    state_ = state;
    phase_ = phase;
    error_ = error;
    phaseStarted_ = SteadyClock::now();
    phaseDurationMs_ = 0;
    if (state == JobState::kCompleted) {
      completedTests_ = totalTests_;
      fillBytes_.store(fileSizeBytes_, std::memory_order_relaxed);
    }
  }

  bool WaitInterval(const std::atomic<bool>& cancel) {
    const auto deadline =
        SteadyClock::now() + std::chrono::seconds(intervalSeconds_);
    while (SteadyClock::now() < deadline) {
      if (cancel.load(std::memory_order_relaxed)) {
        return false;
      }
      const auto remaining = deadline - SteadyClock::now();
      if (remaining <= std::chrono::milliseconds(50)) {
        break;
      }
      std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }
    return !cancel.load(std::memory_order_relaxed);
  }

  void RunJob(Job job) {
    PathCleanup cleanupGuard(job.cleanupPath);
    if (cancel_.load(std::memory_order_relaxed)) {
      FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
      return;
    }
    if (ftruncate(job.fd, static_cast<off_t>(job.fileSizeBytes)) != 0) {
      FinishJob(job.fd, JobState::kError, JobPhase::kError,
                ErrnoText("could not size test file", errno));
      return;
    }

    BeginPhase(JobPhase::kFill, -1, false, 0, 0);
    fillError_ = 0;
    fillCancelled_ = false;
    if (!FillFile(job.fd, job.fileSizeBytes, cancel_)) {
      if (fillCancelled_) {
        FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
      } else {
        FinishJob(job.fd, JobState::kError, JobPhase::kError,
                  ErrnoText("could not write test file", fillError_));
      }
      return;
    }

    BeginPhase(JobPhase::kFlush, -1, false, 0, 0);
    if (fdatasync(job.fd) != 0) {
      FinishJob(job.fd, JobState::kError, JobPhase::kError,
                ErrnoText("could not flush test file", errno));
      return;
    }
    if (cancel_.load(std::memory_order_relaxed)) {
      FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
      return;
    }
    SetPlannedDuration(FixedTestDurationMs(job));

    int workerLimit = kMaxWorkers;
    const int measureMs = job.measureSeconds * 1000;
    const int intervalMs = job.intervalSeconds * 1000;
    const int specCount = static_cast<int>(job.specs.size());
    for (int direction = 0; direction < 2; ++direction) {
      const bool write = direction == 1;
      for (int specIndex = 0; specIndex < specCount; ++specIndex) {
        if (cancel_.load(std::memory_order_relaxed)) {
          FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
          return;
        }
        const TestSpec& spec = job.specs[static_cast<size_t>(specIndex)];
        for (int run = 0; run <= job.testCount; ++run) {
          if (cancel_.load(std::memory_order_relaxed)) {
            FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
            return;
          }
          BeginPhase(run == 0 ? JobPhase::kWarmup : JobPhase::kRun, specIndex,
                     write, run, measureMs);
          const RunOutcome outcome =
              ExecuteRun(job, spec, write, workerLimit, cancel_);
          NoteWorkers(outcome.requestedWorkers, outcome.effectiveWorkers);
          if (cancel_.load(std::memory_order_relaxed)) {
            FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
            return;
          }
          if (!outcome.ok) {
            FinishJob(job.fd, JobState::kError, JobPhase::kError,
                      ErrnoText("I/O test failed",
                                outcome.error == 0 ? EIO : outcome.error));
            return;
          }
          if (outcome.effectiveWorkers < outcome.requestedWorkers) {
            workerLimit = std::max(1, outcome.effectiveWorkers);
          }
          if (run > 0) {
            const double seconds = static_cast<double>(job.measureSeconds);
            const double throughput =
                static_cast<double>(outcome.bytes) / seconds;
            const double iops = static_cast<double>(outcome.ops) / seconds;
            const double latencyUs =
                outcome.ops == 0
                    ? 0.0
                    : static_cast<double>(outcome.latencyNs) /
                          static_cast<double>(outcome.ops) / 1000.0;
            RecordResult(write ? specCount + specIndex : specIndex,
                         throughput, iops, latencyUs);
          }
        }
        IncrementCompletedTests();

        const bool isLastTest = write && specIndex == specCount - 1;
        if (!isLastTest && job.intervalSeconds > 0) {
          BeginPhase(JobPhase::kInterval, specIndex, write, job.testCount,
                     intervalMs);
          if (!WaitInterval(cancel_)) {
            FinishJob(job.fd, JobState::kCancelled, JobPhase::kCancelled, "");
            return;
          }
        }
      }
    }

    FinishJob(job.fd, JobState::kCompleted, JobPhase::kDone, "");
  }

  std::mutex startMutex_;
  std::mutex mutex_;
  std::string activeCleanupPath_;
  JobState state_ = JobState::kIdle;
  JobPhase phase_ = JobPhase::kIdle;
  std::string error_;
  std::vector<TestSpec> specs_;
  uint64_t fileSizeBytes_ = 0;
  int testCount_ = 3;
  int measureSeconds_ = 5;
  int intervalSeconds_ = 5;
  int totalTests_ = 0;
  int completedTests_ = 0;
  int currentTestIndex_ = -1;
  bool currentWrite_ = false;
  int currentRun_ = 0;
  std::atomic<uint64_t> fillBytes_{0};
  SteadyClock::time_point jobStarted_{};
  SteadyClock::time_point phaseStarted_{};
  int64_t phaseDurationMs_ = 0;
  int64_t plannedMs_ = 0;
  std::vector<ResultSlot> results_;
  int requestedWorkers_ = 0;
  int effectiveWorkers_ = 0;
  bool degraded_ = false;
  int degradedRequestedWorkers_ = 0;
  int degradedEffectiveWorkers_ = 0;
  bool directIo_ = false;
  std::atomic<bool> cancel_{false};
  int fillError_ = 0;
  bool fillCancelled_ = false;
};

BenchmarkManager* Manager() {
  static BenchmarkManager* manager = new BenchmarkManager();
  return manager;
}

}  // namespace

std::string StartBenchmark(int fd, uint64_t fileSizeBytes, int testCount,
                           int measureSeconds, int intervalSeconds,
                           const std::string& specs,
                           const std::string& cleanupPath,
                           const std::string& openPath) {
  return Manager()->Start(fd, fileSizeBytes, testCount, measureSeconds,
                          intervalSeconds, specs, cleanupPath, openPath);
}

std::string BenchmarkStatusJson() {
  return Manager()->StatusJson();
}

void CancelBenchmark() {
  Manager()->Cancel();
}

}  // namespace diskinfo
