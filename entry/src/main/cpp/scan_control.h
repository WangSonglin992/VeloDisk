#ifndef DISKINFO_SCAN_CONTROL_H
#define DISKINFO_SCAN_CONTROL_H

namespace diskinfo {

// Process-wide cooperative cancellation flag shared by the UI thread and the
// USB scan Worker. The blocking USB claims cannot be interrupted directly,
// but the scan checks this flag after each USB call and unwinds safely.
void SetScanCancelled(bool cancelled);
bool IsScanCancelled();

}  // namespace diskinfo

#endif
