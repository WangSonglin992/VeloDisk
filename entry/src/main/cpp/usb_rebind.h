#ifndef DISKINFO_USB_REBIND_H
#define DISKINFO_USB_REBIND_H

#include <cstdint>
#include <string>

namespace diskinfo {

struct UsbRebindResult {
  bool success = false;
  int32_t code = 0;
  int32_t disconnectCode = 0;
  uint32_t connectAttempts = 0;
  std::string message;
};

// Rebind the kernel usb-storage driver to an interface after the caller has
// released its usbfs claim. The usbfs file descriptor and pipe must still be
// open while this runs. Uses USBDEVFS_DISCONNECT/CONNECT ioctls.
UsbRebindResult RebindUsbInterface(int32_t fileDescriptor,
                                   uint32_t interfaceIndex);

}  // namespace diskinfo

#endif
