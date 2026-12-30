import { image } from '@kit.ImageKit';
import { LengthMetricsUnit } from '@kit.ArkUI';
import {
  ReportDocument,
  ReportPair,
  ReportSection
} from './ReportDocument';

const PAGE_WIDTH: number = 1400;
const MARGIN: number = 64;
const CONTENT_WIDTH: number = PAGE_WIDTH - MARGIN * 2;
const BOTTOM_MARGIN: number = 56;

const INK: string = '#111827';
const SECONDARY: string = '#5B6675';
const TERTIARY: string = '#8B95A5';
const HAIRLINE: string = '#E5E7EB';
const CARD: string = '#F6F8FB';
const HEADER_BG: string = '#F0F3F7';
const ACCENT: string = '#0A59F7';
const CAUTION_ROW: string = '#FFF7E6';
const BAD_ROW: string = '#FDECEC';

class DrawOp {
  kind: string = 'text';
  x: number = 0;
  y: number = 0;
  w: number = 0;
  h: number = 0;
  radius: number = 0;
  color: string = INK;
  text: string = '';
  font: string = '';
  align: CanvasTextAlign = 'left';
  x2: number = 0;
  y2: number = 0;
  lineWidth: number = 1;
}

class LayoutBuilder {
  ops: DrawOp[] = [];
  y: number = 56;
  private measureContext: OffscreenCanvasRenderingContext2D;

  constructor(measureContext: OffscreenCanvasRenderingContext2D) {
    this.measureContext = measureContext;
  }

  private width(text: string, font: string): number {
    this.measureContext.font = font;
    return this.measureContext.measureText(text).width;
  }

  private wrap(text: string, font: string, maxWidth: number): string[] {
    const lines: string[] = [];
    const paragraphs = text.split('\n');
    for (let p = 0; p < paragraphs.length; p++) {
      const paragraph = paragraphs[p];
      if (paragraph.length === 0) {
        lines.push('');
        continue;
      }
      let line = '';
      let i = 0;
      while (i < paragraph.length) {
        // Keep Latin words together where possible; CJK breaks per character.
        let token = '';
        const code = paragraph.charCodeAt(i);
        const isCjk = code >= 0x2E80;
        if (paragraph.charAt(i) === ' ') {
          token = ' ';
          i++;
        } else if (isCjk) {
          token = paragraph.charAt(i);
          i++;
        } else {
          while (i < paragraph.length) {
            const ch = paragraph.charAt(i);
            const c = paragraph.charCodeAt(i);
            if (ch === ' ' || c >= 0x2E80) {
              break;
            }
            token += ch;
            i++;
          }
        }
        const candidate = line + token;
        if (line.length > 0 && this.width(candidate, font) > maxWidth) {
          lines.push(line);
          line = token === ' ' ? '' : token;
          // A single Latin token can still be wider than the line.
          while (line.length > 0 && this.width(line, font) > maxWidth) {
            let cut = line.length - 1;
            while (cut > 1 && this.width(line.substring(0, cut), font) > maxWidth) {
              cut--;
            }
            lines.push(line.substring(0, cut));
            line = line.substring(cut);
          }
        } else {
          line = candidate;
        }
      }
      if (line.length > 0) {
        lines.push(line);
      }
    }
    return lines;
  }

  private fit(text: string, font: string, maxWidth: number): string {
    if (this.width(text, font) <= maxWidth) {
      return text;
    }
    let end = text.length;
    while (end > 1) {
      end--;
      const candidate = text.substring(0, end) + '…';
      if (this.width(candidate, font) <= maxWidth) {
        return candidate;
      }
    }
    return '…';
  }

  private text(x: number, y: number, text: string, font: string, color: string,
    align: CanvasTextAlign = 'left', maxWidth: number = 0): void {
    if (text.length === 0) {
      return;
    }
    const op = new DrawOp();
    op.kind = 'text';
    op.x = x;
    op.y = y;
    op.text = maxWidth > 0 ? this.fit(text, font, maxWidth) : text;
    op.font = font;
    op.color = color;
    op.align = align;
    this.ops.push(op);
  }

  private rect(x: number, y: number, w: number, h: number, color: string,
    radius: number = 0): void {
    const op = new DrawOp();
    op.kind = 'rect';
    op.x = x;
    op.y = y;
    op.w = w;
    op.h = h;
    op.color = color;
    op.radius = radius;
    this.ops.push(op);
  }

  private line(y: number, color: string = HAIRLINE): void {
    const op = new DrawOp();
    op.kind = 'line';
    op.x = MARGIN;
    op.y = y;
    op.x2 = PAGE_WIDTH - MARGIN;
    op.y2 = y;
    op.color = color;
    this.ops.push(op);
  }

