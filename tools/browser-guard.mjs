import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { kitGateFolder } from './find-kit.mjs';

function guard(file) {
  const root = resolve(import.meta.dirname, '..');
  return import(pathToFileURL(join(kitGateFolder(root), file)).href);
}

export default async function browserGuard() {
  const { default: setup } = await guard('playwright_guard.mjs');
  setup();
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await guard('game_guard.mjs');
}
