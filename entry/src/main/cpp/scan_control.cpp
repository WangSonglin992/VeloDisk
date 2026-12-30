#include "scan_control.h"

#include <atomic>

namespace diskinfo {
namespace {

std::atomic<bool> g_scanCancelled{false};

}  // namespace

void SetScanCancelled(bool cancelled) {
  g_scanCancelled.store(cancelled);
}

bool IsScanCancelled() {
  return g_scanCancelled.load();
}

}  // namespace diskinfo