  private pairRows(pairs: ReportPair[], twoColumns: boolean): void {
    if (pairs.length === 0) {
      return;
    }
    const columns = twoColumns ? 2 : 1;
    const columnWidth = CONTENT_WIDTH / columns;
    const labelWidth = twoColumns ? columnWidth * 0.40 : columnWidth * 0.28;
    for (let i = 0; i < pairs.length; i += columns) {
      for (let c = 0; c < columns; c++) {
        const index = i + c;
        if (index >= pairs.length) {
          break;
        }
        const pair = pairs[index];
        const x = MARGIN + c * columnWidth;
        const labelFont = 'normal 14px sans-serif';
        this.text(x, this.y, pair.label, labelFont, SECONDARY, 'left', labelWidth - 12);
        const valueFont = (pair.mono ? 'normal ' : 'bold ') + '16px ' +
          (pair.mono ? 'monospace' : 'sans-serif');
        this.text(x + labelWidth, this.y - 2, pair.value, valueFont,
          pair.emphasis ? ACCENT : INK, 'left', columnWidth - labelWidth - 16);
      }
      this.y += 34;
    }
    this.y += 12;
  }

  private table(section: ReportSection): void {
    const count = section.headers.length;
    if (count === 0) {
      return;
    }
    const widths: number[] = [];
    let totalWeight = 0;
    for (let c = 0; c < count; c++) {
      const weight = c < section.colWidths.length ? section.colWidths[c] : 1;
      widths.push(weight);
      totalWeight += weight;
    }
    const columnX: number[] = [];
    const columnW: number[] = [];
    let x = MARGIN;
    for (let c = 0; c < count; c++) {
      columnX.push(x);
      const w = CONTENT_WIDTH * widths[c] / totalWeight;
      columnW.push(w);
      x += w;
    }
    this.rect(MARGIN, this.y, CONTENT_WIDTH, 44, HEADER_BG, 8);
    for (let c = 0; c < count; c++) {
      this.text(columnX[c] + 14, this.y + 13, section.headers[c],
        'bold 14px sans-serif', SECONDARY, 'left', columnW[c] - 26);
    }
    this.y += 44;
    for (let r = 0; r < section.rows.length; r++) {
      const row = section.rows[r];
      if (row.level === 1) {
        this.rect(MARGIN, this.y, CONTENT_WIDTH, 36, CAUTION_ROW);
      } else if (row.level === 2) {
        this.rect(MARGIN, this.y, CONTENT_WIDTH, 36, BAD_ROW);
      } else if (r % 2 === 1) {
        this.rect(MARGIN, this.y, CONTENT_WIDTH, 36, '#FBFCFD');
      }
      for (let c = 0; c < count && c < row.cells.length; c++) {
        const mono = section.monoColumns.indexOf(c) >= 0;
        const font = 'normal 15px ' + (mono ? 'monospace' : 'sans-serif');
        const color = row.level === 2 ? '#B91C1C' :
          (row.level === 1 ? '#B45309' : INK);
        this.text(columnX[c] + 14, this.y + 9, row.cells[c], font, color,
          'left', columnW[c] - 26);
      }
      this.line(this.y + 36, '#EEF1F5');
      this.y += 36;
    }
    this.y += 18;
  }

