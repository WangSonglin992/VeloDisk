/**
 * Path candidates for creating a new benchmark file under a picked folder.
 *
 * The system picker returns a "file://docs/..." document URI (for example
 * "file://docs/storage/External/<volume>/<dir>"). fs.open with CREATE needs a
 * real path for a file that does not exist yet; converting with FileUri first
 * is what the platform's DOWNLOAD-mode sample does. Some external volumes are
 * mounted under /storage/External while volumeManager reports
 * /mnt/data/external, so both forms are tried before the raw URI.
 *
 * Pure function kept separate from BenchmarkService so Node tests can verify
 * candidate ordering without HarmonyOS imports.
 */
export function benchmarkPathCandidates(uriOrPath: string, convertedPath: string): string[] {
  const list: string[] = [];
  const add = (value: string): void => {
    if (value.length > 0 && list.indexOf(value) < 0) {
      list.push(value);
    }
  };
  add(convertedPath);
  const marker = 'file://docs/storage/External/';
  if (uriOrPath.startsWith(marker)) {
    let rest = uriOrPath.substring(marker.length);
    try {
      rest = decodeURIComponent(rest);
    } catch (error) {
    }
    add('/storage/External/' + rest);
    add('/mnt/data/external/' + rest);
  }
  if (uriOrPath.startsWith('file://')) {
    add(uriOrPath);
  }
  return list;
}
