import assert from 'node:assert/strict';
import { FakeBot } from './fake-bot.ts';

// Drives the real UsbDiskProbe scan over a fake USB BOT device that behaves
// like a single-disk USB-SATA bridge with a 7200 RPM mechanical HDD. Native
// ATA interpretation is stubbed because it is C++ and outside Node; the
// purpose here is to check the ArkTS discovery/orchestration path.

const bot = new FakeBot({
  vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
  requireDevice: 0xA0
});

const endpointIn = { address: 0x81, attributes: 0x02, maxPacketSize: 512 };
const endpointOut = { address: 0x02, attributes: 0x02, maxPacketSize: 512 };
const iface = {
  id: 1, clazz: 8, subClass: 0x06, protocol: 0x50,
  endpoints: [endpointOut, endpointIn]
};
const device = {
  name: 'fake-usb-sata-hdd',
  busNum: 1,
  devAddress: 2,
  vendorId: 0x174C,
  productName: 'USB 3.0 SATA Bridge',
  manufacturerName: 'ASMedia',
  configs: [{ interfaces: [iface] }]
};

let interpretCalls = 0;
let lastIdentifyLength = 0;
let lastSmartLength = 0;
const native = {
  isScanCancelled: (): boolean => false,
  rebindUsbInterface: (): string => '{"success":true}',
  interpretAta: (identify: ArrayBuffer, smart: ArrayBuffer): string => {
    interpretCalls++;
    lastIdentifyLength = identify.byteLength;
    lastSmartLength = smart.byteLength;
    return JSON.stringify({
      node: '', model: 'ST2000DM008', serial: 'Z9ABCDEF', firmware: 'SC60',
      interface: 'Serial ATA', transferMode: 'SATA/300 | SATA/300',
      formFactor: '3.5"', features: 'APM/AAM/NCQ', smartKey: 'Smart', note: '',
      capacityBytes: 2000398934016,
      // Deliberately 0: the probe must ask VPD B1 for the missing rate.
      rotationRate: 0, rotationRateEstimated: false,
      powerOnHours: 12345, powerOnMinutes: 60, powerOnCount: 321,
      temperature: 35, life: 96, lifeEstimated: true,
      powerOnHoursKnown: true, powerOnActive: true,
      health: 1, bus: 'ata', isSsd: false, isNvme: false,
      smartAvailable: true, attributes: []
    });
  }
};
const currentDevices: unknown[] = [device];
const usbManager = {
  getDevices: () => currentDevices,
  hasRight: (_name: string): boolean => true,
  connectDevice: (_device: unknown): unknown => ({ device: _device }),
  claimInterface: (_pipe: unknown, _iface: unknown, _force: boolean): number => 0,
  getFileDescriptor: (_pipe: unknown): number => 1,
  releaseInterface: (_pipe: unknown, _iface: unknown): void => {},
  closePipe: (_pipe: unknown): void => {},
  bulkTransfer: (pipe: unknown, endpoint: { address: number },
    data: Uint8Array, timeout: number): Promise<number> =>
    bot.bulkTransfer(pipe, endpoint, data, timeout)
};

(globalThis as { __usbManager?: unknown }).__usbManager = usbManager;
(globalThis as { __native?: unknown }).__native = native;

const { UsbDiskProbe } = await import('./UsbDiskProbe.underTest.ts');
const settings = {
  threshold05: 1, thresholdC5: 1, thresholdC6: 1, thresholdFF: 10
};
const result = await UsbDiskProbe.scan(settings);

assert.equal(result.kind, 'result');
assert.equal(result.messages.length, 0);
assert.equal(result.disks.length, 1);
assert.equal(result.held, true);

const disk = result.disks[0];
assert.equal(disk.node, 'usb:1:2:0');
assert.equal(disk.bus, 'usb');
assert.equal(disk.note, 'ASMT 2115');
assert.equal(disk.isSsd, false);
assert.equal(disk.isNvme, false);
assert.equal(disk.smartKey, 'Smart');
// Word 217 was zero in the stubbed interpretation, so the probe must have
// queried VPD B1 and replaced the rate.
assert.equal(disk.rotationRate, 7200);
assert.equal(disk.rotationRateEstimated, false);

