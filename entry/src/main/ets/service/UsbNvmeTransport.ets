import { BusinessError } from '@kit.BasicServicesKit';
import { SenseInfo, TransferResult, UsbBotSession } from './UsbAtaTransport';

// USB-to-NVMe bridge variants supported by smartmontools:
// JMicron JMS583 (sntjmicron), Realtek RTL9210 (sntrealtek),
// ASMedia ASM2362 (sntasmedia).
export enum NvmeBridge {
  Jmicron = 'jmicron',
  Realtek = 'realtek',
  Asmedia = 'asmedia'
}

const NVME_ADMIN_IDENTIFY = 0x06;
const NVME_ADMIN_GET_LOG_PAGE = 0x02;
const NVME_IDENTIFY_CONTROLLER = 0x01;
const NVME_IDENTIFY_NAMESPACE = 0x00;
const NVME_LOG_SMART = 0x02;
const NVME_NSID = 0xFFFFFFFF;
const NVME_SMART_CDW10 = (0x7F << 16) | NVME_LOG_SMART; // 512-byte SMART log

const JMICRON_SIGNATURE = 0x454D564E; // "NVME" swapped into little-endian words
const JMICRON_NVM_CMD_LEN = 512;
const JMICRON_PROTO_NVM_CMD = 0x0;
const JMICRON_PROTO_NON_DATA = 0x1;
const JMICRON_PROTO_DMA_IN = 0x2;
const JMICRON_PROTO_DMA_OUT = 0x3;
const JMICRON_PROTO_RESPONSE = 0xF;

const SCSI_STATUS_OK = 0;

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

function writeLe32(target: Uint8Array, offset: number, value: number): void {
  target[offset] = value & 0xFF;
  target[offset + 1] = (value >>> 8) & 0xFF;
  target[offset + 2] = (value >>> 16) & 0xFF;
  target[offset + 3] = (value >>> 24) & 0xFF;
}

function readLe32(source: Uint8Array, offset: number): number {
  return (source[offset] | (source[offset + 1] << 8) |
    (source[offset + 2] << 16) | (source[offset + 3] << 24)) >>> 0;
}

function writeBe24(target: number[], offset: number, value: number): void {
  target[offset] = (value >>> 16) & 0xFF;
  target[offset + 1] = (value >>> 8) & 0xFF;
  target[offset + 2] = value & 0xFF;
}

function allZero(data: Uint8Array): boolean {
  for (let i = 0; i < data.length; i++) {
    if (data[i] !== 0) {
      return false;
    }
  }
  return true;
}

function errorText(error: BusinessError): string {
  if (error.message !== undefined && error.message.length > 0) {
    return error.message;
  }
  return error.code !== undefined ? 'USB error ' + error.code.toString() : 'USB error';
}

export function nvmeBridgeLabel(bridge: NvmeBridge): string {
  if (bridge === NvmeBridge.Jmicron) {
    return 'JMicron';
  }
  if (bridge === NvmeBridge.Realtek) {
    return 'Realtek';
  }
  return 'ASMedia';
}

export function nvmeBridgeOrder(vendorId: number): NvmeBridge[] {
  const all: NvmeBridge[] = [NvmeBridge.Jmicron, NvmeBridge.Realtek, NvmeBridge.Asmedia];
  let first: NvmeBridge | null = null;
  if (vendorId === 0x152D) {
    first = NvmeBridge.Jmicron;
  } else if (vendorId === 0x0BDA) {
    first = NvmeBridge.Realtek;
  } else if (vendorId === 0x174C) {
    first = NvmeBridge.Asmedia;
  }
  if (first === null) {
    return all;
  }
  const ordered: NvmeBridge[] = [first];
  for (const bridge of all) {
    if (bridge !== first) {
      ordered.push(bridge);
    }
  }
  return ordered;
}

export function looksLikeNvme(text: string): boolean {
  const upper = text.toUpperCase();
  return upper.indexOf('NVME') >= 0 || upper.indexOf('NVM EXPRESS') >= 0;
}

