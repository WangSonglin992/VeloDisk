import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const source = path.join(root, 'entry/src/main/ets/service/UsbReadGrouping.ets');
const target = path.join(here, 'UsbReadGrouping.ts');
fs.copyFileSync(source, target);

const result = spawnSync(process.execPath, [
  '--experimental-transform-types', path.join(here, 'test.ts')
], { stdio: 'inherit', cwd: here });
process.exit(typeof result.status === 'number' ? result.status : 1);
