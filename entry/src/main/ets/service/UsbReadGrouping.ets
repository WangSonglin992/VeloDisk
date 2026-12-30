/**
 * Pure read-group model. A group is all external physical disks backed by USB
 * devices with the same vendor/product pair. The public volume APIs expose no
 * reliable mapping from a diskId to a USB bus/device address, so devices with
 * the same model are deliberately treated as one indivisible group. All
 * volumes on all disks in a selected group must be unmounted before the group
 * can be claimed for SMART. Groups that are not selected can stay mounted.
 */
export class UsbReadGroup {
  key: string = '';
  label: string = '';
  vendorId: number = 0;
  productId: number = 0;
  diskCount: number = 0;
  usbDeviceCount: number = 0;
  volumeCount: number = 0;
  mountedCount: number = 0;
  totalSize: number = 0;
  ready: boolean = false;
  diskIds: string[] = [];
}

export class UsbReadGroupList {
  checked: boolean = false;
  groups: UsbReadGroup[] = [];
  message: string = '';
}

export class UsbReadGroupResult {
  checked: boolean = false;
  busy: boolean = false;
}

export interface ReadGroupDisk {
  diskId: string;
  vendorId: number;
  productId: number;
}

export interface ReadGroupVolume {
  volumeId: string;
  diskId: string;
  state: number;
  description: string;
  totalSize: number;
}

export interface ReadGroupUsbDevice {
  vendorId: number;
  productId: number;
  name: string;
  productName: string;
}

export function usbModelGroupKey(vendorId: number, productId: number): string {
  // Normalize 16-bit USB identifiers. Some platform versions expose the
  // same identifier as a signed number while another API exposes it as
  // unsigned; masking keeps the group key consistent across both.
  return (vendorId & 0xFFFF).toString() + ':' + (productId & 0xFFFF).toString();
}

function findGroup(groups: UsbReadGroup[], key: string): UsbReadGroup | null {
  for (let i = 0; i < groups.length; i++) {
    if (groups[i].key === key) {
      return groups[i];
    }
  }
  return null;
}

function usbLabelForGroup(devices: ReadGroupUsbDevice[], key: string): string {
  for (let i = 0; i < devices.length; i++) {
    const device = devices[i];
    if (usbModelGroupKey(device.vendorId, device.productId) !== key) {
      continue;
    }
    if (device.productName.length > 0) {
      return device.productName;
    }
    if (device.name.length > 0) {
      return device.name;
    }
  }
  return key;
}

export function buildUsbReadGroups(disks: ReadGroupDisk[],
  volumes: ReadGroupVolume[], usbDevices: ReadGroupUsbDevice[]):
  UsbReadGroupList {
  const result = new UsbReadGroupList();
  let hasMountedVolume = false;

  // If a mounted/checking/ejecting volume cannot be attributed to any physical
  // disk reported by the system, it might belong to a USB device the user is
  // not about to eject. In that case a group-based claim cannot be proven
  // safe, so fail closed. An unmounted unclassified volume has no active
  // filesystem and does not block the selected groups.
  for (let i = 0; i < volumes.length; i++) {
    if (volumes[i].state !== 0) {
      hasMountedVolume = true;
    }
    if (volumes[i].state === 0) {
      continue;
    }
    let classified = false;
    for (let j = 0; j < disks.length; j++) {
      if (disks[j].diskId === volumes[i].diskId) {
        classified = true;
        break;
      }
    }
    if (!classified) {
      result.message = 'unclassified-volume';
      return result;
    }
  }

  // USB mass-storage devices are themselves discoverable even when the
  // system no longer reports an unmounted disk/volume after a safe eject.
  // Build groups from them first. When every reported external volume is
  // unmounted, a USB-only group cannot contain a known mounted filesystem and
  // is safe to select; this also makes selecting after ejection possible.
  for (let i = 0; i < usbDevices.length; i++) {
    const device = usbDevices[i];
    const key = usbModelGroupKey(device.vendorId, device.productId);
    let group = findGroup(result.groups, key);
    if (group === null) {
      group = new UsbReadGroup();
      group.key = key;
      group.vendorId = device.vendorId;
      group.productId = device.productId;
      group.label = usbLabelForGroup(usbDevices, key);
      result.groups.push(group);
    }
    group.usbDeviceCount++;
  }

  for (let i = 0; i < disks.length; i++) {
    const disk = disks[i];
    const key = usbModelGroupKey(disk.vendorId, disk.productId);
    const group = findGroup(result.groups, key);
    if (group === null) {
      // A card reader / SD card or another non-USB external disk. It is not
      // part of any claimable USB group.
      continue;
    }
    group.diskCount++;
    group.diskIds.push(disk.diskId);
  }

  // If any external volume is still mounted, a USB-only group might actually
  // be the device behind that mounted filesystem if disk metadata is
  // incomplete. Keep only groups attributable to reported external disks in
  // that case. With no mounted volume, a USB-only group has no reported
  // filesystem to protect and remains selectable.
  if (hasMountedVolume) {
    const attributable: UsbReadGroup[] = [];
    for (let i = 0; i < result.groups.length; i++) {
      if (result.groups[i].diskCount > 0) {
        attributable.push(result.groups[i]);
      }
    }
    result.groups = attributable;
  }

  for (let i = 0; i < result.groups.length; i++) {
    const group = result.groups[i];
    let volumeLabel = '';
    for (let j = 0; j < volumes.length; j++) {
      const volume = volumes[j];
      if (group.diskIds.indexOf(volume.diskId) < 0) {
        continue;
      }
      group.volumeCount++;
      group.totalSize += volume.totalSize;
      if (volume.state !== 0) {
        group.mountedCount++;
      }
      if (volumeLabel.length === 0 && volume.description.length > 0) {
        volumeLabel = volume.description;
      }
    }
    if (volumeLabel.length > 0) {
      group.label = volumeLabel;
    }
    if (group.diskCount > 1) {
      group.label = group.label + ' × ' + group.diskCount.toString();
    }
    group.ready = group.mountedCount === 0;
  }
  result.checked = true;
  return result;
}

export function checkUsbReadGroupsReady(list: UsbReadGroupList,
  selectedKeys: string[]): UsbReadGroupResult {
  const result = new UsbReadGroupResult();
  if (!list.checked || selectedKeys.length === 0) {
    return result;
  }
  result.checked = true;
  for (let i = 0; i < selectedKeys.length; i++) {
    const group = findGroup(list.groups, selectedKeys[i]);
    if (group === null) {
      // A previously selected disk can disappear from the volume request
      // after a safe eject. The worker still filters by the stored model key;
      // no mounted volume was reported for that key, so there is no known
      // mounted filesystem to protect. API failures are handled separately by
      // the caller's checked flag.
      continue;
    }
    if (!group.ready) {
      result.busy = true;
    }
  }
  return result;
}
