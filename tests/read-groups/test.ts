import assert from 'node:assert/strict';
import {
  buildUsbReadGroups,
  checkUsbReadGroupsReady
} from './UsbReadGrouping.ts';
import type {
  ReadGroupDisk,
  ReadGroupUsbDevice,
  ReadGroupVolume
} from './UsbReadGrouping.ts';

const TOSHIBA = { vendorId: 0x0480, productId: 0x0200 };
const SANDISK = { vendorId: 0x0781, productId: 0x5583 };

function disk(id: string, ids: { vendorId: number; productId: number }): ReadGroupDisk {
  return { diskId: id, vendorId: ids.vendorId, productId: ids.productId };
}

function volume(id: string, diskId: string, state: number,
  description: string, totalSize: number): ReadGroupVolume {
  return { volumeId: id, diskId, state, description, totalSize };
}

function usb(ids: { vendorId: number; productId: number },
  productName: string): ReadGroupUsbDevice {
  return {
    vendorId: ids.vendorId, productId: ids.productId,
    name: 'usb-' + productName, productName
  };
}

const disks: ReadGroupDisk[] = [
  disk('disk-8-0', TOSHIBA),
  disk('disk-8-1', TOSHIBA),
  disk('disk-9-0', SANDISK),
  disk('disk-10-0', { vendorId: 0, productId: 0 })
];
const usbDevices: ReadGroupUsbDevice[] = [
  usb(TOSHIBA, 'TOSHIBA EXTERNAL_USB'),
  usb(TOSHIBA, 'TOSHIBA EXTERNAL_USB'),
  usb(SANDISK, 'SanDisk Ultra')
];
const volumes = [
  volume('vol-8-1', 'disk-8-0', 0, 'DEEPBLUE-A', 4000000000000),
  volume('vol-8-2', 'disk-8-1', 2, 'DEEPBLUE-B', 2000000000000),
  volume('vol-9-1', 'disk-9-0', 2, 'SANDISK-64', 64000000000),
  volume('vol-10-1', 'disk-10-0', 2, 'SD-CARD', 128000000000)
];

// Two identical USB models are one group. A system-managed disk with no
// matching USB device (the SD card) is not selectable as a USB group.
let list = buildUsbReadGroups(disks, volumes, usbDevices);
assert.equal(list.checked, true);
assert.equal(list.groups.length, 2);
assert.equal(list.groups[0].key, '1152:512');
assert.equal(list.groups[0].diskCount, 2);
assert.equal(list.groups[0].usbDeviceCount, 2);
assert.equal(list.groups[0].volumeCount, 2);
assert.equal(list.groups[0].mountedCount, 1);
assert.equal(list.groups[0].ready, false);
assert.ok(list.groups[0].label.indexOf('× 2') >= 0);
assert.equal(list.groups[1].key, '1921:21891');
assert.equal(list.groups[1].diskCount, 1);

// Selecting the identical Toshiba pair is rejected while either disk's
// volume is mounted. The unrelated mounted SanDisk does not block a subset.
let ready = checkUsbReadGroupsReady(list, [list.groups[0].key]);
assert.equal(ready.checked, true);
assert.equal(ready.busy, true);

volumes[1].state = 0;
list = buildUsbReadGroups(disks, volumes, usbDevices);
ready = checkUsbReadGroupsReady(list, [list.groups[0].key]);
assert.equal(ready.checked, true);
assert.equal(ready.busy, false);

// Selecting the still-mounted group is rejected; selecting both gives the
// same busy result. A subset never requires unrelated groups to be ejected.
ready = checkUsbReadGroupsReady(list, [list.groups[0].key, list.groups[1].key]);
assert.equal(ready.busy, true);
assert.equal(checkUsbReadGroupsReady(list, []).checked, false);

// After a selected group is safely ejected, the system may stop reporting it.
// A missing selected group is allowed so the stored model key can still be
// used to scan the still-enumerated USB device. API failure is handled by the
// caller and is not represented by this pure function.
ready = checkUsbReadGroupsReady(list, ['999:999']);
assert.equal(ready.checked, true);
assert.equal(ready.busy, false);

// If the system stops reporting the disk and volumes after a safe eject,
// USB-only groups remain selectable because no mounted filesystem is reported.
const ejectedList = buildUsbReadGroups([], [], usbDevices);
assert.equal(ejectedList.checked, true);
assert.equal(ejectedList.groups.length, 2);
assert.equal(ejectedList.groups[0].diskCount, 0);
assert.equal(ejectedList.groups[0].ready, true);
ready = checkUsbReadGroupsReady(ejectedList, ['1152:512']);
assert.equal(ready.checked, true);
assert.equal(ready.busy, false);

// A mounted volume without a matching USB disk makes unattributable USB-only
// groups unsafe to expose. They must disappear until no external volume is
// reported as mounted.
list = buildUsbReadGroups(
  [disk('disk-90-0', { vendorId: 1, productId: 2 })],
  [volume('vol-90-1', 'disk-90-0', 2, 'SD-LIKE', 1000)],
  usbDevices);
assert.equal(list.checked, true);
assert.equal(list.groups.length, 0);

// An unmounted disk with no volume at all is safe to include and uses the
// USB product name as its fallback label.
list = buildUsbReadGroups(
  [disk('disk-11-0', { vendorId: 0x1234, productId: 0x5678 })], [],
  [usb({ vendorId: 0x1234, productId: 0x5678 }, 'Raw USB Disk')]);
assert.equal(list.groups.length, 1);
assert.equal(list.groups[0].label, 'Raw USB Disk');
assert.equal(list.groups[0].volumeCount, 0);
assert.equal(list.groups[0].ready, true);

// An external volume whose diskId is missing from the physical-disk request
// could belong to any USB device. Fail closed instead of guessing.
list = buildUsbReadGroups(disks, volumes.concat([
  volume('vol-98-1', 'disk-98-0', 0, 'UNCLASSIFIED-UNMOUNTED', 1000)
]), usbDevices);
assert.equal(list.checked, true);

list = buildUsbReadGroups(disks, volumes.concat([
  volume('vol-99-1', 'disk-99-0', 2, 'UNKNOWN', 1000)
]), usbDevices);
assert.equal(list.checked, false);
assert.equal(list.groups.length, 0);

console.log('USB read-group tests passed');
