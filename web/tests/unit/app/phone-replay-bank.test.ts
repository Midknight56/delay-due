import { afterEach, expect, it } from 'vitest';
import bank from '../../../../shared/fixtures/phone-replay-bank.json';
import { confirmNotice, readBookingHere, readPhoto } from '../../../src/ai/caseReads';
import { boot, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it.each(bank)('$id', async (row) => {
  core = await boot('&device=available&offline=1', { seedWorkspace: true });
  const { app } = core;
  const model = app.demo!;
  const firstCall = model.calls.length;
  const replies = row.raw === null ? [] : Array.isArray(row.raw) ? row.raw : [row.raw];
  const steps = replies.map(text => ({ text, source: 'device' as const }));
  // The app may retry. When the receipt ends, repeat its last recorded answer.
  if (steps.length) steps.push(steps[steps.length - 1]!);
  model.scripts.unshift({ match: '', steps });

  let shown: unknown;
  switch (row.read) {
    case 'booking_paste': {
      let omitted: string[] = [];
      const fields = await readBookingHere(row.input, keys => { omitted = keys; });
      shown = { fields, omitted };
      break;
    }
    case 'notice_reason': {
      const record = await app.repo.createCase(app.repo.snap().workspace!.id);
      await app.repo.updateCase(record.id, current => ({
        ...current, ...row.caseContext,
      }));
      expect(await confirmNotice(record.id, row.input)).toBe(true);
      const saved = app.repo.snap().cases.find(item => item.id === record.id)!;
      const read = saved.device_read;
      shown = { notice: saved.notice_text, reason: read ? { class: read.class, quote: read.quote } : null };
      break;
    }
    case 'notice_photo':
      // The answer is scripted, so only the attachment type is needed here.
      shown = await readPhoto({ mimeType: 'image/png', base64: 'AA==', bytes: 1 });
      break;
    default:
      throw new Error('Unknown read: ' + row.read);
  }

  const calls = model.calls.slice(firstCall);
  expect(calls.length).toBeGreaterThanOrEqual(replies.length);
  if (!replies.length) expect(calls).toHaveLength(0);
  expect(calls.every(call => call.source === 'device')).toBe(true);
  expect(shown).toStrictEqual(row.shown.web);
});
