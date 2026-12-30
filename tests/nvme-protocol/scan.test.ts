import assert from 'node:assert/strict';
import { FakeBot } from './fake-bot.ts';

// Scan-performance regressions:
// - independent USB mass-storage devices are probed concurrently;
// - a disk on LUN 0 does not cause a second LUN INQUIRY;
// - non-disk LUNs do not enter the expensive ATA/NVMe command matrix;
// - a NOT READY mechanical drive is polled once at device level rather than
//   sleeping inside every ATA command and compatibility variant.

const endpointIn = { address: 0x81, attributes: 0x02, maxPacketSize: 512 };
const endpointOut = { address: 0x02, attributes: 0x02, maxPacketSize: 512 };
const iface = {
  id: 1, clazz: 8, subClass: 0x06, protocol: 0x50,
  endpoints: [endpointOut, endpointIn]
};

function makeDevice(name: string, address: number, productName: string): {
  name: string; busNum: number; devAddress: number; vendorId: number;
  productId: number; productName: string; manufacturerName: string; configs: unknown[];
} {
  return {
    name, busNum: 1, devAddress: address, vendorId: 0x174C,
    productId: 0x1150 + address,
    productName, manufacturerName: 'ASMedia', configs: [{ interfaces: [iface] }]
  };
}

function makeNative(): {
  isScanCancelled: () => boolean; rebindUsbInterface: () => string;
  interpretAta: () => string;
} {
  return {
    isScanCancelled: (): boolean => false,
    rebindUsbInterface: (): string => '{"success":true}',
    interpretAta: (): string => JSON.stringify({
      node: '', model: 'ST2000DM008', serial: 'Z9ABCDEF', firmware: 'SC60',
      interface: 'Serial ATA', transferMode: 'SATA/300 | SATA/300',
      formFactor: '3.5"', features: 'APM/AAM/NCQ', smartKey: 'Smart', note: '',
      capacityBytes: 2000398934016, rotationRate: 7200,
      rotationRateEstimated: false, powerOnHours: 12345, powerOnMinutes: 60,
      powerOnCount: 321, temperature: 35, life: 96, lifeEstimated: true,
      powerOnHoursKnown: true, powerOnActive: true, health: 1, bus: 'ata',
      isSsd: false, isNvme: false, smartAvailable: true, attributes: []
    })
  };
}

const settings = {
  threshold05: 1, thresholdC5: 1, thresholdC6: 1, thresholdFF: 10
};
const native = makeNative();
(globalThis as { __native?: unknown }).__native = native;

const devices = [
  makeDevice('fake-usb-hdd-a', 2, 'USB 3.0 SATA Bridge A'),
  makeDevice('fake-usb-hdd-b', 3, 'USB 3.0 SATA Bridge B')
];
const bots: Record<number, FakeBot> = {
  2: new FakeBot({
    vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
    requireDevice: 0xA0
  }),
  3: new FakeBot({
    vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
    requireDevice: 0xA0
  })
};

let activeTransfers = 0;
let maxActiveTransfers = 0;
const twoDiskManager = {
  getDevices: (): unknown[] => devices,
  hasRight: (_name: string): boolean => true,
  connectDevice: (device: { devAddress: number }): unknown => ({ device }),
  claimInterface: (_pipe: unknown, _iface: unknown, _force: boolean): number => 0,
  getFileDescriptor: (_pipe: unknown): number => 1,
  releaseInterface: (_pipe: unknown, _iface: unknown): number => 0,
  resetUsbDevice: (_pipe: unknown): boolean => true,
  closePipe: (_pipe: unknown): number => 0,
  bulkTransfer: async (pipe: { device: { devAddress: number } },
    endpoint: { address: number }, data: Uint8Array,
    timeout: number): Promise<number> => {
    activeTransfers++;
    maxActiveTransfers = Math.max(maxActiveTransfers, activeTransfers);
    try {
      await new Promise<void>((resolve) => {
        setTimeout(() => {
          resolve();
        }, 15);
      });
      return await bots[pipe.device.devAddress].bulkTransfer(pipe, endpoint, data, timeout);
    } finally {
      activeTransfers--;
    }
  }
};
(globalThis as { __usbManager?: unknown }).__usbManager = twoDiskManager;

