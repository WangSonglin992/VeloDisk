#include "napi/native_api.h"

#include <string>
#include <vector>

#include "benchmark.h"
#include "core/cdi_interpret.h"
#include "core/cdi_json.h"
#include "scan_control.h"
#include "usb_rebind.h"

namespace {

uint64_t ReadLe64(const uint8_t* data) {
  uint64_t value = 0;
  for (int i = 7; i >= 0; --i) {
    value = (value << 8) | data[i];
  }
  return value;
}

bool GetBuffer(napi_env env, napi_value value, const uint8_t** data,
               size_t* length) {
  *data = nullptr;
  *length = 0;
  bool isArrayBuffer = false;
  if (napi_is_arraybuffer(env, value, &isArrayBuffer) == napi_ok &&
      isArrayBuffer) {
    void* raw = nullptr;
    size_t size = 0;
    if (napi_get_arraybuffer_info(env, value, &raw, &size) != napi_ok) {
      return false;
    }
    *data = static_cast<const uint8_t*>(raw);
    *length = size;
    return true;
  }

  bool isTypedArray = false;
  if (napi_is_typedarray(env, value, &isTypedArray) == napi_ok && isTypedArray) {
    napi_typedarray_type type;
    size_t size = 0;
    void* raw = nullptr;
    napi_value arrayBuffer = nullptr;
    size_t offset = 0;
    if (napi_get_typedarray_info(env, value, &type, &size, &raw, &arrayBuffer,
                                 &offset) != napi_ok) {
      return false;
    }
    *data = static_cast<const uint8_t*>(raw);
    *length = size;
    return true;
  }
  return false;
}

double GetNumber(napi_env env, napi_value value, double fallback) {
  napi_valuetype type = napi_undefined;
  if (napi_typeof(env, value, &type) != napi_ok || type != napi_number) {
    return fallback;
  }
  double number = fallback;
  if (napi_get_value_double(env, value, &number) != napi_ok) {
    return fallback;
  }
  return number;
}

std::string GetString(napi_env env, napi_value value) {
  std::string text;
  napi_valuetype type = napi_undefined;
  if (napi_typeof(env, value, &type) != napi_ok || type != napi_string) {
    return text;
  }
  size_t length = 0;
  if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok) {
    return text;
  }
  text.resize(length + 1);
  size_t copied = 0;
  if (napi_get_value_string_utf8(env, value, &text[0], text.size(), &copied) !=
      napi_ok) {
    text.clear();
    return text;
  }
  text.resize(copied);
  return text;
}

napi_value MakeString(napi_env env, const std::string& text) {
  napi_value result = nullptr;
  napi_create_string_utf8(env, text.c_str(), text.size(), &result);
  return result;
}

napi_value InterpretAta(napi_env env, napi_callback_info info) {
  size_t argc = 7;
  napi_value args[7] = {nullptr};
  napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

  const uint8_t* identify = nullptr;
  size_t identifyLen = 0;
  const uint8_t* smart = nullptr;
  size_t smartLen = 0;
  const uint8_t* threshold = nullptr;
  size_t thresholdLen = 0;
  if (argc < 3 || !GetBuffer(env, args[0], &identify, &identifyLen) ||
      !GetBuffer(env, args[1], &smart, &smartLen)) {
    return MakeString(env, "{\"error\":\"invalid buffers\"}");
  }
  GetBuffer(env, args[2], &threshold, &thresholdLen);

  cdi::InterpretOptions options;
  options.threshold05 = static_cast<uint16_t>(GetNumber(env, args[3], 1));
  options.thresholdC5 = static_cast<uint16_t>(GetNumber(env, args[4], 1));
  options.thresholdC6 = static_cast<uint16_t>(GetNumber(env, args[5], 1));
  options.thresholdFF = static_cast<uint16_t>(GetNumber(env, args[6], 10));

  cdi::DiskInfo disk;
  cdi::ParseAtaIdentify(identify, identifyLen, disk);
  cdi::FillAtaSmart(disk, smart, smartLen, threshold, thresholdLen, options);
  disk.note = "ATA passthrough";
  return MakeString(env, cdi::DiskToJson(disk));
}

napi_value InterpretNvme(napi_env env, napi_callback_info info) {
  size_t argc = 7;
  napi_value args[7] = {nullptr};
  napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

  const uint8_t* identify = nullptr;
  size_t identifyLen = 0;
  const uint8_t* ns = nullptr;
  size_t nsLen = 0;
  const uint8_t* smart = nullptr;
  size_t smartLen = 0;
  if (argc < 3 || !GetBuffer(env, args[0], &identify, &identifyLen)) {
    return MakeString(env, "{\"error\":\"invalid buffers\"}");
  }
  GetBuffer(env, args[1], &ns, &nsLen);
  GetBuffer(env, args[2], &smart, &smartLen);

  cdi::InterpretOptions options;
  options.threshold05 = static_cast<uint16_t>(GetNumber(env, args[3], 1));
  options.thresholdC5 = static_cast<uint16_t>(GetNumber(env, args[4], 1));
  options.thresholdC6 = static_cast<uint16_t>(GetNumber(env, args[5], 1));
  options.thresholdFF = static_cast<uint16_t>(GetNumber(env, args[6], 10));

  cdi::DiskInfo disk;
  if (!cdi::ParseNvmeIdentify(identify, identifyLen, disk)) {
    return MakeString(env, "{\"error\":\"invalid NVMe identify data\"}");
  }
  if (disk.capacityBytes == 0 && ns != nullptr && nsLen >= 132) {
    const uint64_t nsze = ReadLe64(ns);
    const uint8_t lbads = ns[130];
    if (lbads >= 9 && lbads <= 16) {
      disk.capacityBytes = nsze << lbads;
    }
  }
  if (smart != nullptr && smartLen > 0) {
    cdi::FillNvmeSmart(disk, smart, smartLen, options);
  }
  disk.note = "USB NVMe bridge";
  return MakeString(env, cdi::DiskToJson(disk));
}

