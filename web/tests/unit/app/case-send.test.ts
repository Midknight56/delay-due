import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { workspacePath } from '../../../src/data/repo';
import { boot, openGate, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;

beforeEach(async () => {
  core = await boot();
  await core.saveConsent({ sync_on: false });
  await openGate(core);
  const { repo, store } = core.app;
  const workspace = await repo.createWorkspace({ name: 'Test workspace' });
  const draft = await repo.createCase(workspace.id);
  await repo.updateCase(draft.id, (record) => ({
    ...record, booking_ref: 'QXBRTM', passenger_names: ['Ada Renter'],
  }));
  const saved = await store.get('records', workspacePath(workspace.id) + '/cases/' + draft.id);
  expect(saved).toMatchObject({ booking_ref: 'QXBRTM', passenger_names: ['Ada Renter'] });
});

afterEach(async () => {
  await stop(core);
  vi.resetModules();
});

function send(prompt: string) {
  return core.app.hybrid.router.run('model_test', { prompt }, { mode: 'ONLY_IN_CLOUD', consentGiven: true });
}

it.each(['Contact Ada Renter.', 'Check ref qxbrtm.'])('holds an approved cloud send containing %s', async (prompt) => {
  await expect.soft(send(prompt)).rejects.toMatchObject({
    kind: 'forbidden_mode', message: 'a personal value would go up (1 found)',
  });
  expect(core.app.demo!.calls).toHaveLength(0);
});

it('sends text that contains neither case value', async () => {
  await expect(send('The trip was delayed.')).resolves.toMatchObject({ source: 'cloud' });
  expect(core.app.demo!.calls).toHaveLength(1);
});