class NvmeAdminCommand {
  opcode: number = 0;
  nsid: number = 0;
  cdw10: number = 0;
  cdw11: number = 0;
  cdw12: number = 0;
  cdw13: number = 0;
  cdw14: number = 0;
  cdw15: number = 0;
  dataLength: number = 0;

  constructor(opcode: number, nsid: number, cdw10: number, dataLength: number) {
    this.opcode = opcode;
    this.nsid = nsid;
    this.cdw10 = cdw10;
    this.dataLength = dataLength;
  }
}

export class NvmeResponse {
  ok: boolean = false;
  data: Uint8Array = new Uint8Array(0);
  status: number = 0;
  stage: string = '';
  nvmeStatus: number = 0;
  message: string = '';
  sense: SenseInfo = new SenseInfo();
}

class NvmeCommand {
  constructor() {
  }

  static identifyController(): NvmeAdminCommand {
    return new NvmeAdminCommand(NVME_ADMIN_IDENTIFY, 0, NVME_IDENTIFY_CONTROLLER, 4096);
  }

  /**
   * Some JMS583 firmware accepts the fixed-size Identify Controller command
   * but fails the 4 KiB data phase. The fields this app needs (serial, model,
   * firmware and total capacity) live in the first 512 bytes. A short data
   * phase is therefore a safe, read-only compatibility fallback.
   */
  static identifyControllerShort(): NvmeAdminCommand {
    return new NvmeAdminCommand(NVME_ADMIN_IDENTIFY, 0, NVME_IDENTIFY_CONTROLLER, 512);
  }

  static identifyNamespace(): NvmeAdminCommand {
    return new NvmeAdminCommand(NVME_ADMIN_IDENTIFY, 1, NVME_IDENTIFY_NAMESPACE, 4096);
  }

  static smartLog(): NvmeAdminCommand {
    return new NvmeAdminCommand(NVME_ADMIN_GET_LOG_PAGE, NVME_NSID, NVME_SMART_CDW10, 512);
  }
}

function jmicronCdb(proto: number, length: number): number[] {
  const cdb: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  cdb[0] = 0xA1;
  cdb[1] = 0x80 | proto; // admin command bit + protocol
  writeBe24(cdb, 3, length);
  return cdb;
}

function realtekCdb(opcode: number, cdw10: number, size: number,
  useCdw10Low: boolean = true): number[] {
  const cdb: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  cdb[0] = 0xE4;
  cdb[1] = size & 0xFF;
  cdb[2] = (size >>> 8) & 0xFF;
  cdb[3] = opcode;
  cdb[4] = useCdw10Low ? (cdw10 & 0xFF) : 0;
  return cdb;
}

function asmediaCdb(opcode: number, cdw10: number, cdw12: number, cdw13: number): number[] {
  const cdb: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  cdb[0] = 0xE6;
  cdb[1] = opcode;
  cdb[3] = cdw10 & 0xFF;
  cdb[6] = (cdw10 >>> 24) & 0xFF;
  cdb[7] = (cdw10 >>> 16) & 0xFF;
  cdb[8] = (cdw13 >>> 24) & 0xFF;
  cdb[9] = (cdw13 >>> 16) & 0xFF;
  cdb[10] = (cdw13 >>> 8) & 0xFF;
  cdb[11] = cdw13 & 0xFF;
  cdb[12] = (cdw12 >>> 24) & 0xFF;
  cdb[13] = (cdw12 >>> 16) & 0xFF;
  cdb[14] = (cdw12 >>> 8) & 0xFF;
  cdb[15] = cdw12 & 0xFF;
  return cdb;
}

export class UsbNvmeSession {
  private bot: UsbBotSession;
  private bridge: NvmeBridge;

  constructor(bot: UsbBotSession, bridge: NvmeBridge) {
    this.bot = bot;
    this.bridge = bridge;
  }

