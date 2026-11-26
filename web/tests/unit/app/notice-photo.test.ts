import { afterEach, expect, it } from 'vitest';
import { readPhoto } from '../../../src/ai/caseReads';
import { boot, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>> | undefined;
afterEach(async () => { if (core) await stop(core); });

it('asks for exact notice characters and preserves them in the returned text', async () => {
  core = await boot('&device=available&offline=1', { seedWorkspace: true });
  const text = 'FLlGHT ZX2O4\nArrive 2O:15';
  core.app.demo!.scripts.unshift({ match: '', steps: [{ text: JSON.stringify({ text }), source: 'device' }] });

  const photo = { mimeType: 'image/png', base64: 'AA==', bytes: 1 };
  expect(await readPhoto(photo)).toBe(text);
  expect(core.app.demo!.calls[0]?.prompt).toContain('keep O and 0 distinct');
});
