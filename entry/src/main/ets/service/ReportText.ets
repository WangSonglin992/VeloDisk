import { ReportDocument, ReportPair, ReportSection, ReportTableRow } from './ReportDocument';

function isWide(code: number): boolean {
  return code >= 0x1100 && (
    (code >= 0x2E80 && code <= 0xA4CF) ||
    (code >= 0xAC00 && code <= 0xD7A3) ||
    (code >= 0xF900 && code <= 0xFAFF) ||
    (code >= 0xFE30 && code <= 0xFE4F) ||
    (code >= 0xFF00 && code <= 0xFF60) ||
    (code >= 0xFFE0 && code <= 0xFFE6)
  );
}

export function displayWidth(value: string): number {
  let width = 0;
  for (let i = 0; i < value.length; i++) {
    width += isWide(value.charCodeAt(i)) ? 2 : 1;
  }
  return width;
}

export function padDisplay(value: string, width: number): string {
  const current = displayWidth(value);
  if (current >= width) {
    return value;
  }
  return value + new Array<string>(width - current + 1).join(' ');
}

function pairsLines(pairs: ReportPair[]): string[] {
  const lines: string[] = [];
  for (let i = 0; i < pairs.length; i++) {
    const pair = pairs[i];
    lines.push(pair.label + ': ' + pair.value);
  }
  return lines;
}

function tableLines(section: ReportSection): string[] {
  const lines: string[] = [];
  if (section.headers.length === 0) {
    return lines;
  }
  const widths: number[] = [];
  for (let c = 0; c < section.headers.length; c++) {
    widths.push(displayWidth(section.headers[c]));
  }
  for (let r = 0; r < section.rows.length; r++) {
    const row = section.rows[r];
    for (let c = 0; c < row.cells.length && c < widths.length; c++) {
      const w = displayWidth(row.cells[c]);
      if (w > widths[c]) {
        widths[c] = w;
      }
    }
  }
  let header = '';
  for (let c = 0; c < section.headers.length; c++) {
    header += (c === 0 ? '' : '  ') + padDisplay(section.headers[c],
      c === section.headers.length - 1 ? 0 : widths[c]);
  }
  lines.push(header);
  let rule = '';
  for (let c = 0; c < widths.length; c++) {
    rule += (c === 0 ? '' : '  ') + padDisplay('', widths[c]).replace(/ /g, '-');
  }
  lines.push(rule);
  for (let r = 0; r < section.rows.length; r++) {
    const row = section.rows[r];
    let text = '';
    for (let c = 0; c < row.cells.length; c++) {
      const isLast = c === row.cells.length - 1;
      text += (c === 0 ? '' : '  ') + padDisplay(row.cells[c], isLast ? 0 : widths[c]);
    }
    lines.push(text);
  }
  return lines;
}

/**
 * Serializes a report to UTF-8-friendly text. The returned string includes a
 * BOM and CRLF line endings so it opens cleanly in Windows Notepad as well as
 * on-device editors. No file I/O happens here.
 */
export function reportToText(doc: ReportDocument): string {
  const lines: string[] = [];
  lines.push(doc.appName + ' · ' + doc.title);
  if (doc.appVersion.length > 0) {
    lines.push(doc.appVersion);
  }
  if (doc.generatedAt.length > 0) {
    lines.push(doc.generatedAt);
  }
  lines.push('');
  if (doc.subtitle.length > 0) {
    lines.push(doc.subtitle);
  }
  if (doc.meta.length > 0) {
    lines.push(doc.meta);
  }
  if (doc.subtitle.length > 0 || doc.meta.length > 0) {
    lines.push('');
  }
  if (doc.kpis.length > 0) {
    const kpiLines = pairsLines(doc.kpis);
    for (let i = 0; i < kpiLines.length; i++) {
      lines.push(kpiLines[i]);
    }
    lines.push('');
  }
  for (let s = 0; s < doc.sections.length; s++) {
    const section = doc.sections[s];
    lines.push('[' + section.title + ']');
    lines.push('');
    const pairs = pairsLines(section.pairs);
    for (let i = 0; i < pairs.length; i++) {
      lines.push(pairs[i]);
    }
    if (section.pairs.length > 0) {
      lines.push('');
    }
    const table = tableLines(section);
    for (let i = 0; i < table.length; i++) {
      lines.push(table[i]);
    }
    if (table.length > 0) {
      lines.push('');
    }
    for (let i = 0; i < section.notes.length; i++) {
      lines.push(section.notes[i]);
      lines.push('');
    }
  }
  if (doc.footer.length > 0) {
    lines.push('------------------------------------------------------------');
    lines.push(doc.footer);
  }
  return '\uFEFF' + lines.join('\r\n') + '\r\n';
}
