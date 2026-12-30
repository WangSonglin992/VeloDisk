import assert from 'node:assert/strict';

// The guard intentionally waits between two samples. Make that wait
// immediate in the unit test so transitions can be exercised.
(globalThis as { setTimeout?: unknown }).setTimeout = (callback: () => void): number => {
  callback();
  return 0;
};

interface Volume {
  volumeId: string;
  uuid: string;
  path: string;
  state: number;
  freeSize: number;
  description: string;
  totalSize: number;
  fsType: string;
  diskId: string;
}

function volume(id: string, state: number, freeSize: number): Volume {
  return {
    volumeId: 'vol-' + id, uuid: id, path: '/mnt/data/external/' + id,
    state, freeSize, description: 'Drive ' + id, totalSize: 4000000000000,
    fsType: 'ntfs', diskId: 'disk-' + id
  };
}

let snapshots: Volume[][] = [];
let snapshotIndex = 0;
let throwOnRead = false;
(globalThis as { __volumeResponse?: () => Volume[] }).__volumeResponse = (): Volume[] => {
  if (throwOnRead) {
    throw new Error('volume service unavailable');
  }
  if (snapshots.length === 0) {
    return [];
  }
  const index = snapshotIndex < snapshots.length ? snapshotIndex : snapshots.length - 1;
  snapshotIndex++;
  return snapshots[index];
};

function sample(before: Volume[], after: Volume[]): void {
  snapshots = [before, after];
  snapshotIndex = 0;
}

const { DiskActivityGuard } = await import('./DiskActivityGuard.ts');

// Stable mounted volumes => idle.
sample([volume('a', 2, 100)], [volume('a', 2, 100)]);
let result = await DiskActivityGuard.checkExternalVolumes();
assert.equal(result.checked, true);
assert.equal(result.busy, false);

// Capacity movement => write/delete activity.
sample([volume('a', 2, 100)], [volume('a', 2, 80)]);
result = await DiskActivityGuard.checkExternalVolumes();
assert.equal(result.checked, true);
assert.equal(result.busy, true);

// A read that claims every attached USB disk must also notice activity on a
// different volume.
sample([volume('a', 2, 100), volume('b', 2, 200)],
  [volume('a', 2, 100), volume('b', 2, 150)]);
result = await DiskActivityGuard.checkExternalVolumes();
assert.equal(result.busy, true);

// A volume under check/eject (or changing state) => occupied.
sample([volume('a', 1, 100)], [volume('a', 1, 100)]);
result = await DiskActivityGuard.checkExternalVolumes();
assert.equal(result.busy, true);
sample([volume('a', 2, 100)], [volume('a', 3, 100)]);
result = await DiskActivityGuard.checkExternalVolumes();
assert.equal(result.busy, true);

// A disconnecting volume must not be treated as idle.
sample([volume('a', 2, 100)], []);
result = await DiskActivityGuard.checkExternalVolumes();
assert.equal(result.busy, true);

// Volume API failures are explicitly inconclusive, not "idle".
throwOnRead = true;
result = await DiskActivityGuard.checkExternalVolumes();
throwOnRead = false;
assert.equal(result.checked, false);
assert.equal(result.busy, false);

// When checking one benchmark target, another volume's activity is ignored.
sample([volume('a', 2, 100), volume('b', 2, 200)],
  [volume('a', 2, 100), volume('b', 2, 1)]);
result = await DiskActivityGuard.checkExternalVolumes('a');
assert.equal(result.checked, true);
assert.equal(result.busy, false);

// A specified benchmark target that vanished is reported as unusable.
sample([], []);
result = await DiskActivityGuard.checkExternalVolumes('a');
assert.equal(result.checked, true);
assert.equal(result.busy, true);

// The strict SMART takeover gate never treats a mounted (or transient) volume
// as safe to force-claim. Only unmounted state 0 is accepted.
sample([volume('a', 0, 0)], [volume('a', 0, 0)]);
result = await DiskActivityGuard.checkTakeoverReady();
assert.equal(result.checked, true);
assert.equal(result.busy, false);

sample([volume('a', 2, 100)], [volume('a', 2, 100)]);
result = await DiskActivityGuard.checkTakeoverReady();
assert.equal(result.checked, true);
assert.equal(result.busy, true);

// Checking and ejecting are transitional states, never ready to claim.
sample([volume('a', 1, 100)], [volume('a', 1, 100)]);
result = await DiskActivityGuard.checkTakeoverReady();
assert.equal(result.checked, true);
assert.equal(result.busy, true);

sample([volume('a', 0, 0), volume('b', 2, 100)],
  [volume('a', 0, 0), volume('b', 2, 100)]);
result = await DiskActivityGuard.checkTakeoverReady();
assert.equal(result.busy, true);

sample([volume('a', 3, 100)], [volume('a', 3, 100)]);
result = await DiskActivityGuard.checkTakeoverReady();
assert.equal(result.busy, true);

// With no mounted external volumes reported, the scan is not blocked by a
// mounted filesystem; an empty result is therefore accepted.
sample([], []);
result = await DiskActivityGuard.checkTakeoverReady();
assert.equal(result.checked, true);
assert.equal(result.busy, false);

throwOnRead = true;
result = await DiskActivityGuard.checkTakeoverReady();
throwOnRead = false;
assert.equal(result.checked, false);
assert.equal(result.busy, false);

console.log('Disk activity guard tests passed');
