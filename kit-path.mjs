import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';

const here = fileURLToPath(new URL('.', import.meta.url));
const vendored = resolve(here, 'web/kit/index.ts');
const local = resolve(here, '../web/src/index.ts');
const sibling = resolve(here, '../hybrid-kit/web/src/index.ts');
const configured = process.env.HYBRID_KIT_WEB;

export const kitEntry = existsSync(vendored) ? vendored
  : configured ? resolve(here, configured)
  : existsSync(local) ? local
  : sibling;
