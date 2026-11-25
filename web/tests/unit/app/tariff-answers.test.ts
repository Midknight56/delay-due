import { afterAll, beforeAll, expect, it } from 'vitest';
import { readTariffJob } from '../../../src/ai/tariff';
import { boot, openGate, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;

beforeAll(async () => {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  await openGate(core);
});
afterAll(async () => { if (core) await stop(core); });

it('reads tariff cards from bare and fenced lists and still checks required fields', async () => {
  const quote = 'Keep the receipt.';
  const list = JSON.stringify([{ topic: 'Receipts', quote, page: null }]);
  const broken = JSON.stringify([{ topic: 'Receipts', quote }]);
  const fenced = (json: string, after = '\nDone.') => 'Here it is:\n```json\n' + json + '\n```' + after;
  const answers = [list, fenced(list), fenced(`{"cards":${list}}`, ''), fenced(broken)];
  const { app } = core;
  const workspace = app.repo.snap().workspace!.id;
  app.hybrid.queue.stop();
  app.demo!.scripts.push({ match: 'Read this tariff', steps: answers.map((text) => ({ text })) });
  for (const [index] of answers.entries()) {
    const sourceName = `terms-${index}.txt`;
    const payload = { workspace, text: quote, sourceName, paged: false };
    const job = await app.hybrid.queue.enqueue('f5_cards', 'f5_cards', payload, { bytes: 0, approved: true });
    const result = readTariffJob(job, { payload, modelIndex: job.modelIndex });
    if (index < 3) {
      await expect(result).resolves.toEqual({ kept: 1, dropped: 0 });
    } else {
      await expect(result).rejects.toMatchObject({ kind: 'bad_output' });
    }
    const cards = app.repo.snap().cards.filter((card) => card.source_name === sourceName);
    if (index < 3) expect(cards).toMatchObject([{ topic: 'Receipts', quote, page: null }]);
    else expect(cards).toEqual([]);
  }
});
