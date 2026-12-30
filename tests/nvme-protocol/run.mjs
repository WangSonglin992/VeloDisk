import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const here = path.dirname(fileURLToPath(import.meta.url));
const source = path.resolve(here, '../../entry/src/main/ets/service/UsbNvmeTransport.ets');
const target = path.join(here, 'UsbNvmeTransport.ts');
let code = fs.readFileSync(source, 'utf8');
code = code.replace("import { BusinessError } from '@kit.BasicServicesKit';\n", '');
code = code.replace("from './UsbAtaTransport'", "from './UsbAtaTransport.ts'");
fs.writeFileSync(target, code);

// Generate a Node-loadable copy of the real ATA transport. The production
// file is not modified; only the HarmonyOS imports are removed and replaced
// with globals supplied by the ATA test's fake USB BOT.
const ataSource = path.resolve(here, '../../entry/src/main/ets/service/UsbAtaTransport.ets');
const ataTarget = path.join(here, 'UsbAtaTransport.underTest.ts');
let ataCode = fs.readFileSync(ataSource, 'utf8');
ataCode = ataCode.replace("import usbManager from '@ohos.usbManager';\n", '');
ataCode = ataCode.replace("import { BusinessError } from '@kit.BasicServicesKit';\n", '');
ataCode = ataCode.replace("import native from 'libdiskinfo.so';\n", '');
const shim = [
  '// Look up the fake USB manager on every call so a test can swap BOTs.',
  'const usbManager: any = new Proxy({}, {',
  '  get(_target: unknown, property: PropertyKey): unknown {',
  '    const current = (globalThis as any).__usbManager;',
  '    const value = current === undefined ? undefined : current[property];',
  '    return typeof value === "function" ? value.bind(current) : value;',
  '  }',
  '});',
  "const native: any = (globalThis as any).__native ?? {};",
  'type BusinessError = { code?: number; message?: string };',
  ''
].join('\n');
fs.writeFileSync(ataTarget, shim + ataCode);

// Generate the real probe as well so the HDD test can drive the complete
// ArkTS discovery path. Native interpretation is stubbed by the test.
const probeSource = path.resolve(here, '../../entry/src/main/ets/service/UsbDiskProbe.ets');
const probeTarget = path.join(here, 'UsbDiskProbe.underTest.ts');
let probeCode = fs.readFileSync(probeSource, 'utf8');
probeCode = probeCode.replace("import { BusinessError } from '@kit.BasicServicesKit';\n", '');
probeCode = probeCode.replace("import usbManager from '@ohos.usbManager';\n", '');
probeCode = probeCode.replace("import native from 'libdiskinfo.so';\n", '');
probeCode = probeCode.replace("import { NativeDisk } from '../model/DiskModels';\n",
  'type NativeDisk = any;\n');
probeCode = probeCode.replace("import { AppSettings } from './AppSettings';\n",
  'type AppSettings = any;\n');
probeCode = probeCode.replace("from './UsbAtaTransport'", "from './UsbAtaTransport.underTest.ts'");
probeCode = probeCode.replace("from './UsbNvmeTransport'", "from './UsbNvmeTransport.ts'");
fs.writeFileSync(probeTarget, shim + probeCode);

for (const testFile of ['test.ts', 'ata.test.ts', 'probe.test.ts', 'release.test.ts', 'scan.test.ts']) {
  const result = spawnSync(process.execPath, [
    '--experimental-transform-types',
    path.join(here, testFile)
  ], { stdio: 'inherit', cwd: here });
  if (result.status !== 0) {
    process.exit(typeof result.status === 'number' ? result.status : 1);
  }
}
process.exit(0);
