import { BusinessError } from '@kit.BasicServicesKit';
import usbManager from '@ohos.usbManager';
import native from 'libdiskinfo.so';
import { NativeDisk } from '../model/DiskModels';
import { AppSettings } from './AppSettings';
import {
  ATA_VARIANTS,
  AtaResponse,
  AtaVariant,
  InquiryInfo,
  UsbBotSession
} from './UsbAtaTransport';
import {
  looksLikeNvme,
  nvmeBridgeLabel,
  nvmeBridgeOrder,
  UsbNvmeSession
} from './UsbNvmeTransport';

export class UsbScanResult {
  kind: string = 'result';
  disks: NativeDisk[] = [];
  messages: string[] = [];
  held: boolean = false;
  remountFailed: boolean = false;
}

export class UsbPermissionResult {
  timedOut: boolean = false;
  messages: string[] = [];
}

class ProbeTarget {
  lun: number = 0;
  inquiry: InquiryInfo = new InquiryInfo();
}

class VariantOutcome {
  disk: NativeDisk | null = null;
  failure: string = '';
}

class DeviceScanOutcome {
  disks: NativeDisk[] = [];
  messages: string[] = [];
}

// Mechanical drives can answer NOT READY while spinning up. Poll at the
// device level instead of sleeping inside every ATA command and every
// compatibility variant; a single slow disk must not multiply the delay by
// LUN and command count.
const ATA_READY_WAIT_MS = 9000;
const ATA_READY_POLL_MS = 700;

function toBuffer(bytes: Uint8Array): ArrayBuffer {
  const buffer = new ArrayBuffer(bytes.length);
  new Uint8Array(buffer).set(bytes);
  return buffer;
}

function usbModelGroupKey(device: usbManager.USBDevice): string {
  return (device.vendorId & 0xFFFF).toString() + ':' +
    (device.productId & 0xFFFF).toString();
}

function groupAllowed(device: usbManager.USBDevice,
  groupKeys: string[] | undefined): boolean {
  if (groupKeys === undefined) {
    return true;
  }
  return groupKeys.indexOf(usbModelGroupKey(device)) >= 0;
}

