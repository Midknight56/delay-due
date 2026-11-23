import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { delimiter, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const require = createRequire(import.meta.url);
const firebase = require.resolve('firebase-tools/lib/bin/firebase.js');
const env = { ...process.env };
if (env.JAVA_HOME) env.PATH = `${join(env.JAVA_HOME, 'bin')}${delimiter}${env.PATH}`;

const test = 'node node_modules/vitest/vitest.mjs run --config tools/rules-test/vitest.config.ts';
const result = spawnSync(process.execPath, [firebase, 'emulators:exec', '--only', 'firestore', '--project', 'demo-delay-due', test], {
  cwd: root, stdio: 'inherit', env,
});
if (result.error) console.error(result.error.message);
process.exitCode = result.status ?? 1;