// LUN 0 is a disk, so the probe must not spend an extra INQUIRY on LUN 1.
const inquiries = bot.commands.filter((command) => command.cdb[0] === 0x12 &&
  command.cdb[1] === 0x00);
assert.equal(inquiries.length, 1);
assert.deepEqual(inquiries.map((command) => command.lun), [0]);

// ATA variants: both ATA12 DEVICE values are tried. The 0x00 variant is
// rejected by the bridge, while the 0xA0 variant succeeds.
const ata12 = bot.commands.filter((command) => command.cdb[0] === 0xA1);
assert.equal(ata12.length, 4);
assert.deepEqual(ata12.map((command) => command.cdb[8]),
  [0x00, 0xA0, 0xA0, 0xA0]);

assert.equal(interpretCalls, 1);
assert.equal(lastIdentifyLength, 512);
assert.equal(lastSmartLength, 512);

// The successful ATA probe used SMART READ DATA + READ THRESHOLDS.
const smartRead = ata12.find((command) => command.cdb[3] === 0xD0);
const smartThresholds = ata12.find((command) => command.cdb[3] === 0xD1);
assert.ok(smartRead !== undefined);
assert.ok(smartThresholds !== undefined);
assert.deepEqual(smartRead!.cdb.slice(4, 10), [0x01, 0x01, 0x4F, 0xC2, 0xA0, 0xB0]);
assert.deepEqual(smartThresholds!.cdb.slice(4, 10),
  [0x01, 0x01, 0x4F, 0xC2, 0xA0, 0xB0]);

// VPD B1 is fetched after the successful ATA interpretation.
const vpd = bot.commands.find((command) => command.cdb[0] === 0x12 &&
  command.cdb[1] === 0x01);
assert.ok(vpd !== undefined);
assert.equal(vpd!.cdb[2], 0xB1);

await UsbDiskProbe.closeHeldSessions();
console.log('HDD probe orchestration tests passed');

// A bridge that implements only the 16-byte ATA pass-through form must still
// expose the HDD: IDENTIFY and SMART READ DATA both carry the SAT taskfile.
const ata16Bot = new FakeBot({
  vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
  requireDevice: 0xA0, requireAta16: true
});
(globalThis as { __usbManager?: unknown }).__usbManager = {
  ...usbManager,
  bulkTransfer: (pipe: unknown, endpoint: { address: number },
    data: Uint8Array, timeout: number): Promise<number> =>
    ata16Bot.bulkTransfer(pipe, endpoint, data, timeout)
};
const ata16Result = await UsbDiskProbe.scan(settings);
assert.equal(ata16Result.disks.length, 1);
assert.equal(ata16Result.kind, 'result');
assert.equal(ata16Result.disks[0].model, 'ST2000DM008');
console.log('ATA16-only bridge HDD detected');

// A USB-SATA dock whose product string claims NVMe must still reach the ATA
// path when the vendor NVMe protocol does not answer.
await UsbDiskProbe.closeHeldSessions();
currentDevices[0] = { ...device, productName: 'NVMe SSD Enclosure' };
const fallbackBot = new FakeBot({
  vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
  requireDevice: 0xA0
});
(globalThis as { __usbManager?: unknown }).__usbManager = {
  ...usbManager,
  bulkTransfer: (pipe: unknown, endpoint: { address: number },
    data: Uint8Array, timeout: number): Promise<number> =>
    fallbackBot.bulkTransfer(pipe, endpoint, data, timeout)
};
const fallbackResult = await UsbDiskProbe.scan(settings);
assert.equal(fallbackResult.disks.length, 1);
assert.equal(fallbackResult.disks[0].isNvme, false);
assert.ok(fallbackBot.commands.some((command) => command.cdb[0] === 0xA1));
console.log('NVMe-named USB-SATA bridge fallback detected');