const { UsbDiskProbe } = await import('./UsbDiskProbe.underTest.ts');
const parallel = await UsbDiskProbe.scan(settings);
assert.equal(parallel.messages.length, 0);
assert.equal(parallel.disks.length, 2);
assert.ok(maxActiveTransfers >= 2, 'two disks should be probed concurrently');
assert.equal(bots[2].commands.filter((command) =>
  command.cdb[0] === 0x12 && command.cdb[1] === 0x00).length, 1);
assert.equal(bots[3].commands.filter((command) =>
  command.cdb[0] === 0x12 && command.cdb[1] === 0x00).length, 1);
await UsbDiskProbe.closeHeldSessions();
console.log('Parallel two-disk scan test passed');

// A selected USB model group limits the scan to matching devices only. The
// second connected model must not be opened, claimed, or probed.
await UsbDiskProbe.closeHeldSessions();
const groupKey = (0x174C).toString() + ':' + (0x1150 + 2).toString();
const groupScan = await UsbDiskProbe.scan(settings, [groupKey]);
assert.equal(groupScan.disks.length, 1);
assert.equal(groupScan.disks[0].node.length > 0, true);
await UsbDiskProbe.closeHeldSessions();
console.log('Selected USB model-group scan test passed');

// A non-disk device (for example an optical/vendor-specific LUN) must not
// receive ATA pass-through or NVMe probe commands.
const noDiskBot = new FakeBot({ deviceType: 0x05 });
const noDiskDevice = makeDevice('fake-usb-optical', 4, 'USB Optical Drive');
const noDiskManager = {
  getDevices: (): unknown[] => [noDiskDevice],
  hasRight: (_name: string): boolean => true,
  connectDevice: (_device: unknown): unknown => ({ device: noDiskDevice }),
  claimInterface: (_pipe: unknown, _iface: unknown, _force: boolean): number => 0,
  getFileDescriptor: (_pipe: unknown): number => 2,
  releaseInterface: (_pipe: unknown, _iface: unknown): number => 0,
  resetUsbDevice: (_pipe: unknown): boolean => true,
  closePipe: (_pipe: unknown): number => 0,
  bulkTransfer: (pipe: unknown, endpoint: { address: number },
    data: Uint8Array, timeout: number): Promise<number> =>
    noDiskBot.bulkTransfer(pipe, endpoint, data, timeout)
};
(globalThis as { __usbManager?: unknown }).__usbManager = noDiskManager;
const noDisk = await UsbDiskProbe.scan(settings);
assert.equal(noDisk.disks.length, 0);
assert.ok(noDisk.messages.length > 0);
assert.ok(!noDiskBot.commands.some((command) =>
  command.cdb[0] === 0xA1 || command.cdb[0] === 0x85 || command.cdb[0] === 0xE4 ||
  command.cdb[0] === 0xE6));
console.log('Non-disk LUN probe-skip test passed');

// A mechanical drive that wakes up with NOT READY must still be discovered,
// with the wait performed at device level instead of per ATA command.
const wakingBot = new FakeBot({
  vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
  requireDevice: 0x00, notReadyIdentifies: 2
});
const wakingDevice = makeDevice('fake-waking-hdd', 5, 'USB 3.0 SATA Bridge');
(globalThis as { __usbManager?: unknown }).__usbManager = {
  ...noDiskManager,
  getDevices: (): unknown[] => [wakingDevice],
  connectDevice: (_device: unknown): unknown => ({ device: wakingDevice }),
  bulkTransfer: (pipe: unknown, endpoint: { address: number },
    data: Uint8Array, timeout: number): Promise<number> =>
    wakingBot.bulkTransfer(pipe, endpoint, data, timeout)
};
const waking = await UsbDiskProbe.scan(settings);
assert.equal(waking.disks.length, 1);
assert.ok(wakingBot.commands.filter((command) => command.cdb[0] === 0xA1).length < 12);
await UsbDiskProbe.closeHeldSessions();
console.log('NOT READY single-wait recovery test passed');
