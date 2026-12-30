/**
 * Serial-number privacy helpers shared by the device page and exports.
 *
 * The default view keeps only the first half of a serial number and replaces
 * the rest with bullets. Odd lengths hide the larger half so at least half of
 * the value is always masked.
 */
export function maskSerialHalf(serial: string): string {
  if (serial.length === 0) {
    return '';
  }
  const visible = Math.floor(serial.length / 2);
  let masked = serial.substring(0, visible);
  for (let i = visible; i < serial.length; i++) {
    masked += '•';
  }
  return masked;
}
