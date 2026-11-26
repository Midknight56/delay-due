// A booking paste read right after Cloud help is turned on. The anonymous sign up moves the same workspace from the
// device store to the account store while the model reads (seen on the film build, 25 Nov: the read came back right
// in 11.5 s and the screen dropped it with no word). Only a different workspace is a reason to drop the answer.
import { describe, it, expect, afterEach, vi } from 'vitest';
import { boot, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(async () => { await stop(core); vi.resetModules(); });

const answer = '{"flight_no":"ZZ123","booking_ref":"Q4H7T2"}';

async function readWhile(during: () => Promise<unknown>) {
  core = await boot('&device=available', { seedWorkspace: true });
  const { app } = core;
  app.demo!.scripts.push({ match: 'Copy only fields present', steps: [{ text: answer, source: 'device' }] });
  const router = app.hybrid.router;
  const run = router.runChecked.bind(router);
  router.runChecked = (async (...a: Parameters<typeof run>) => { await during(); return run(...a); }) as typeof run;
  const { readBookingHere } = await import('../../../src/ai/caseReads');
  return readBookingHere('Booking Q4H7T2, flight ZZ123');
}

describe('a booking paste read during a sign up', () => {
  it('keeps the answer when the sign up moves the same workspace to the account', async () => {
    const value = await readWhile(async () => {
      core.app.remote.tree = async () => null;
      const before = core.app.repo.snap().workspace?.id;
      await core.adoptAccount('anon-uid');
      expect(core.app.store.ownerKey).toBe('accounts/anon-uid');
      expect(core.app.repo.snap().workspace?.id).toBe(before);
    });
    expect(value).toMatchObject({ flight_no: 'ZZ123', booking_ref: 'Q4H7T2' });
  });

  it('drops the answer when a different workspace opened during the read', async () => {
    const value = await readWhile(async () => {
      core.app.remote.tree = async () => null;
      await core.signIn();
      await core.adoptAccount('other-uid', { copyLocal: false });
      expect(core.app.repo.snap().workspace?.id).toBeUndefined();
    });
    expect(value).toBeNull();
  });
});