  async identifyController(): Promise<NvmeResponse> {
    let response = await this.admin(NvmeCommand.identifyController(), 'Identify Controller');
    // After a forced claim the JMS583 can return a transient target failure
    // on the first data phase. Retry only errors that are plausibly transient;
    // an illegal-request error means this LUN is simply not usable.
    let attempt = 1;
    while (!response.ok && attempt <= 2 && this.retryableIdentify(response)) {
      await delay(250 * attempt);
      response = await this.admin(NvmeCommand.identifyController(), 'Identify Controller');
      attempt++;
    }
    if (!response.ok && this.bridge === NvmeBridge.Jmicron &&
      response.stage === 'data' && response.sense.valid &&
      (response.sense.key === 0x04 || response.sense.asc === 0x44)) {
      // Some JMS583 firmware accepts Identify Controller but fails only the
      // 4 KiB data phase. Every field needed here is in the first 512 bytes,
      // so make one read-only short-transfer attempt before falling back to
      // the ATA path.
      const shortResponse = await this.admin(
        NvmeCommand.identifyControllerShort(), 'Identify Controller');
      if (shortResponse.ok && !allZero(shortResponse.data)) {
        const padded = new Uint8Array(4096);
        padded.set(shortResponse.data.subarray(0, JMICRON_NVM_CMD_LEN), 0);
        shortResponse.data = padded;
        response = shortResponse;
      }
    }
    if (response.ok && allZero(response.data)) {
      response.ok = false;
      response.message = this.failure('Identify Controller', '返回数据为空');
    }
    return response;
  }

  private retryableIdentify(response: NvmeResponse): boolean {
    if (response.sense.valid && response.sense.key === 0x05) {
      return false;
    }
    return true;
  }

  async identifyNamespace(): Promise<NvmeResponse> {
    return this.admin(NvmeCommand.identifyNamespace(), 'Identify Namespace');
  }

  async smartLog(): Promise<NvmeResponse> {
    const command = NvmeCommand.smartLog();
    let response: NvmeResponse;
    if (this.bridge === NvmeBridge.Realtek) {
      response = await this.realtekAdmin(command, 'SMART/Health Log', false);
      if (!response.ok || allZero(response.data)) {
        const fallback = await this.realtekAdmin(command, 'SMART/Health Log', true);
        if (fallback.ok && !allZero(fallback.data)) {
          response = fallback;
        }
      }
    } else {
      response = await this.admin(command, 'SMART/Health Log');
    }
    if (response.ok && allZero(response.data)) {
      response.ok = false;
      response.message = this.failure('SMART/Health Log', '返回数据为空');
    }
    return response;
  }

  private async admin(command: NvmeAdminCommand, label: string): Promise<NvmeResponse> {
    if (this.bridge === NvmeBridge.Jmicron) {
      return this.jmicronAdmin(command, label);
    }
    if (this.bridge === NvmeBridge.Realtek) {
      return this.realtekAdmin(command, label, true);
    }
    const cdb = asmediaCdb(command.opcode, command.cdw10, command.cdw12, command.cdw13);
    return this.runScsi(cdb, true, command.dataLength, null, label, '');
  }

