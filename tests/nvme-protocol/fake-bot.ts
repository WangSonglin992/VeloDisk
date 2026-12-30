// The ATA transport is exercised through a fake USB BOT device. The test
// loads a generated copy of the production transport with its HarmonyOS
// imports removed and a fake usbManager/native injected (see run.mjs). No
// production source is changed.

const CBW_SIGNATURE = 0x43425355;
const CSW_SIGNATURE = 0x53425355;
export const SCSI_STATUS_OK = 0;
export const SCSI_STATUS_CHECK_CONDITION = 1;

function le32(data: Uint8Array, offset: number): number {
  return (data[offset] | (data[offset + 1] << 8) |
    (data[offset + 2] << 16) | (data[offset + 3] << 24)) >>> 0;
}

function writeLe32(data: Uint8Array, offset: number, value: number): void {
  data[offset] = value & 0xFF;
  data[offset + 1] = (value >>> 8) & 0xFF;
  data[offset + 2] = (value >>> 16) & 0xFF;
  data[offset + 3] = (value >>> 24) & 0xFF;
}

function writeLe16(data: Uint8Array, offset: number, value: number): void {
  data[offset] = value & 0xFF;
  data[offset + 1] = (value >>> 8) & 0xFF;
}

function ataString(text: string, length: number): Uint8Array {
  const out = new Uint8Array(length);
  for (let i = 0; i < length; i += 2) {
    const first = i < text.length ? text.charCodeAt(i) : 0x20;
    const second = i + 1 < text.length ? text.charCodeAt(i + 1) : 0x20;
    out[i] = second;
    out[i + 1] = first;
  }
  return out;
}

function makeIdentify(): Uint8Array {
  const identify = new Uint8Array(512);
  // Seagate Barracuda 2 TB mechanical drive.
  identify.set(ataString('ST2000DM008', 40), 27 * 2);
  identify.set(ataString('Z9ABCDEF', 20), 10 * 2);
  identify.set(ataString('SC60', 8), 23 * 2);
  writeLe16(identify, 76 * 2, 0x0006);   // SATA gen 1 + gen 2
  writeLe16(identify, 80 * 2, 0x0100);   // ATA-8
  writeLe16(identify, 83 * 2, 0x0400);   // LBA48
  // 3,906,250,000 sectors (2 TB at 512 bytes).
  const sectors = 3906250000;
  writeLe16(identify, 100 * 2, sectors & 0xFFFF);
  writeLe16(identify, 101 * 2, Math.floor(sectors / 0x10000) & 0xFFFF);
  writeLe16(identify, 102 * 2, Math.floor(sectors / 0x100000000) & 0xFFFF);
  writeLe16(identify, 103 * 2, Math.floor(sectors / 0x1000000000000) & 0xFFFF);
  writeLe16(identify, 106 * 2, 0x4001);  // 512-byte logical sectors
  writeLe16(identify, 168 * 2, 2);       // 3.5 inch
  writeLe16(identify, 217 * 2, 7200);    // nominal media rotation rate
  return identify;
}

