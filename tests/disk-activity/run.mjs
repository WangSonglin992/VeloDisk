import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const source = path.join(root, 'entry/src/main/ets/service/DiskActivityGuard.ets');
const target = path.join(here, 'DiskActivityGuard.ts');
let code = fs.readFileSync(source, 'utf8');
code = code.replace("import volumeManager from '@ohos.file.volumeManager';\n", '');
code = code.replace(/volumeManager\.ExternalVolumeInfo/g, 'ExternalVolumeInfo');
const shim = [
  'interface ExternalVolumeInfo {',
  '  volumeId: string; uuid: string; path: string; state: number;',
  '  freeSize: number; description: string; totalSize: number;',
  '  fsType: string; diskId: string;',
  '}',
  'type VolumeManager = { getExternalVolumeInfos: () => Promise<ExternalVolumeInfo[]> };',
  'const volumeManager: VolumeManager = {',
  '  getExternalVolumeInfos: () => Promise.resolve((globalThis as any).__volumeResponse())',
  '};',
  ''
].join('\n');
fs.writeFileSync(target, shim + code);

const result = spawnSync(process.execPath, [
  '--experimental-transform-types', path.join(here, 'test.ts')
], { stdio: 'inherit', cwd: here });
process.exit(typeof result.status === 'number' ? result.status : 1);
