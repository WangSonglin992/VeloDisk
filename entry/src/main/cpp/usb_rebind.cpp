#include "usb_rebind.h"

#include <cerrno>
#include <cstring>
#include <linux/usbdevice_fs.h>
#include <sys/ioctl.h>
#include <unistd.h>

namespace diskinfo {
namespace {

constexpr useconds_t kRebindDelayUs = 300000;
constexpr uint32_t kConnectAttempts = 3;

int32_t InterfaceDriverIoctl(int32_t fileDescriptor, uint32_t interfaceIndex,
                             unsigned long command) {
  usbdevfs_ioctl request{};
  request.ifno = static_cast<int32_t>(interfaceIndex);
  request.ioctl_code = static_cast<int32_t>(command);
  request.data = nullptr;
  if (ioctl(fileDescriptor, USBDEVFS_IOCTL, &request) >= 0) {
    return 0;
  }
  return -errno;
}

std::string ErrnoText(int32_t code) {
  if (code >= 0) {
    return "success";
  }
  const int errorNumber = -code;
  const char* message = std::strerror(errorNumber);
  return message == nullptr
             ? "errno " + std::to_string(errorNumber)
             : "errno " + std::to_string(errorNumber) + " (" + message + ")";
}

}  // namespace

UsbRebindResult RebindUsbInterface(int32_t fileDescriptor,
                                   uint32_t interfaceIndex) {
  UsbRebindResult result;
  if (fileDescriptor < 0 || interfaceIndex > 0xffU) {
    result.code = -EINVAL;
    result.message = "Invalid USB file descriptor or interface index";
    return result;
  }

  // The caller has already released its usbfs claim and kept the fd/pipe open.
  // Disconnect any auto-bound driver defensively, then let the kernel probe
  // usb-storage again. The disconnect result is recorded but not fatal: some
  // kernels report it as already disconnected while CONNECT still succeeds.
  result.disconnectCode =
      InterfaceDriverIoctl(fileDescriptor, interfaceIndex, USBDEVFS_DISCONNECT);
  usleep(kRebindDelayUs);

  for (uint32_t attempt = 0; attempt < kConnectAttempts; ++attempt) {
    result.connectAttempts = attempt + 1;
    const int32_t code =
        InterfaceDriverIoctl(fileDescriptor, interfaceIndex, USBDEVFS_CONNECT);
    if (code == 0) {
      result.success = true;
      result.code = 0;
      result.message = "usb-storage rebound";
      return result;
    }
    result.code = code;
    if (attempt + 1 < kConnectAttempts) {
      usleep(kRebindDelayUs);
    }
  }

  result.message = "USB driver reconnect failed: " + ErrnoText(result.code);
  return result;
}

}  // namespace diskinfo
