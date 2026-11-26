import { afterEach, expect, it } from 'vitest';
import fixtures from '../../../../shared/fixtures/messy-reads.json';
import { readBookingHere, confirmNotice } from '../../../src/ai/caseReads';
import { boot, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it.each(fixtures.filter(row => row.id.startsWith('booking')))('$id', async ({ input, raw, expected, leftOut }) => {
  core = await boot('&device=available&offline=1', { seedWorkspace: true });
  core.app.demo!.scripts.unshift({ match: '', steps: [{ text: raw, source: 'device' }] });
  let omitted: string[] = [];
  const answer = await readBookingHere(input, keys => { omitted = keys; });
  expect(answer).toEqual(expected);
  expect(omitted).toEqual(leftOut ?? []);
});

it.each(fixtures.filter(row => row.id.startsWith('notice')))('$id', async ({ input, raw, expected }) => {
  core = await boot('&device=available&offline=1', { seedWorkspace: true });
  const { app } = core;
  const record = await app.repo.createCase(app.repo.snap().workspace!.id);
  await app.repo.updateCase(record.id, current => ({
    ...current, flight_no: 'ZZ123', incident_date: '2026-11-23', sched_arrival: '2026-11-23T11:00:00-05:00',
    actual_arrival: '2026-11-23T17:20:00-05:00', carrier_size: 'large', told_days_before: '14_or_less',
  }));
  app.demo!.scripts.unshift({ match: '', steps: [{ text: raw, source: 'device' }] });
  await confirmNotice(record.id, input);
  const read = app.repo.snap().cases.find(item => item.id === record.id)?.device_read;
  expect(read ? { class: read.class, quote: read.quote } : null).toEqual(expected);
});
