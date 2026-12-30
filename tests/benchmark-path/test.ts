import assert from 'node:assert/strict';
import { benchmarkPathCandidates } from './BenchmarkPath.ts';

const base = 'file://docs/storage/External/16EC7FAEEC7F86B1/test/';
const file = base + 'DiskInfoBench-1.tmp';
const converted = '/storage/External/16EC7FAEEC7F86B1/test/DiskInfoBench-1.tmp';
const candidates = benchmarkPathCandidates(file, converted);
// The converted path MUST come first. The raw document URI used to be opened
// directly with CREATE, which failed with 13900002 on external volumes.
assert.equal(candidates[0], converted);
assert.ok(candidates.indexOf('file://docs/storage/External/16EC7FAEEC7F86B1/test/DiskInfoBench-1.tmp') >= 0);
assert.ok(candidates.indexOf('/mnt/data/external/16EC7FAEEC7F86B1/test/DiskInfoBench-1.tmp') >= 0);
// The /storage path is not duplicated when FileUri already produced it.
assert.equal(candidates.filter((value) => value === converted).length, 1);

// A folder outside External keeps the converted path and the raw URI only.
const userUri = 'file://docs/storage/Users/currentUser/Download/a/DiskInfoBench-2.tmp';
const userCandidates = benchmarkPathCandidates(userUri,
  '/storage/Users/currentUser/Download/a/DiskInfoBench-2.tmp');
assert.deepEqual(userCandidates, [
  '/storage/Users/currentUser/Download/a/DiskInfoBench-2.tmp', userUri
]);

// Percent-encoded folder names are decoded for the mount-path fallbacks.
const encoded = benchmarkPathCandidates(
  'file://docs/storage/External/VOL/dir%20name/a.tmp', '');
assert.ok(encoded.indexOf('/storage/External/VOL/dir name/a.tmp') >= 0);
assert.ok(encoded.indexOf('/mnt/data/external/VOL/dir name/a.tmp') >= 0);

// Non-URI path input does not gain a spurious file:// candidate.
assert.deepEqual(benchmarkPathCandidates('/tmp/a.tmp', '/tmp/a.tmp'), ['/tmp/a.tmp']);
console.log('Benchmark path candidate tests passed');
