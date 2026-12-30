import assert from 'node:assert/strict';
import {
  looksLikeNvme,
  NvmeBridge,
  nvmeBridgeOrder,
  UsbNvmeSession
} from './UsbNvmeTransport.ts';
import { SenseInfo, TransferResult } from './UsbAtaTransport.ts';

const IDENTIFY = new Uint8Array(4096);
IDENTIFY.set([0x54, 0x45, 0x53, 0x54], 24);
const NAMESPACE = new Uint8Array(4096);
NAMESPACE.set([0x01, 0x02, 0x03, 0x04], 0);
const SMART = new Uint8Array(512);
SMART[5] = 3;
SMART[1] = 35;
SMART[2] = 1;

function le32(data: Uint8Array, offset: number): number {
  return (data[offset] | (data[offset + 1] << 8) |
    (data[offset + 2] << 16) | (data[offset + 3] << 24)) >>> 0;
}

function putLe32(data: Uint8Array, offset: number, value: number): void {
  data[offset] = value & 0xFF;
  data[offset + 1] = (value >>> 8) & 0xFF;
  data[offset + 2] = (value >>> 16) & 0xFF;
  data[offset + 3] = (value >>> 24) & 0xFF;
}

class FakeBot {
  kind: string;
  lastNvmeOpcode: number = -1;
  lastNvmeNsid: number = -1;
  lastNvmeCdw10: number = -1;
  jmicronCommands: string[] = [];
  realtekPrimaryWorks: boolean = true;
  realtekFallbackUsed: boolean = false;
  failFirstIdentifyData: boolean = false;
  failIdentify4096: boolean = false;
  identifyShortUsed: boolean = false;
  private failedIdentifyData: boolean = false;

  constructor(kind: string) {
    this.kind = kind;
  }

  async requestSense(): Promise<SenseInfo> {
    const sense = new SenseInfo();
    sense.valid = true;
    sense.key = 0x04;
    sense.asc = 0x44;
    sense.ascq = 0x83;
    return sense;
  }

  async command(cdb: number[], dataIn: boolean, dataLength: number,
    dataOut: Uint8Array | null): Promise<TransferResult> {
    if (this.kind === 'jmicron') {
      return this.jmicron(cdb, dataIn, dataLength, dataOut);
    }
    if (this.kind === 'realtek') {
      return this.realtek(cdb, dataIn, dataLength);
    }
    return this.asmedia(cdb, dataIn, dataLength);
  }

  private jmicron(cdb: number[], dataIn: boolean, dataLength: number,
    dataOut: Uint8Array | null): TransferResult {
    assert.equal(cdb.length, 12);
    assert.equal(cdb[0], 0xa1);
    assert.equal(cdb[2], 0);
    const proto = cdb[1] & 0x0f;
    assert.equal(cdb[1] & 0x80, 0x80);
    if (proto === 0x0) {
      assert.equal(dataIn, false);
      assert.equal(dataLength, 512);
      assert.ok(dataOut !== null);
      const payload = dataOut as Uint8Array;
      assert.equal(payload.length, 512);
      assert.equal(le32(payload, 0), 0x454d564e);
      this.lastNvmeOpcode = le32(payload, 8);
      this.lastNvmeNsid = le32(payload, 12);
      this.lastNvmeCdw10 = le32(payload, 48);
      assert.equal(le32(payload, 52), 0);
      assert.equal(le32(payload, 56), 0);
      assert.equal(le32(payload, 60), 0);
      assert.equal(le32(payload, 64), 0);
      assert.equal(le32(payload, 68), 0);
      assert.equal((cdb[3] << 16) | (cdb[4] << 8) | cdb[5], 512);
      this.jmicronCommands.push('nvm');
      return new TransferResult(0, new Uint8Array(0));
    }
    if (proto === 0x2) {
      assert.equal(dataIn, true);
      const length = (cdb[3] << 16) | (cdb[4] << 8) | cdb[5];
      assert.equal(length, dataLength);
      this.jmicronCommands.push('data');
      if (this.lastNvmeOpcode === 0x06 && this.lastNvmeCdw10 === 1) {
        if (length === 512) {
          this.identifyShortUsed = true;
        }
        if (this.failFirstIdentifyData && !this.failedIdentifyData) {
          this.failedIdentifyData = true;
          return new TransferResult(1, new Uint8Array(0));
        }
        if (this.failIdentify4096 && length === 4096) {
          return new TransferResult(1, new Uint8Array(0));
        }
        return new TransferResult(0, IDENTIFY.slice(0, length));
      }
      if (this.lastNvmeOpcode === 0x06 && this.lastNvmeCdw10 === 0) {
        return new TransferResult(0, NAMESPACE.slice(0, length));
      }
      assert.equal(this.lastNvmeOpcode, 0x02);
      assert.equal(this.lastNvmeCdw10, 0x007f0002);
      assert.equal(this.lastNvmeNsid, 0xffffffff);
      return new TransferResult(0, SMART.slice(0, length));
    }
    if (proto === 0xF) {
      assert.equal(dataIn, true);
      assert.equal(dataLength, 512);
      assert.equal((cdb[3] << 16) | (cdb[4] << 8) | cdb[5], 512);
      this.jmicronCommands.push('response');
      const reply = new Uint8Array(512);
      putLe32(reply, 0, 0x454d564e);
      putLe32(reply, 20, 0);
      return new TransferResult(0, reply);
    }
    return new TransferResult(1, new Uint8Array(0));
  }

