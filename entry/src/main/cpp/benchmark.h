#ifndef DISKINFO_BENCHMARK_H
#define DISKINFO_BENCHMARK_H

#include <cstdint>
#include <string>

namespace diskinfo {

// Starts a CrystalDiskMark-style benchmark on a duplicate of |fd|. The
// benchmark owns the duplicate and reports progress through BenchmarkStatus.
// The returned JSON is {"ok":true} or {"ok":false,"message":"..."}.
std::string StartBenchmark(int fd, uint64_t fileSizeBytes, int testCount,
                           int measureSeconds, int intervalSeconds,
                           const std::string& specs,
                           const std::string& cleanupPath,
                           const std::string& openPath);

// Returns a JSON snapshot suitable for polling from ArkTS.
std::string BenchmarkStatusJson();

// Requests cancellation. A blocking filesystem call can delay completion
// until that call returns, so callers should keep polling the status.
void CancelBenchmark();

}  // namespace diskinfo

#endif
