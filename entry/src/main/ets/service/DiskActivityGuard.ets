import volumeManager from '@ohos.file.volumeManager';

/**
 * Best-effort preflight for removable volumes. HarmonyOS does not expose a
 * public "who has this file open" or block-I/O-busy query to normal apps, so
 * this checks the signals that are available: volume state and capacity
 * changes over a short observation window. It cannot observe a read-only
 * open, a process waiting on buffered data, or a race that starts after this
 * check; callers must keep the user-facing risk confirmation.
 */
export class DiskActivityResult {
  checked: boolean = false;
  busy: boolean = false;
}

function volumeKey(volume: volumeManager.ExternalVolumeInfo): string {
  if (volume.uuid.length > 0) {
    return volume.uuid;
  }
  if (volume.path.length > 0) {
    return volume.path;
  }
  return volume.volumeId;
}

function findMatchingVolume(volumes: volumeManager.ExternalVolumeInfo[],
  key: string): volumeManager.ExternalVolumeInfo | null {
  for (let i = 0; i < volumes.length; i++) {
    if (volumeKey(volumes[i]) === key) {
      return volumes[i];
    }
  }
  return null;
}

export class DiskActivityGuard {
  private static delay(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  /**
   * Strict gate for a forced USB takeover: every external volume reported by
   * the system must already be unmounted (state 0). Unlike
   * checkExternalVolumes(), this does not try to infer whether a mounted
   * filesystem looks idle. A mounted volume can receive new writes immediately
   * after any activity sample, so it must be ejected before SMART is read.
   */
  static async checkTakeoverReady(): Promise<DiskActivityResult> {
    const result = new DiskActivityResult();
    let volumes: volumeManager.ExternalVolumeInfo[] | undefined;
    try {
      volumes = await volumeManager.getExternalVolumeInfos();
    } catch (error) {
      return result;
    }
    if (volumes === undefined) {
      return result;
    }
    result.checked = true;
    for (let i = 0; i < volumes.length; i++) {
      if (volumes[i].state !== 0) {
        result.busy = true;
        return result;
      }
    }
    return result;
  }

  static async checkExternalVolumes(onlyVolumeId: string = ''): Promise<DiskActivityResult> {
    const result = new DiskActivityResult();
    let first: volumeManager.ExternalVolumeInfo[] | undefined;
    try {
      first = await volumeManager.getExternalVolumeInfos();
    } catch (error) {
      return result;
    }
    if (first === undefined) {
      return result;
    }
    let before: volumeManager.ExternalVolumeInfo[] = [];
    for (let i = 0; i < first.length; i++) {
      if (onlyVolumeId.length === 0 || volumeKey(first[i]) === onlyVolumeId) {
        before.push(first[i]);
      }
    }
    if (onlyVolumeId.length > 0 && before.length === 0) {
      // The requested volume disappeared before it could be checked.
      result.checked = true;
      result.busy = true;
      return result;
    }
    result.checked = true;
    if (before.length === 0) {
      return result;
    }
    for (let i = 0; i < before.length; i++) {
      if (before[i].state === 1 || before[i].state === 3) {
        result.busy = true;
        return result;
      }
    }

    await DiskActivityGuard.delay(1000);
    let second: volumeManager.ExternalVolumeInfo[] | undefined;
    try {
      second = await volumeManager.getExternalVolumeInfos();
    } catch (error) {
      result.checked = false;
      return result;
    }
    if (second === undefined) {
      result.checked = false;
      return result;
    }

    if (onlyVolumeId.length === 0) {
      if (second.length !== before.length) {
        // A volume appeared or disappeared during the observation window.
        result.busy = true;
        return result;
      }
    }

    for (let i = 0; i < before.length; i++) {
      const previous = before[i];
      const current = findMatchingVolume(second, volumeKey(previous));
      if (current === null) {
        result.busy = true;
        return result;
      }
      if (previous.state !== current.state ||
        previous.state === 1 || previous.state === 3) {
        result.busy = true;
        return result;
      }
      if (previous.state === 2 && previous.freeSize !== current.freeSize) {
        // Allocation/free-space movement is observable write/delete
        // activity. Reads do not change this value.
        result.busy = true;
        return result;
      }
    }
    return result;
  }
}