  private realtek(cdb: number[], dataIn: boolean, dataLength: number): TransferResult {
    assert.equal(cdb.length, 16);
    assert.equal(cdb[0], 0xe4);
    assert.equal(dataIn, true);
    assert.equal((cdb[1] | (cdb[2] << 8)), dataLength);
    const opcode = cdb[3];
    const low = cdb[4];
    if (opcode === 0x06 && low === 1) {
      return new TransferResult(0, IDENTIFY.slice(0, dataLength));
    }
    if (opcode === 0x06 && low === 0) {
      return new TransferResult(0, NAMESPACE.slice(0, dataLength));
    }
    if (opcode === 0x02) {
      if (low === 0) {
        if (this.realtekPrimaryWorks) {
          return new TransferResult(0, SMART.slice(0, dataLength));
        }
        return new TransferResult(0, new Uint8Array(dataLength));
      }
      if (low !== 0) {
        this.realtekFallbackUsed = true;
        return new TransferResult(0, SMART.slice(0, dataLength));
      }
    }
    return new TransferResult(1, new Uint8Array(0));
  }

  private asmedia(cdb: number[], dataIn: boolean, dataLength: number): TransferResult {
    assert.equal(cdb.length, 16);
    assert.equal(cdb[0], 0xe6);
    assert.equal(dataIn, true);
    assert.equal(cdb[6], 0);
    for (let i = 8; i < 16; i++) {
      assert.equal(cdb[i], 0);
    }
    const opcode = cdb[1];
    if (opcode === 0x06 && cdb[3] === 1) {
      assert.equal(cdb[7], 0);
      return new TransferResult(0, IDENTIFY.slice(0, dataLength));
    }
    if (opcode === 0x06 && cdb[3] === 0) {
      assert.equal(cdb[7], 0);
      return new TransferResult(0, NAMESPACE.slice(0, dataLength));
    }
    assert.equal(opcode, 0x02);
    assert.equal(cdb[3], 0x02);
    assert.equal(cdb[7], 0x7f);
    return new TransferResult(0, SMART.slice(0, dataLength));
  }
}

async function testJmicron(): Promise<void> {
  const bot = new FakeBot('jmicron');
  const session = new UsbNvmeSession(bot as never, NvmeBridge.Jmicron);
  const identify = await session.identifyController();
  assert.equal(identify.ok, true);
  assert.equal(identify.data.length, 4096);
  const namespace = await session.identifyNamespace();
  assert.equal(namespace.ok, true);
  const smart = await session.smartLog();
  assert.equal(smart.ok, true);
  assert.equal(smart.data.length, 512);
  assert.deepEqual(bot.jmicronCommands, [
    'nvm', 'data', 'response',
    'nvm', 'data', 'response',
    'nvm', 'data', 'response'
  ]);
}

async function testJmicronIdentifyRetry(): Promise<void> {
  const bot = new FakeBot('jmicron');
  bot.failFirstIdentifyData = true;
  const session = new UsbNvmeSession(bot as never, NvmeBridge.Jmicron);
  const identify = await session.identifyController();
  assert.equal(identify.ok, true);
  assert.equal(identify.data.length, 4096);
  assert.deepEqual(bot.jmicronCommands, [
    'nvm', 'data', 'response',
    'nvm', 'data', 'response'
  ]);
}

async function testJmicronIdentifyShortFallback(): Promise<void> {
  const bot = new FakeBot('jmicron');
  bot.failIdentify4096 = true;
  const session = new UsbNvmeSession(bot as never, NvmeBridge.Jmicron);
  const identify = await session.identifyController();
  assert.equal(identify.ok, true);
  assert.equal(identify.data.length, 4096);
  assert.equal(identify.data[24], 0x54);
  assert.equal(bot.identifyShortUsed, true);
}

async function testRealtek(): Promise<void> {
  const bot = new FakeBot('realtek');
  const session = new UsbNvmeSession(bot as never, NvmeBridge.Realtek);
    const identify = await session.identifyController();
    assert.equal(identify.ok, true);
    const smart = await session.smartLog();
    assert.equal(smart.ok, true);
    assert.equal(bot.realtekFallbackUsed, false);
    assert.equal(smart.data[5], 3);

    const fallbackBot = new FakeBot('realtek');
    fallbackBot.realtekPrimaryWorks = false;
    const fallbackSession = new UsbNvmeSession(fallbackBot as never, NvmeBridge.Realtek);
    const fallbackIdentify = await fallbackSession.identifyController();
    assert.equal(fallbackIdentify.ok, true);
    const fallbackSmart = await fallbackSession.smartLog();
    assert.equal(fallbackSmart.ok, true);
    assert.equal(fallbackBot.realtekFallbackUsed, true);
    assert.equal(fallbackSmart.data[5], 3);
}

async function testAsmedia(): Promise<void> {
  const bot = new FakeBot('asmedia');
  const session = new UsbNvmeSession(bot as never, NvmeBridge.Asmedia);
  const identify = await session.identifyController();
  assert.equal(identify.ok, true);
  const namespace = await session.identifyNamespace();
  assert.equal(namespace.ok, true);
  const smart = await session.smartLog();
  assert.equal(smart.ok, true);
  assert.equal(smart.data[5], 3);
}

async function testDetection(): Promise<void> {
  assert.equal(looksLikeNvme('NVME USB 3.2'), true);
  assert.equal(looksLikeNvme('USB 3.2 SATA'), false);
  assert.equal(nvmeBridgeOrder(0x152d)[0], NvmeBridge.Jmicron);
  assert.equal(nvmeBridgeOrder(0x0bda)[0], NvmeBridge.Realtek);
  assert.equal(nvmeBridgeOrder(0x174c)[0], NvmeBridge.Asmedia);
  assert.equal(nvmeBridgeOrder(0x1234)[0], NvmeBridge.Jmicron);
}

await testJmicron();
await testJmicronIdentifyRetry();
await testJmicronIdentifyShortFallback();
await testRealtek();
await testAsmedia();
await testDetection();
console.log('NVMe protocol tests passed');
