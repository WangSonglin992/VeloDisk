import assert from 'node:assert/strict';
import { FakeBot, SCSI_STATUS_OK, SCSI_STATUS_CHECK_CONDITION } from './fake-bot.ts';

const ATA16_SMART_SPEC = [
  0x85, 0x08, 0x0E, 0x00, 0xD0, 0x00, 0x01,
  0x00, 0x01, 0x00, 0x4F, 0x00, 0xC2,
  0xA0, 0xB0, 0x00
];

async function run(): Promise<void> {
  const bot = new FakeBot({
    vendor: 'ASMT', product: '2115', deviceType: 0x00, rotationRate: 7200,
    requireDevice: 0xA0
  });
  (globalThis as { __usbManager?: unknown }).__usbManager = {
    bulkTransfer: (pipe: unknown, endpoint: { address: number },
      data: Uint8Array, timeout: number): Promise<number> =>
      bot.bulkTransfer(pipe, endpoint, data, timeout)
  };
  (globalThis as { __native?: unknown }).__native = {
    rebindUsbInterface: (): string => ''
  };

  const ata = await import('./UsbAtaTransport.underTest.ts');
  const session = new ata.UsbBotSession();
  (session as unknown as { pipe: unknown; epIn: unknown; epOut: unknown }).pipe = {};
  (session as unknown as { epIn: unknown }).epIn = { address: 0x81, maxPacketSize: 512 };
  (session as unknown as { epOut: unknown }).epOut = { address: 0x02, maxPacketSize: 512 };

  // 1. Standard INQUIRY and BOT command wrapper (HDD bridge identity).
  const inquiry = await session.inquiry();
  assert.equal(inquiry.ok, true);
  assert.equal(inquiry.isDisk(), true);
  assert.equal(inquiry.deviceType, 0x00);
  assert.equal(inquiry.vendor, 'ASMT');
  assert.equal(inquiry.product, '2115');
  assert.deepEqual(bot.commands[0].cdb, [0x12, 0, 0, 0, 36, 0, 0, 0, 0, 0, 0, 0]);
  assert.equal(bot.commands[0].lun, 0);
  assert.equal(bot.commands[0].flags, 0x80);
  assert.equal(bot.commands[0].length, 36);
  assert.equal(bot.commands[0].cdbLength, 12);

  // 2. bCBWLUN follows setLun (probe scans LUN 0 and 1).
  session.setLun(1);
  const lunOne = await session.inquiry();
  assert.equal(lunOne.ok, true);
  assert.equal(bot.commands[1].lun, 1);
  session.setLun(0x1F);
  await session.inquiry();
  assert.equal(bot.commands[2].lun, 0x0F);

  // 3. ATA12 IDENTIFY / SMART READ DATA / READ THRESHOLDS. Requires DEVICE
  //    0xA0, so the 0x00 variant must first fail and then fall back.
  session.setLun(0);
  session.setVariant(new ata.AtaVariant(false, 0x00));
  const wrongDevice = await session.identify();
  assert.equal(wrongDevice.ok, false);
  assert.equal(wrongDevice.sense.valid, true);
  assert.equal(wrongDevice.sense.key, 0x05);
  assert.equal(wrongDevice.sense.asc, 0x24);
  assert.ok(wrongDevice.message.indexOf('ATA 命令 0xEC') >= 0);

  session.setVariant(new ata.AtaVariant(false, 0xA0));
  const identify = await session.identify();
  assert.equal(identify.ok, true);
  assert.equal(identify.data.length, 512);
  assert.deepEqual(bot.commands.at(-1)!.cdb,
    [0xA1, 0x08, 0x0E, 0x00, 0x01, 0x00, 0x00, 0x00, 0xA0, 0xEC, 0x00, 0x00]);
  assert.equal(bot.commands.at(-1)!.length, 512);

  const smart = await session.smartReadData();
  assert.equal(smart.ok, true);
  assert.equal(smart.data.length, 512);
  assert.deepEqual(bot.commands.at(-1)!.cdb,
    [0xA1, 0x08, 0x0E, 0xD0, 0x01, 0x01, 0x4F, 0xC2, 0xA0, 0xB0, 0x00, 0x00]);

  const thresholds = await session.smartReadThresholds();
  assert.equal(thresholds.ok, true);
  assert.deepEqual(bot.commands.at(-1)!.cdb,
    [0xA1, 0x08, 0x0E, 0xD1, 0x01, 0x01, 0x4F, 0xC2, 0xA0, 0xB0, 0x00, 0x00]);

  // 4. VPD page B1 is used as the rotation-rate fallback.
  const rotation = await session.mediaRotationRate();
  assert.equal(rotation, 7200);
  const vpdCdb = bot.commands.at(-1)!.cdb;
  assert.deepEqual(vpdCdb.slice(0, 5), [0x12, 0x01, 0xB1, 0x00, 64]);

  // 5. ATA16 carry the SMART taskfile in the SAT-defined byte positions.
  //    IDENTIFY has a zero LBA, so only SMART exercises the 00:01 / 00:4F /
  //    00:C2 signature in the low bytes of each LBA field.
  session.setVariant(new ata.AtaVariant(true, 0xA0));
  const identify16 = await session.identify();
  assert.equal(identify16.ok, true);
  const smart16 = await session.smartReadData();
  assert.equal(smart16.ok, true);
  assert.equal(smart16.status, SCSI_STATUS_OK);
  // Pick the last ATA pass-through CDB rather than simply the last command
  // (REQUEST SENSE may follow a failed command).
  const productionCdb = bot.commands.filter(
    (command) => command.cdb[0] === 0x85).at(-1)!.cdb;
  assert.deepEqual(productionCdb, ATA16_SMART_SPEC);

  // 6. Standard INQUIRY rejection surfaces CHECK CONDITION + sense text.
  const rejectingBot = new FakeBot({
    rejectInquiry: true, inquirySense: { key: 0x05, asc: 0x20, ascq: 0 }
  });
  (globalThis as { __usbManager?: unknown }).__usbManager = {
    bulkTransfer: (pipe: unknown, endpoint: { address: number },
      data: Uint8Array, timeout: number): Promise<number> =>
      rejectingBot.bulkTransfer(pipe, endpoint, data, timeout)
  };
  const rejecting = new ata.UsbBotSession();
  (rejecting as unknown as { pipe: unknown; epIn: unknown; epOut: unknown }).pipe = {};
  (rejecting as unknown as { epIn: unknown }).epIn = { address: 0x81, maxPacketSize: 512 };
  (rejecting as unknown as { epOut: unknown }).epOut = { address: 0x02, maxPacketSize: 512 };
  const failedInquiry = await rejecting.inquiry();
  assert.equal(failedInquiry.ok, false);
  assert.equal(failedInquiry.cswStatus, SCSI_STATUS_CHECK_CONDITION);
  assert.equal(failedInquiry.sense.valid, true);
  assert.equal(failedInquiry.sense.key, 0x05);
  assert.equal(failedInquiry.sense.asc, 0x20);
  assert.equal(failedInquiry.sense.hint(), '设备不支持该 ATA 透传命令');

  // 7. All-zero ATA data (common when a bridge silently swallows the
  //    command) must not be treated as a valid IDENTIFY.
  const zeroBot = new FakeBot({ requireDevice: 0xA0, zeroIdentify: true });
  (globalThis as { __usbManager?: unknown }).__usbManager = {
    bulkTransfer: (pipe: unknown, endpoint: { address: number },
      data: Uint8Array, timeout: number): Promise<number> =>
      zeroBot.bulkTransfer(pipe, endpoint, data, timeout)
  };
  const zeroSession = new ata.UsbBotSession();
  (zeroSession as unknown as { pipe: unknown; epIn: unknown; epOut: unknown }).pipe = {};
  (zeroSession as unknown as { epIn: unknown }).epIn = { address: 0x81, maxPacketSize: 512 };
  (zeroSession as unknown as { epOut: unknown }).epOut = { address: 0x02, maxPacketSize: 512 };
  zeroSession.setVariant(new ata.AtaVariant(false, 0xA0));
  const zeroIdentify = await zeroSession.identify();
  assert.equal(zeroIdentify.ok, false);
  assert.ok(zeroIdentify.message.indexOf('CSW 0') >= 0);

  console.log('ATA/HDD USB-BOT protocol tests passed');
}

await run();