function makeSmart(): Uint8Array {
  const smart = new Uint8Array(512);
  let offset = 2;
  const add = (id: number, current: number, worst: number,
    raw: number[]): void => {
    smart[offset] = id;
    smart[offset + 3] = current;
    smart[offset + 4] = worst;
    for (let i = 0; i < 6; i++) {
      smart[offset + 5 + i] = i < raw.length ? raw[i] : 0;
    }
    offset += 12;
  };
  add(0x01, 79, 64, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0x03, 98, 97, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0x04, 99, 99, [0x27, 0x10, 0x00, 0x00, 0x00, 0x00]);
  add(0x05, 100, 100, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0x07, 79, 60, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  // 0x09 = 12345 hours.
  add(0x09, 96, 96, [0x39, 0x30, 0x00, 0x00, 0x00, 0x00]);
  // 0x0C = 321 power cycles.
  add(0x0C, 99, 99, [0x41, 0x01, 0x00, 0x00, 0x00, 0x00]);
  add(0xBE, 64, 48, [0x23, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0xC2, 64, 48, [0x23, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0xC5, 100, 100, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0xC6, 100, 100, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  add(0xC7, 100, 100, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
  return smart;
}

function makeThresholds(): Uint8Array {
  const threshold = new Uint8Array(512);
  const entries: number[][] = [
    [0x01, 51], [0x03, 0], [0x04, 0], [0x05, 5], [0x07, 0],
    [0x09, 0], [0x0C, 0], [0xBE, 0], [0xC2, 0], [0xC5, 0],
    [0xC6, 0], [0xC7, 0]
  ];
  let offset = 2;
  for (const entry of entries) {
    threshold[offset] = entry[0];
    threshold[offset + 1] = entry[1];
    offset += 12;
  }
  return threshold;
}

export interface BotOptions {
  vendor?: string;
  product?: string;
  deviceType?: number;
  rotationRate?: number;
  // Bridges commonly only accept one DEVICE-register value.
  requireDevice?: number;
  // Some SATLs only implement the 16-byte ATA pass-through wrapper.
  requireAta16?: boolean;
  rejectInquiry?: boolean;
  inquirySense?: { key: number; asc: number; ascq: number };
  zeroIdentify?: boolean;
  // Simulates a mechanical drive that answers NOT READY while spinning up.
  notReadyIdentifies?: number;
}

export interface CapturedCommand {
  cdb: number[];
  flags: number;
  length: number;
  lun: number;
  cdbLength: number;
}

export class FakeBot {
  private inbox: Array<{ bytes: Uint8Array }> = [];
  private pendingSense = { key: 0, asc: 0, ascq: 0 };
  private options: BotOptions;
  readonly commands: CapturedCommand[] = [];
  readonly identify = makeIdentify();
  readonly smart = makeSmart();
  readonly thresholds = makeThresholds();

  constructor(options: BotOptions) {
    this.options = options;
  }

  async bulkTransfer(_pipe: unknown, endpoint: { address: number },
    data: Uint8Array, _timeout: number): Promise<number> {
    if ((endpoint.address & 0x80) === 0) {
      if (data.length >= 31 && le32(data, 0) === CBW_SIGNATURE) {
        this.handleCbw(data);
      }
      return data.length;
    }
    const record = this.inbox.shift();
    if (record === undefined) {
      return 0;
    }
    const count = Math.min(record.bytes.length, data.length);
    data.set(record.bytes.subarray(0, count));
    return count;
  }

  private handleCbw(cbw: Uint8Array): void {
    const tag = le32(cbw, 4);
    const length = le32(cbw, 8);
    const flags = cbw[12];
    const lun = cbw[13];
    const cdbLength = cbw[14];
    const cdb: number[] = [];
    for (let i = 0; i < cdbLength; i++) {
      cdb.push(cbw[15 + i]);
    }
    this.commands.push({ cdb, flags, length, lun, cdbLength });

    let data: Uint8Array | null = null;
    let status = SCSI_STATUS_OK;
    let sense: { key: number; asc: number; ascq: number } | null = null;

    if (cdb[0] === 0x12) {
      if (this.options.rejectInquiry === true) {
        status = SCSI_STATUS_CHECK_CONDITION;
        sense = this.options.inquirySense ?? { key: 0x05, asc: 0x20, ascq: 0 };
      } else if ((cdb[1] & 0x01) !== 0) {
        data = this.vpdPage(cdb[2]);
        if (data === null) {
          status = SCSI_STATUS_CHECK_CONDITION;
          sense = { key: 0x05, asc: 0x24, ascq: 0 };
        }
      } else {
        data = this.inquiryData();
      }
    } else if (cdb[0] === 0xA1 || cdb[0] === 0x85) {
      const result = this.ata(cdb);
      data = result.data;
      status = result.status;
      sense = result.sense;
    } else if (cdb[0] === 0x03) {
      data = this.senseData();
    } else {
      status = SCSI_STATUS_CHECK_CONDITION;
      sense = { key: 0x05, asc: 0x20, ascq: 0 };
    }

    if ((flags & 0x80) !== 0 && length > 0) {
      // A failed data-in phase is a zero-length transfer/stall. Returning an
      // empty record keeps the data and CSW phases separate in the fake.
      this.inbox.push({ bytes: data === null ? new Uint8Array(0) :
        data.subarray(0, Math.min(length, data.length)) });
    }
    if (sense !== null) {
      this.pendingSense = sense;
    }
    const csw = new Uint8Array(13);
    writeLe32(csw, 0, CSW_SIGNATURE);
    writeLe32(csw, 4, tag);
    writeLe32(csw, 8, 0);
    csw[12] = status;
    this.inbox.push({ bytes: csw });
  }

  private inquiryData(): Uint8Array {
    const data = new Uint8Array(36);
    data[0] = this.options.deviceType ?? 0x00;
    data[1] = 0x00;
    data[3] = 0x02;
    data[4] = 31;
    const vendor = this.options.vendor ?? 'ASMT';
    const product = this.options.product ?? '2115';
    for (let i = 0; i < 8; i++) {
      data[8 + i] = i < vendor.length ? vendor.charCodeAt(i) : 0x20;
    }
    for (let i = 0; i < 16; i++) {
      data[16 + i] = i < product.length ? product.charCodeAt(i) : 0x20;
    }
    return data;
  }

  private vpdPage(pageCode: number): Uint8Array | null {
    if (pageCode !== 0xB1) {
      return null;
    }
    const data = new Uint8Array(64);
    data[0] = 0x00;
    data[1] = 0xB1;
    data[3] = 0x3C;
    const rate = this.options.rotationRate ?? 0xFFFF;
    data[4] = (rate >>> 8) & 0xFF;
    data[5] = rate & 0xFF;
    return data;
  }

  private senseData(): Uint8Array {
    const data = new Uint8Array(18);
    data[0] = 0x70;
    data[2] = this.pendingSense.key;
    data[12] = this.pendingSense.asc;
    data[13] = this.pendingSense.ascq;
    return data;
  }

  private ata(cdb: number[]): {
    data: Uint8Array | null;
    status: number;
    sense: { key: number; asc: number; ascq: number } | null;
  } {
    const ata16 = cdb[0] === 0x85;
    if (this.options.requireAta16 === true && !ata16) {
      return this.ataFailure(0x05, 0x20, 0);
    }
    const protocol = (cdb[1] >> 1) & 0x0F;
    const flags = cdb[2];
    if (protocol !== 4 || (flags & 0x0E) !== 0x0E) {
      return this.ataFailure(0x05, 0x24, 0);
    }
    const features = ata16 ? ((cdb[3] << 8) | cdb[4]) : cdb[3];
    const count = ata16 ? ((cdb[5] << 8) | cdb[6]) : cdb[4];
    const lbaLow = ata16 ? ((cdb[7] << 8) | cdb[8]) : cdb[5];
    const lbaMid = ata16 ? ((cdb[9] << 8) | cdb[10]) : cdb[6];
    const lbaHigh = ata16 ? ((cdb[11] << 8) | cdb[12]) : cdb[7];
    const device = ata16 ? cdb[13] : cdb[8];
    const command = ata16 ? cdb[14] : cdb[9];

    if (this.options.requireDevice !== undefined &&
      device !== this.options.requireDevice) {
      return this.ataFailure(0x05, 0x24, 0);
    }
    if (command === 0xEC) {
      if ((this.options.notReadyIdentifies ?? 0) > 0) {
        this.options.notReadyIdentifies = (this.options.notReadyIdentifies ?? 0) - 1;
        return this.ataFailure(0x02, 0x04, 0x01);
      }
      if (this.options.zeroIdentify === true) {
        return { data: new Uint8Array(512), status: 0, sense: null };
      }
      return { data: this.identify, status: 0, sense: null };
    }
    if (command === 0xB0) {
      // SMART READ DATA / READ THRESHOLDS require LBA 01:4F:C2 and one
      // sector. This mirrors a SATL's taskfile validation.
      if (count !== 1 || lbaLow !== 0x0001 || lbaMid !== 0x004F ||
        lbaHigh !== 0x00C2) {
        return this.ataFailure(0x05, 0x24, 0);
      }
      const subcommand = features & 0xFF;
      if (subcommand === 0xD0) {
        return { data: this.smart, status: 0, sense: null };
      }
      if (subcommand === 0xD1) {
        return { data: this.thresholds, status: 0, sense: null };
      }
    }
    return this.ataFailure(0x0B, 0x00, 0);
  }

  private ataFailure(key: number, asc: number,
    ascq: number): {
    data: null;
    status: number;
    sense: { key: number; asc: number; ascq: number };
  } {
    return {
      data: null,
      status: SCSI_STATUS_CHECK_CONDITION,
      sense: { key, asc, ascq }
    };
  }
}