  build(doc: ReportDocument): number {
    const accent = doc.accentColor.length > 0 ? doc.accentColor : ACCENT;
    // Header.
    this.text(MARGIN + 84, 58, doc.appName, 'bold 28px sans-serif', INK);
    this.text(MARGIN + 84, 95, doc.title, 'normal 18px sans-serif', SECONDARY);
    this.text(PAGE_WIDTH - MARGIN, 62, doc.generatedAt, 'normal 15px sans-serif',
      TERTIARY, 'right');
    this.rect(MARGIN, 152, CONTENT_WIDTH, 3, accent);
    this.y = 186;

    if (doc.subtitle.length > 0) {
      const lines = this.wrap(doc.subtitle, 'bold 30px sans-serif', CONTENT_WIDTH);
      for (let i = 0; i < lines.length; i++) {
        this.text(MARGIN, this.y, lines[i], 'bold 30px sans-serif', INK);
        this.y += 40;
      }
    }
    if (doc.meta.length > 0) {
      const lines = this.wrap(doc.meta, 'normal 17px sans-serif', CONTENT_WIDTH);
      for (let i = 0; i < lines.length; i++) {
        this.text(MARGIN, this.y, lines[i], 'normal 17px sans-serif', SECONDARY);
        this.y += 26;
      }
    }
    this.y += 16;

    // KPI cards.
    if (doc.kpis.length > 0) {
      const columns = doc.kpis.length < 4 ? doc.kpis.length : 4;
      const gap = 16;
      const cardWidth = (CONTENT_WIDTH - gap * (columns - 1)) / columns;
      const cardHeight = 112;
      for (let i = 0; i < doc.kpis.length; i++) {
        const pair = doc.kpis[i];
        const col = i % columns;
        const row = Math.floor(i / columns);
        const x = MARGIN + col * (cardWidth + gap);
        const y = this.y + row * (cardHeight + gap);
        this.rect(x, y, cardWidth, cardHeight, CARD, 12);
        this.rect(x, y + 18, 4, 28, accent, 2);
        this.text(x + 20, y + 18, pair.label, 'normal 15px sans-serif',
          SECONDARY, 'left', cardWidth - 40);
        const valueFont = 'bold 28px ' + (pair.mono ? 'monospace' : 'sans-serif');
        this.text(x + 20, y + 52, pair.value, valueFont, INK, 'left', cardWidth - 40);
      }
      const rows = Math.floor((doc.kpis.length + columns - 1) / columns);
      this.y += rows * (cardHeight + gap) + 8;
    }

    // Sections.
    for (let s = 0; s < doc.sections.length; s++) {
      const section = doc.sections[s];
      this.rect(MARGIN, this.y + 5, 4, 22, accent, 2);
      this.text(MARGIN + 16, this.y, section.title, 'bold 22px sans-serif', INK);
      this.y += 42;
      this.pairRows(section.pairs, section.pairsInTwoColumns);
      this.table(section);
      for (let n = 0; n < section.notes.length; n++) {
        const lines = this.wrap(section.notes[n], 'normal 14px sans-serif', CONTENT_WIDTH);
        for (let l = 0; l < lines.length; l++) {
          this.text(MARGIN, this.y, lines[l], 'normal 14px sans-serif', SECONDARY);
          this.y += 22;
        }
        this.y += 6;
      }
      this.y += 10;
    }

    this.y += 12;
    this.line(this.y);
    this.y += 18;
    if (doc.footer.length > 0) {
      const lines = this.wrap(doc.footer, 'normal 13px sans-serif', CONTENT_WIDTH);
      for (let i = 0; i < lines.length; i++) {
        this.text(MARGIN, this.y, lines[i], 'normal 13px sans-serif', TERTIARY);
        this.y += 20;
      }
    }
    return Math.ceil(this.y + BOTTOM_MARGIN);
  }
}

function applyOps(ctx: OffscreenCanvasRenderingContext2D, ops: DrawOp[]): void {
  ctx.textBaseline = 'top';
  for (let i = 0; i < ops.length; i++) {
    const op = ops[i];
    if (op.kind === 'rect') {
      ctx.fillStyle = op.color;
      ctx.beginPath();
      if (op.radius > 0) {
        ctx.roundRect(op.x, op.y, op.w, op.h, op.radius);
      } else {
        ctx.rect(op.x, op.y, op.w, op.h);
      }
      ctx.fill();
    } else if (op.kind === 'line') {
      ctx.strokeStyle = op.color;
      ctx.lineWidth = op.lineWidth;
      ctx.beginPath();
      ctx.moveTo(op.x, op.y);
      ctx.lineTo(op.x2, op.y2);
      ctx.stroke();
    } else {
      ctx.font = op.font;
      ctx.fillStyle = op.color;
      ctx.textAlign = op.align;
      ctx.textBaseline = 'top';
      ctx.fillText(op.text, op.x, op.y);
    }
  }
}

/**
 * Renders a report to a white "paper" PNG using an OffscreenCanvas. The report
 * theme intentionally does not follow Crystal/Nocturne so exported files stay
 * printable and readable. Can be called on the UI thread without mounting a
 * component; the caller owns (and must release) the returned PixelMap.
 */
export function renderReportImage(doc: ReportDocument,
  logo: image.PixelMap | null): image.PixelMap {
  const measureCanvas = new OffscreenCanvas(1, 1, LengthMetricsUnit.PX);
  const measureContext = measureCanvas.getContext('2d');
  const builder = new LayoutBuilder(measureContext);
  const height = builder.build(doc);

  const canvas = new OffscreenCanvas(PAGE_WIDTH, height, LengthMetricsUnit.PX);
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, PAGE_WIDTH, height);
  applyOps(ctx, builder.ops);
  if (logo !== null) {
    // The real application icon, loaded by the exporter from app resources.
    try {
      ctx.drawImage(logo, MARGIN, 48, 64, 64);
    } catch (error) {
    }
  }
  return ctx.getPixelMap(0, 0, PAGE_WIDTH, height);
}

/** Used by Node tests that only exercise layout sizing helpers. */
export function reportPageWidth(): number {
  return PAGE_WIDTH;
}
