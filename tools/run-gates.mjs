import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const shell = fileURLToPath(new URL('../', import.meta.url));
const gates = join(shell, 'tools', 'gates');
const files = existsSync(gates) ? readdirSync(gates, { withFileTypes: true }) : [];
for (const name of files.filter((file) => file.isFile() && file.name.endsWith('_gate.mjs')).map((file) => file.name).sort()) {
  const result = spawnSync(process.execPath, [join(gates, name)], { cwd: shell, stdio: 'inherit' });
  if (result.error) console.error(result.error.message);
  if (result.status !== 0) process.exitCode = 1;
}
