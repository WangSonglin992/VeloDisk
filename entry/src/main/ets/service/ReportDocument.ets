/**
 * Shared, style-independent report model. The health page and the benchmark
 * page both build one of these; TXT and PNG exporters consume it unchanged.
 * Keeping the document pure also lets Node tests exercise the text serializer.
 */
export class ReportPair {
  label: string = '';
  value: string = '';
  emphasis: boolean = false;
  mono: boolean = false;

  constructor(label: string, value: string, mono: boolean = false, emphasis: boolean = false) {
    this.label = label;
    this.value = value;
    this.mono = mono;
    this.emphasis = emphasis;
  }
}

export class ReportTableRow {
  cells: string[] = [];
  /** 0 = normal, 1 = caution, 2 = bad */
  level: number = 0;

  constructor(cells: string[], level: number = 0) {
    this.cells = cells;
    this.level = level;
  }
}

export class ReportSection {
  title: string = '';
  pairs: ReportPair[] = [];
  headers: string[] = [];
  rows: ReportTableRow[] = [];
  /** Relative column widths for the PNG table; TXT ignores them. */
  colWidths: number[] = [];
  /** Column indexes rendered in monospace in the PNG table. */
  monoColumns: number[] = [];
  notes: string[] = [];
  /** When true pairs are laid out two per row in PNG. */
  pairsInTwoColumns: boolean = true;
}

export class ReportDocument {
  appName: string = 'VeloDisk';
  appVersion: string = '';
  /** e.g. 健康报告 / Benchmark Report */
  title: string = '';
  /** Big line under the header: disk model for health, profile for benchmark. */
  subtitle: string = '';
  /** Small line under the subtitle: bus, capacity, health. */
  meta: string = '';
  generatedAt: string = '';
  fileNamePrefix: string = 'VeloDisk-Report';
  /** Report paper accent; exported files stay light but follow the UI style. */
  accentColor: string = '#0A59F7';
  kpis: ReportPair[] = [];
  sections: ReportSection[] = [];
  footer: string = '';
}

export function sanitizeFilePrefix(value: string): string {
  let out = '';
  for (let i = 0; i < value.length; i++) {
    const ch = value.charAt(i);
    const code = value.charCodeAt(i);
    const illegal = code < 0x20 || '<>:"/\\|?*'.indexOf(ch) >= 0;
    out += illegal ? '-' : ch;
  }
  while (out.length > 0 && (out.charAt(out.length - 1) === '.' ||
    out.charAt(out.length - 1) === ' ')) {
    out = out.substring(0, out.length - 1);
  }
  if (out.length === 0) {
    return 'VeloDisk-Report';
  }
  const reserved: string[] = ['CON', 'PRN', 'AUX', 'NUL', 'COM1', 'COM2', 'COM3',
    'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9', 'LPT1', 'LPT2', 'LPT3',
    'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9'];
  if (reserved.indexOf(out.toUpperCase()) >= 0) {
    return 'VeloDisk-' + out;
  }
  return out;
}

function timestampPart(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

/** Local-time stamp used in file names, e.g. 20261230-010500. */
export function fileTimestamp(date: Date): string {
  return date.getFullYear().toString() +
    timestampPart(date.getMonth() + 1) + timestampPart(date.getDate()) + '-' +
    timestampPart(date.getHours()) + timestampPart(date.getMinutes()) +
    timestampPart(date.getSeconds());
}

/** Human readable local-time stamp for the report body. */
export function displayTimestamp(date: Date): string {
  return date.getFullYear().toString() + '-' + timestampPart(date.getMonth() + 1) +
    '-' + timestampPart(date.getDate()) + ' ' + timestampPart(date.getHours()) +
    ':' + timestampPart(date.getMinutes()) + ':' + timestampPart(date.getSeconds());
}
