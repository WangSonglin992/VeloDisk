import volumeManager from '@ohos.file.volumeManager';
import usbManager from '@ohos.usbManager';
import {
  buildUsbReadGroups,
  checkUsbReadGroupsReady,
  ReadGroupDisk,
  ReadGroupUsbDevice,
  ReadGroupVolume,
  UsbReadGroupList,
  UsbReadGroupResult
} from './UsbReadGrouping';

function isMassStorageDevice(device: usbManager.USBDevice): boolean {
  for (let c = 0; c < device.configs.length; c++) {
    const config = device.configs[c];
    for (let i = 0; i < config.interfaces.length; i++) {
      if (config.interfaces[i].clazz === 8) {
        return true;
      }
    }
  }
  return false;
}

/**
 * Resolves what can safely be claimed for a SMART read. Selection is at the
 * USB vendor/product model-group level: public APIs do not expose a reliable
 * diskId -> USB bus/dev mapping, so identical models are intentionally kept
 * together. Other groups remain with the system and are never scanned.
 */
export class UsbReadScope {
  static async diagnostics(): Promise<string[]> {
    const lines: string[] = [];
    try {
      const volumes = await volumeManager.getExternalVolumeInfos();
      lines.push('External volumes: ' + volumes.length.toString());
      for (let i = 0; i < volumes.length; i++) {
        const volume = volumes[i];
        lines.push('  ' + volume.diskId + ' state=' + volume.state.toString() +
          ' fs=' + volume.fsType + ' size=' + volume.totalSize.toString() +
          ' label=' + volume.description);
      }
    } catch (error) {
      lines.push('External volumes error: ' + (error as Error).message);
    }
    try {
      const disks = await volumeManager.getExternalDiskInfos();
      lines.push('External disks: ' + disks.length.toString());
      for (let i = 0; i < disks.length; i++) {
        const disk = disks[i];
        lines.push('  ' + disk.diskId + ' type=' + disk.diskType.toString() +
          ' usb=' + disk.vendorId.toString() + ':' + disk.productId.toString() +
          ' volumes=' + disk.volumeIds.join(','));
      }
    } catch (error) {
      lines.push('External disks error: ' + (error as Error).message);
    }
    try {
      const devices = usbManager.getDevices();
      lines.push('USB devices: ' + devices.length.toString());
      for (let i = 0; i < devices.length; i++) {
        const device = devices[i];
        const classes: string[] = [];
        const interfaces: string[] = [];
        for (let c = 0; c < device.configs.length; c++) {
          const config = device.configs[c];
          for (let j = 0; j < config.interfaces.length; j++) {
            const iface = config.interfaces[j];
            classes.push(iface.clazz.toString());
            interfaces.push(iface.clazz.toString() + '/' +
              iface.subClass.toString() + '/' + iface.protocol.toString());
          }
        }
        lines.push('  bus=' + device.busNum.toString() + ' addr=' +
          device.devAddress.toString() + ' usb=' + device.vendorId.toString() +
          ':' + device.productId.toString() + ' class=' + classes.join(',') +
          ' iface=' + interfaces.join(',') + ' name=' + device.name +
          ' manufacturer=' + device.manufacturerName +
          ' product=' + device.productName + ' bcdDevice=' + device.version);
      }
    } catch (error) {
      lines.push('USB devices error: ' + (error as Error).message);
    }
    const groups = await UsbReadScope.listGroups();
    lines.push('Read groups: checked=' + groups.checked.toString() +
      ' count=' + groups.groups.length.toString());
    for (let i = 0; i < groups.groups.length; i++) {
      const group = groups.groups[i];
      lines.push('  ' + group.key + ' disks=' + group.diskCount.toString() +
        ' volumes=' + group.volumeCount.toString() +
        ' mounted=' + group.mountedCount.toString() +
        ' usbDevices=' + group.usbDeviceCount.toString() +
        ' ready=' + group.ready.toString() + ' label=' + group.label);
    }
    return lines;
  }

  static async listGroups(): Promise<UsbReadGroupList> {
    const result = new UsbReadGroupList();
    let disks: volumeManager.ExternalDiskInfo[] | undefined = undefined;
    let volumes: volumeManager.ExternalVolumeInfo[] | undefined = undefined;
    let devices: usbManager.USBDevice[] | undefined = undefined;
    try {
      disks = await volumeManager.getExternalDiskInfos();
      volumes = await volumeManager.getExternalVolumeInfos();
      devices = usbManager.getDevices();
    } catch (error) {
      return result;
    }
    if (disks === undefined || volumes === undefined || devices === undefined) {
      return result;
    }

    const diskInputs: ReadGroupDisk[] = [];
    for (let i = 0; i < disks.length; i++) {
      const disk = disks[i];
      diskInputs.push({
        diskId: disk.diskId,
        vendorId: disk.vendorId,
        productId: disk.productId
      });
    }
    const volumeInputs: ReadGroupVolume[] = [];
    for (let i = 0; i < volumes.length; i++) {
      const volume = volumes[i];
      volumeInputs.push({
        volumeId: volume.volumeId,
        diskId: volume.diskId,
        state: volume.state,
        description: volume.description,
        totalSize: volume.totalSize
      });
    }
    const usbInputs: ReadGroupUsbDevice[] = [];
    for (let i = 0; i < devices.length; i++) {
      const device = devices[i];
      if (!isMassStorageDevice(device)) {
        continue;
      }
      usbInputs.push({
        vendorId: device.vendorId,
        productId: device.productId,
        name: device.name,
        productName: device.productName
      });
    }
    return buildUsbReadGroups(diskInputs, volumeInputs, usbInputs);
  }

  static async checkReady(selectedKeys: string[]): Promise<UsbReadGroupResult> {
    const list = await UsbReadScope.listGroups();
    return checkUsbReadGroupsReady(list, selectedKeys);
  }
}