  private async jmicronAdmin(command: NvmeAdminCommand, label: string): Promise<NvmeResponse> {
    const nvmCommand = new Uint8Array(JMICRON_NVM_CMD_LEN);
    writeLe32(nvmCommand, 0, JMICRON_SIGNATURE);
    writeLe32(nvmCommand, 8, command.opcode);
    writeLe32(nvmCommand, 12, command.nsid);
    writeLe32(nvmCommand, 48, command.cdw10);
    writeLe32(nvmCommand, 52, command.cdw11);
    writeLe32(nvmCommand, 56, command.cdw12);
    writeLe32(nvmCommand, 60, command.cdw13);
    writeLe32(nvmCommand, 64, command.cdw14);
    writeLe32(nvmCommand, 68, command.cdw15);

    const nvm = await this.runScsi(jmicronCdb(JMICRON_PROTO_NVM_CMD, JMICRON_NVM_CMD_LEN),
      false, JMICRON_NVM_CMD_LEN, nvmCommand, label, 'NVM command');
    if (!nvm.ok) {
      return nvm;
    }

    let data = new Uint8Array(0);
    if (command.dataLength > 0) {
      const dataStep = await this.runScsi(jmicronCdb(JMICRON_PROTO_DMA_IN, command.dataLength),
        true, command.dataLength, null, label, 'data');
      if (!dataStep.ok) {
        // JMS583 uses a separate final reply phase. Drain it even when the
        // data phase failed so a retry does not observe stale bridge state.
        await this.jmicronReply(label);
        return dataStep;
      }
      data = dataStep.data;
    } else {
      const noData = await this.runScsi(jmicronCdb(JMICRON_PROTO_NON_DATA, 0),
        false, 0, null, label, 'no data');
      if (!noData.ok) {
        await this.jmicronReply(label);
        return noData;
      }
    }

    const reply = await this.jmicronReply(label);
    if (!reply.ok) {
      return reply;
    }
    if (reply.nvmeStatus !== 0) {
      reply.ok = false;
      reply.data = new Uint8Array(0);
      reply.stage = 'response';
      reply.message = this.failure(label,
        'NVMe 状态 0x' + reply.nvmeStatus.toString(16).toUpperCase());
      return reply;
    }

    const result = new NvmeResponse();
    result.ok = true;
    result.data = data;
    result.status = 0;
    return result;
  }

  private async jmicronReply(label: string): Promise<NvmeResponse> {
    const reply = await this.runScsi(
      jmicronCdb(JMICRON_PROTO_RESPONSE, JMICRON_NVM_CMD_LEN),
      true, JMICRON_NVM_CMD_LEN, null, label, 'response');
    if (!reply.ok) {
      return reply;
    }
    if (readLe32(reply.data, 0) !== JMICRON_SIGNATURE) {
      reply.ok = false;
      reply.message = this.failure(label, 'response: 回包签名无效');
      return reply;
    }
    // In the 512-byte JMS583 reply word 5 contains the NVMe completion
    // status. Bit 17 is where the 15-bit status field begins.
    reply.nvmeStatus = readLe32(reply.data, 20) >>> 17;
    return reply;
  }

  private async realtekAdmin(command: NvmeAdminCommand, label: string,
    useCdw10Low: boolean): Promise<NvmeResponse> {
    const cdb = realtekCdb(command.opcode, command.cdw10, command.dataLength, useCdw10Low);
    return this.runScsi(cdb, true, command.dataLength, null, label, '');
  }

  private async runScsi(cdb: number[], dataIn: boolean, dataLength: number,
    dataOut: Uint8Array | null, label: string, stage: string): Promise<NvmeResponse> {
    const response = new NvmeResponse();
    response.stage = stage;
    let result: TransferResult;
    try {
      result = await this.bot.command(cdb, dataIn, dataLength, dataOut);
    } catch (error) {
      response.message = this.failure(label,
        (stage.length > 0 ? stage + ': ' : '') + errorText(error as BusinessError));
      return response;
    }
    response.status = result.status;
    if (result.status === 1) {
      try {
        response.sense = await this.bot.requestSense();
      } catch (error) {
      }
    }
    if (result.status !== SCSI_STATUS_OK) {
      let detail = 'CSW ' + result.status.toString();
      const sense = response.sense.describe();
      if (sense.length > 0) {
        detail += ', ' + sense;
      }
      response.message = this.failure(label, (stage.length > 0 ? stage + ': ' : '') + detail);
      return response;
    }
    if (dataIn && dataLength > 0 && result.data.length < dataLength) {
      response.message = this.failure(label,
        (stage.length > 0 ? stage + ': ' : '') + '返回数据不足');
      return response;
    }
    response.data = result.data;
    response.ok = true;
    return response;
  }

  private failure(label: string, detail: string): string {
    return 'NVMe ' + label + ' 失败 (' + nvmeBridgeLabel(this.bridge) +
      (detail.length > 0 ? ', ' + detail : '') + ')';
  }
}