function errorText(error: BusinessError): string {
  if (error.message !== undefined && error.message.length > 0) {
    return error.message;
  }
  return error.code !== undefined ? 'USB error ' + error.code.toString() : 'USB 读取失败';
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

export class UsbDiskProbe {
  private static heldSessions: UsbBotSession[] = [];

  static hasHeldSessions(): boolean {
    return UsbDiskProbe.heldSessions.length > 0;
  }

  // Close the sessions kept open after a successful read. Closing each
  // session returns the interface and makes a best-effort attempt to rebind
  // usb-storage. The platform does not guarantee automatic remount; the UI
  // tells the user to reconnect the drive if it does not return.
  static async closeHeldSessions(): Promise<boolean> {
    const sessions = UsbDiskProbe.heldSessions.slice();
    UsbDiskProbe.heldSessions = [];
    let remounted = true;
    for (const session of sessions) {
      try {
        const closed = await session.close();
        if (!closed) {
          remounted = false;
        }
      } catch (error) {
        remounted = false;
      }
    }
    return remounted;
  }

  // The USB permission dialog belongs to the UI. Requesting it from a Worker
  // can leave the returned Promise pending forever when the dialog cannot be
  // shown, which used to keep the reading spinner running after Refresh.
  static async preparePermissions(groupKeys?: string[]): Promise<UsbPermissionResult> {
    const result = new UsbPermissionResult();
    let devices: usbManager.USBDevice[] | undefined = [];
    try {
      devices = usbManager.getDevices();
    } catch (error) {
      result.messages.push('USB 服务不可用');
      return result;
    }
    if (devices === undefined) {
      return result;
    }
    for (const device of devices) {
      if (!UsbBotSession.isMassStorageDevice(device)) {
        continue;
      }
      if (!groupAllowed(device, groupKeys)) {
        continue;
      }
      let hasRight = false;
      try {
        hasRight = usbManager.hasRight(device.name);
      } catch (error) {
        hasRight = false;
      }
      if (hasRight) {
        continue;
      }
      const granted = await UsbDiskProbe.requestRightWithTimeout(device.name);
      if (granted === null) {
        result.timedOut = true;
        return result;
      }
      if (!granted) {
        result.messages.push('USB 访问权限被拒绝：' + device.name);
      }
    }
    return result;
  }

  private static requestRightWithTimeout(deviceName: string): Promise<boolean | null> {
    return new Promise<boolean | null>((resolve) => {
      let settled = false;
      const timer = setTimeout(() => {
        if (!settled) {
          settled = true;
          resolve(null);
        }
      }, 20000);
      usbManager.requestRight(deviceName).then((granted: boolean) => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          resolve(granted);
        }
      }).catch(() => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          resolve(false);
        }
      });
    });
  }

  static signature(): string {
    try {
      const devices = usbManager.getDevices();
      if (devices === undefined) {
        return '';
      }
      const keys: string[] = [];
      for (const device of devices) {
        if (UsbBotSession.isMassStorageDevice(device)) {
          keys.push(device.busNum.toString() + ':' + device.devAddress.toString());
        }
      }
      keys.sort();
      return keys.join('|');
    } catch (error) {
      return '';
    }
  }

  static async scan(settings: AppSettings,
    groupKeys?: string[]): Promise<UsbScanResult> {
    const result = new UsbScanResult();
    if (native.isScanCancelled()) {
      result.messages.push('读取已取消');
      return result;
    }
    let devices: usbManager.USBDevice[] | undefined = [];
    try {
      devices = usbManager.getDevices();
    } catch (error) {
      result.messages.push('USB 服务不可用');
      return result;
    }
    if (devices === undefined) {
      return result;
    }
    // Every USB mass-storage device is independent. Scan them concurrently
    // so several idle HDDs can spin up in parallel instead of adding their
    // full probe times together. Promise.all preserves device order below.
    const tasks: Promise<DeviceScanOutcome>[] = [];
    for (const device of devices) {
      if (!UsbBotSession.isMassStorageDevice(device)) {
        continue;
      }
      if (!groupAllowed(device, groupKeys)) {
        continue;
      }
      tasks.push(UsbDiskProbe.scanDevice(device, settings));
    }
    const outcomes = await Promise.all(tasks);
    for (const outcome of outcomes) {
      for (const disk of outcome.disks) {
        result.disks.push(disk);
      }
      for (const message of outcome.messages) {
        result.messages.push(message);
      }
    }
    if (native.isScanCancelled() && result.messages.indexOf('读取已取消') < 0) {
      result.messages.push('读取已取消');
    }
    result.held = UsbDiskProbe.heldSessions.length > 0;
    return result;
  }

  private static async scanDevice(device: usbManager.USBDevice,
    settings: AppSettings): Promise<DeviceScanOutcome> {
    const outcome = new DeviceScanOutcome();
    const label = 'USB ' + device.name;
    const failures: string[] = [];
    const targets: ProbeTarget[] = [];
    let mounted = false;
    let failed = false;
    let holdSession = false;
    const session = new UsbBotSession();
    try {
      await session.open(device);
      // Query LUNs lazily. The app presents the first usable disk on a
      // device, so querying LUN 1 after LUN 0 succeeds only adds a round trip.
      for (let lun = 0; lun < 2; lun++) {
        if (native.isScanCancelled()) {
          break;
        }
        session.setLun(lun);
        const target = new ProbeTarget();
        target.lun = lun;
        target.inquiry = await session.inquiry();
        targets.push(target);
        // Nothing behind this LUN. Do not spend the full ATA variant matrix
        // on a CD-ROM/no-medium/there-is-no-disk response.
        if (!target.inquiry.isDisk()) {
          continue;
        }
        if (UsbDiskProbe.isNvmeTarget(device, target)) {
          const nvme = await UsbDiskProbe.tryNvme(device, session, lun, settings);
          if (nvme.disk !== null) {
            UsbDiskProbe.acceptDisk(device, target, nvme.disk, outcome);
            mounted = true;
            holdSession = true;
            break;
          }
          if (failures.length < 4) {
            failures.push('LUN' + lun.toString() + ' NVMe: ' + nvme.failure);
          }
          if (native.isScanCancelled()) {
            break;
          }
          // Some USB-SATA docks advertise themselves as "NVMe" even when a
          // SATA/ATA disk is attached; try the standard ATA path afterwards.
        }
        const ata = await UsbDiskProbe.tryAta(session, lun, settings);
        if (ata.disk !== null) {
          UsbDiskProbe.acceptDisk(device, target, ata.disk, outcome);
          mounted = true;
          holdSession = true;
          break;
        }
        if (failures.length < 4) {
          failures.push('LUN' + lun.toString() + ' ATA: ' + ata.failure);
        }
        if (native.isScanCancelled()) {
          break;
        }
      }
    } catch (error) {
      outcome.messages.push(label + ': ' + errorText(error as BusinessError));
      failed = true;
    } finally {
      if (holdSession && native.isScanCancelled()) {
        holdSession = false;
      }
      if (holdSession) {
        UsbDiskProbe.heldSessions.push(session);
      } else {
        try {
          await session.close();
        } catch (error) {
        }
      }
    }
    if (!mounted && !failed && !native.isScanCancelled()) {
      outcome.messages.push(label + ': ' + UsbDiskProbe.describeFailure(targets, failures));
    }
    return outcome;
  }

  private static acceptDisk(device: usbManager.USBDevice, target: ProbeTarget,
    disk: NativeDisk, outcome: DeviceScanOutcome): void {
    disk.node = 'usb:' + device.busNum.toString() + ':' +
      device.devAddress.toString() + ':' + target.lun.toString();
    disk.bus = 'usb';
    disk.note = target.inquiry.label();
    outcome.disks.push(disk);
  }

  private static isNvmeTarget(device: usbManager.USBDevice, target: ProbeTarget): boolean {
    if (looksLikeNvme(target.inquiry.vendor) || looksLikeNvme(target.inquiry.product)) {
      return true;
    }
    if (device.productName !== undefined && looksLikeNvme(device.productName)) {
      return true;
    }
    if (device.manufacturerName !== undefined && looksLikeNvme(device.manufacturerName)) {
      return true;
    }
    return false;
  }

  private static describeFailure(targets: ProbeTarget[], failures: string[]): string {
    let bridge = '';
    let sensed = '';
    for (const target of targets) {
      if (target.inquiry.ok) {
        if (bridge.length === 0) {
          bridge = target.inquiry.label();
        }
      } else if (sensed.length === 0) {
        const sense = target.inquiry.sense.describe();
        sensed = 'INQUIRY 失败 (CSW ' + target.inquiry.cswStatus.toString() +
          (sense.length > 0 ? ', ' + sense : '') + ')';
      }
    }
    let detail = '';
    for (const failure of failures) {
      if (detail.length > 0) {
        detail += '; ';
      }
      detail += failure;
    }
    if (detail.length === 0) {
      detail = sensed.length > 0 ? sensed : '未能读取 ATA 信息';
    }
    return (bridge.length > 0 ? '[' + bridge + '] ' : '') + detail;
  }

  private static async tryAta(session: UsbBotSession, lun: number,
    settings: AppSettings): Promise<VariantOutcome> {
    const outcome = new VariantOutcome();
    const failures: string[] = [];
    try {
      session.setLun(lun);
      const deadline = Date.now() + ATA_READY_WAIT_MS;
      let chosen: AtaVariant | null = null;
      let identify: AtaResponse | null = null;
      while (chosen === null && !native.isScanCancelled() && Date.now() < deadline) {
        let sawNotReady = false;
        for (const variant of ATA_VARIANTS) {
          if (native.isScanCancelled()) {
            break;
          }
          session.setVariant(variant);
          const response = await session.identify();
          if (response.ok) {
            chosen = variant;
            identify = response;
            break;
          }
          if (UsbDiskProbe.isNotReady(response)) {
            sawNotReady = true;
          }
          if (failures.length < 4) {
            const entry = 'LUN' + lun.toString() + ' ' + variant.label() + ': ' +
              response.message;
            if (failures.indexOf(entry) < 0) {
              failures.push(entry);
            }
          }
        }
        if (chosen === null) {
          // A variant that answered NOT READY reached the drive; wait once at
          // device level and poll all variants. Do not sleep inside every
          // ATA command, which used to multiply the wait by command count.
          if (!sawNotReady || native.isScanCancelled()) {
            break;
          }
          await delay(ATA_READY_POLL_MS);
        }
      }
      if (chosen === null || identify === null) {
        outcome.failure = failures.length > 0 ? failures.join('; ') : '未能读取 ATA 信息';
        return outcome;
      }

      session.setVariant(chosen);
      let smart = await session.smartReadData();
      let smartRetries = 0;
      while (!smart.ok && UsbDiskProbe.isNotReady(smart) && smartRetries < 2 &&
        !native.isScanCancelled() && Date.now() < deadline) {
        smartRetries++;
        await delay(ATA_READY_POLL_MS);
        smart = await session.smartReadData();
      }
      if (!smart.ok) {
        outcome.failure = 'LUN' + lun.toString() + ' ' + chosen.label() + ': ' +
          smart.message;
        return outcome;
      }

      const threshold = await session.smartReadThresholds();
      const disk = UsbDiskProbe.interpret(identify.data, smart.data,
        threshold.ok ? threshold.data : null, settings);
      disk.thresholdsMissing = !threshold.ok;
      if (!disk.isSsd && (disk.rotationRate === 0 || disk.rotationRateEstimated)) {
        const rate = await session.mediaRotationRate();
        if (rate > 0) {
          disk.rotationRate = rate;
          disk.rotationRateEstimated = false;
        }
      }
      outcome.disk = disk;
      return outcome;
    } catch (error) {
      failures.push(errorText(error as BusinessError));
    }
    outcome.failure = failures.length > 0 ? failures.join('; ') : '未能读取 ATA 信息';
    return outcome;
  }

  private static isNotReady(response: AtaResponse): boolean {
    return !response.ok && response.sense.valid && response.sense.key === 0x02;
  }

  private static async tryNvme(device: usbManager.USBDevice, session: UsbBotSession,
    lun: number, settings: AppSettings): Promise<VariantOutcome> {
    const outcome = new VariantOutcome();
    // Only talk to the bridge implied by the USB vendor ID. Cycling through
    // several vendor protocols would repeatedly claim the mass-storage
    // interface and can leave the drive detached if a probe times out.
    const bridge = nvmeBridgeOrder(device.vendorId)[0];
    try {
      session.setLun(lun);
      const nvme = new UsbNvmeSession(session, bridge);
      const identify = await nvme.identifyController();
      if (!identify.ok) {
        outcome.failure = identify.message;
        return outcome;
      }
      const smart = await nvme.smartLog();
      if (!smart.ok) {
        outcome.failure = smart.message;
        return outcome;
      }
      const namespace = await nvme.identifyNamespace();
      const json = native.interpretNvme(toBuffer(identify.data),
        namespace.ok ? toBuffer(namespace.data) : null,
        toBuffer(smart.data),
        settings.threshold05, settings.thresholdC5, settings.thresholdC6,
        settings.thresholdFF);
      if (json.indexOf('"error"') >= 0) {
        outcome.failure = nvmeBridgeLabel(bridge) + ': ' + json;
        return outcome;
      }
      const disk = JSON.parse(json) as NativeDisk;
      if (disk.model.length === 0) {
        outcome.failure = nvmeBridgeLabel(bridge) + ': NVMe Identify 数据无效';
        return outcome;
      }
      disk.thresholdsMissing = false;
      outcome.disk = disk;
      return outcome;
    } catch (error) {
      outcome.failure = nvmeBridgeLabel(bridge) + ': ' +
        errorText(error as BusinessError);
      return outcome;
    }
  }

  private static interpret(identify: Uint8Array, smart: Uint8Array,
    threshold: Uint8Array | null, settings: AppSettings): NativeDisk {
    const json = native.interpretAta(toBuffer(identify), toBuffer(smart),
      threshold === null ? null : toBuffer(threshold),
      settings.threshold05, settings.thresholdC5, settings.thresholdC6,
      settings.thresholdFF);
    return JSON.parse(json) as NativeDisk;
  }
}
