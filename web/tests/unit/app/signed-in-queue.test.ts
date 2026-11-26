import { afterEach, expect, it, vi } from 'vitest';
import type { Job } from '@kit';
import { boot, openGate, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(async () => {
  await stop(core);
  vi.useRealTimers();
  vi.resetModules();
});

async function startQueue(signInDelay?: number) {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  await openGate(core);
  const { app } = core;
  let signedInAt: number | undefined;
  const signIn = vi.fn(() => new Promise<string>((resolve) => {
    if (signInDelay !== undefined) setTimeout(() => {
      signedInAt = Date.now();
      resolve('signed_in');
    }, signInDelay);
  }));
  app.fb = { kit: {
    currentUser: () => signedInAt === undefined ? null : { uid: 'u1' },
    signInQuietly: signIn,
  } } as never;
  app.demo!.scripts.push({
    match: 'Read this tariff',
    steps: [{ text: '{"cards":[{"topic":"Receipts","quote":"Keep the receipt.","page":null}]}' }],
  });
  const history: Job[] = [];
  app.hybrid.jobs.subscribe((jobs) => history.push(...jobs));
  vi.useFakeTimers();
  const startedAt = Date.now();
  const job = await app.hybrid.queue.enqueue('f5_cards', 'f5_cards', {
    workspace: app.repo.snap().workspace!.id, text: 'Keep the receipt.', sourceName: 'terms.txt', paged: false,
  }, { private: true, bytes: 0, approved: true });
  return { app, history, job, startedAt, signedInAt: () => signedInAt, signIn };
}

it('answers a queued tariff within three seconds of quiet sign-in', async () => {
  const { app, history, job, startedAt, signedInAt, signIn } = await startQueue(12_000);
  await vi.advanceTimersByTimeAsync(8000);
  expect(history).toContainEqual(expect.objectContaining({
    status: 'waiting', lastError: 'offline', attempts: 0, nextTryAt: null, updatedAt: startedAt + 8000,
  }));
  expect(app.demo!.calls).toHaveLength(0);
  await vi.advanceTimersByTimeAsync(7000);
  const done = await app.hybrid.jobs.get(job.id);
  expect(done).toMatchObject({ status: 'done', attempts: 0 });
  expect(signedInAt()).toBe(startedAt + 12_000);
  expect(done!.updatedAt - signedInAt()!).toBeGreaterThanOrEqual(0);
  expect(done!.updatedAt - signedInAt()!).toBeLessThanOrEqual(3000);
  expect(signIn).toHaveBeenCalledOnce();
  expect(app.state.account).toBe('none');
});

it('returns a queued tariff to waiting without counting attempts while sign-in hangs', async () => {
  const { app, history, job, signIn } = await startQueue();
  await vi.advanceTimersByTimeAsync(8000);
  const wait = { status: 'waiting', lastError: 'offline', attempts: 0, nextTryAt: null, claimedBy: null };
  expect(await app.hybrid.jobs.get(job.id)).toMatchObject(wait);
  await vi.advanceTimersByTimeAsync(70_000);
  const offlineWaits = history.filter((row) => row.status === 'waiting' && row.lastError === 'offline');
  expect(offlineWaits.length).toBeGreaterThan(1);
  for (const row of offlineWaits) expect(row).toMatchObject(wait);
  expect(history.every((row) => ['waiting', 'running'].includes(row.status) && row.attempts === 0)).toBe(true);
  expect(app.demo!.calls).toHaveLength(0);
  expect(signIn).toHaveBeenCalledOnce();
});