napi_value Version(napi_env env, napi_callback_info) {
  return MakeString(env, "9.9.4-harmony.37");
}

napi_value RebindUsbInterface(napi_env env, napi_callback_info info) {
  size_t argc = 2;
  napi_value args[2] = {nullptr};
  napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
  const int32_t fd = static_cast<int32_t>(GetNumber(env, args[0], -1));
  const int32_t interfaceId = static_cast<int32_t>(GetNumber(env, args[1], -1));
  const diskinfo::UsbRebindResult result =
      diskinfo::RebindUsbInterface(fd, static_cast<uint32_t>(interfaceId));
  std::string json = "{";
  json += "\"success\":";
  json += result.success ? "true" : "false";
  json += ",\"code\":" + std::to_string(result.code);
  json += ",\"disconnectCode\":" + std::to_string(result.disconnectCode);
  json += ",\"connectAttempts\":" + std::to_string(result.connectAttempts);
  json += ",\"message\":\"" + cdi::JsonEscape(result.message) + "\"}";
  return MakeString(env, json);
}

napi_value SetScanCancelled(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value args[1] = {nullptr};
  napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
  bool cancelled = false;
  if (argc >= 1) {
    napi_get_value_bool(env, args[0], &cancelled);
  }
  diskinfo::SetScanCancelled(cancelled);
  return nullptr;
}

napi_value IsScanCancelled(napi_env env, napi_callback_info) {
  napi_value result = nullptr;
  napi_get_boolean(env, diskinfo::IsScanCancelled(), &result);
  return result;
}

napi_value BenchmarkStart(napi_env env, napi_callback_info info) {
  size_t argc = 8;
  napi_value args[8] = {nullptr};
  napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
  if (argc < 6) {
    return MakeString(env, "{\"ok\":false,\"message\":\"invalid arguments\"}");
  }
  const int32_t fd = static_cast<int32_t>(GetNumber(env, args[0], -1));
  const uint64_t fileSize = static_cast<uint64_t>(GetNumber(env, args[1], 0));
  const int testCount = static_cast<int>(GetNumber(env, args[2], 0));
  const int measureSeconds = static_cast<int>(GetNumber(env, args[3], 0));
  const int intervalSeconds = static_cast<int>(GetNumber(env, args[4], 0));

  const std::string specs = GetString(env, args[5]);
  std::string cleanupPath;
  if (argc >= 7) {
    cleanupPath = GetString(env, args[6]);
  }
  std::string openPath;
  if (argc >= 8) {
    openPath = GetString(env, args[7]);
  }

  return MakeString(env, diskinfo::StartBenchmark(
                            fd, fileSize, testCount, measureSeconds,
                            intervalSeconds, specs, cleanupPath, openPath));
}

napi_value BenchmarkStatus(napi_env env, napi_callback_info) {
  return MakeString(env, diskinfo::BenchmarkStatusJson());
}

napi_value BenchmarkCancel(napi_env, napi_callback_info) {
  diskinfo::CancelBenchmark();
  return nullptr;
}

napi_value Init(napi_env env, napi_value exports) {
  napi_property_descriptor desc[] = {
      {"interpretAta", nullptr, InterpretAta, nullptr, nullptr, nullptr,
       napi_default, nullptr},
      {"interpretNvme", nullptr, InterpretNvme, nullptr, nullptr, nullptr,
       napi_default, nullptr},
      {"rebindUsbInterface", nullptr, RebindUsbInterface, nullptr, nullptr,
       nullptr, napi_default, nullptr},
      {"setScanCancelled", nullptr, SetScanCancelled, nullptr, nullptr,
       nullptr, napi_default, nullptr},
      {"isScanCancelled", nullptr, IsScanCancelled, nullptr, nullptr,
       nullptr, napi_default, nullptr},
      {"benchmarkStart", nullptr, BenchmarkStart, nullptr, nullptr, nullptr,
       napi_default, nullptr},
      {"benchmarkStatus", nullptr, BenchmarkStatus, nullptr, nullptr, nullptr,
       napi_default, nullptr},
      {"benchmarkCancel", nullptr, BenchmarkCancel, nullptr, nullptr, nullptr,
       napi_default, nullptr},
      {"version", nullptr, Version, nullptr, nullptr, nullptr, napi_default,
       nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}

}  // namespace

static napi_module diskinfoModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "diskinfo",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterDiskinfoModule(void) {
  napi_module_register(&diskinfoModule);
}
