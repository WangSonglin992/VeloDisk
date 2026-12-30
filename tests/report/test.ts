import assert from 'node:assert/strict';
import {
  ReportDocument, ReportPair, ReportSection, ReportTableRow,
  displayTimestamp, fileTimestamp, sanitizeFilePrefix
} from './ReportDocument.ts';
import { reportToText, displayWidth, padDisplay } from './ReportText.ts';
import { maskSerialHalf } from './SerialPrivacy.ts';

// Serial numbers are partially hidden by default; odd lengths hide the larger
// half so no more than half is ever exposed.
assert.equal(maskSerialHalf('S6PTNX0T91234567'), 'S6PTNX0T••••••••');
assert.equal(maskSerialHalf('12345'), '12•••');
assert.equal(maskSerialHalf('A'), '•');
assert.equal(maskSerialHalf(''), '');

// File names: illegal characters replaced, trailing dots/spaces removed,
// Windows reserved names prefixed. Dates are local-time zero-padded.
assert.equal(sanitizeFilePrefix('VeloDisk:Health 2026/01/02?'), 'VeloDisk-Health 2026-01-02-');
assert.equal(sanitizeFilePrefix('CON'), 'VeloDisk-CON');
assert.equal(sanitizeFilePrefix('report...'), 'report');
const date = new Date(2026, 11, 30, 1, 2, 3);
assert.equal(fileTimestamp(date), '20261230-010203');
assert.equal(displayTimestamp(date), '2026-12-30 01:02:03');

// Display-width padding counts CJK characters as two columns.
assert.equal(displayWidth('SMART 属性'), 5 + 1 + 4);
assert.equal(padDisplay('ab', 4), 'ab  ');

const doc = new ReportDocument();
doc.appVersion = 'VeloDisk 1.6.0';
doc.title = '健康报告';
doc.subtitle = 'WD_BLACK SN7100 1TB';
doc.meta = 'USB · 1.00 TB · 良好';
doc.generatedAt = '生成时间: 2026-12-30 01:02:03';
doc.footer = 'Generated locally by VeloDisk. No data left this device.';
doc.kpis.push(new ReportPair('健康', '良好'));
doc.kpis.push(new ReportPair('温度', '29 °C'));
const info = new ReportSection();
info.title = '设备信息';
info.pairs.push(new ReportPair('型号', 'WD_BLACK SN7100 1TB'));
info.pairs.push(new ReportPair('序列号', '••••••••'));
const smart = new ReportSection();
smart.title = 'SMART 属性';
smart.headers = ['ID', '属性', '原始值'];
smart.rows.push(new ReportTableRow(['01', 'Critical Warning', '0x00']));
smart.rows.push(new ReportTableRow(['05', 'Reallocated Sectors', '0x20'], 1));
smart.notes.push('温度使用摄氏');
doc.sections.push(info);
doc.sections.push(smart);

const text = reportToText(doc);
assert.ok(text.startsWith('\uFEFF'), 'TXT begins with BOM');
assert.ok(text.endsWith('\r\n'), 'TXT ends with CRLF');
assert.ok(!/[^\r]\n/.test(text), 'Every newline is CRLF');
assert.ok(text.includes('WD_BLACK SN7100 1TB'));
assert.ok(text.includes('序列号: ••••••••'));
assert.ok(text.includes('[SMART 属性]'));
assert.ok(text.includes('Reallocated Sectors'));
assert.ok(text.includes('温度使用摄氏'));
assert.ok(text.includes('Generated locally by VeloDisk'));
// Empty optional sections should not emit stray table headers.
const empty = new ReportDocument();
empty.title = 'Empty';
assert.ok(!reportToText(empty).includes('[]'));
console.log('Report TXT serializer tests passed');
