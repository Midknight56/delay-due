import { afterEach, expect, it, vi } from 'vitest';
import { withWorkspaceFields } from '../../../../shared/fixtures/workspace-fields';
import { boot, openGate, stop } from './boot';

vi.mock('@shared/tables/collections.domain.json', () => ({
  default: { rentals: { schema: 'workspace.schema.json' } },
}));

const workspace = withWorkspaceFields({
  id: '00000000-0000-4000-8000-000000000001', schema_version: 1 as const, name: 'Test workspace', revision: 1,
  created_at: '2026-11-23T00:00:00.000Z', updated_at: '2026-11-23T00:00:00.000Z',
});
const workspacePath = 'workspaces/' + workspace.id;
const rental = { ...workspace, id: '00000000-0000-4000-8000-000000000002', renter: 'Sample Renter' };
const rentalPath = workspacePath + '/rentals/' + rental.id;
let core: Awaited<ReturnType<typeof boot>>;

afterEach(async () => {
  await stop(core);
  vi.doUnmock('@shared/tables/device_only.json');
  vi.resetModules();
});

async function start(fields: string[], savedRental?: Record<string, unknown>) {
  await stop(core);
  vi.resetModules();
  vi.doMock('@shared/tables/device_only.json', () => ({ default: fields }));
  const owner = await import('../../../src/data/ownerStore');
  const store = owner.createMemoryOwnerStore('local/personal-values');
  await store.put('records', workspacePath, workspace);
  if (savedRental) await store.put('records', rentalPath, savedRental);
  const createStore = vi.spyOn(owner, 'createMemoryOwnerStore').mockReturnValueOnce(store);
  try {
    core = await boot();
  } finally {
    createStore.mockRestore();
  }
  await openGate(core);
}

function send(prompt: string) {
  return core.app.hybrid.router.run('model_test', { prompt }, { mode: 'ONLY_IN_CLOUD', consentGiven: true });
}

async function expectHeld(prompt: string, sent: number) {
  await expect.soft(send(prompt)).rejects.toMatchObject({
    kind: 'forbidden_mode', message: 'a personal value would go up (1 found)',
  });
  expect(core.app.demo!.calls).toHaveLength(sent);
}

it('holds a cloud send with a renter saved before startup', async () => {
  await start(['renter'], rental);
  await expectHeld('Contact Sample Renter.', 0);
});

it('holds a cloud send with a renter saved after startup', async () => {
  await start(['renter']);
  await expect(send('Contact Sample Renter.')).resolves.toMatchObject({ source: 'cloud' });
  await core.app.repo.putDomainRecord(rentalPath, rental);
  await expectHeld('Contact Sample Renter.', 1);
});

it('sends unrelated text while holding trimmed values from device only arrays', async () => {
  await start(['renter'], { ...rental, renter: ['  Sample Renter  ', 'Sample Renter', ' R ', '', 24, null] });
  await expect(send('R and 24 are examples.')).resolves.toMatchObject({ source: 'cloud' });
  await expectHeld('Contact Sample Renter.', 1);
});

it('sends the same renter with an empty device only table', async () => {
  await start([], rental);
  await expect(send('Contact Sample Renter.')).resolves.toMatchObject({ source: 'cloud' });
  await start(['renter'], rental);
  await expectHeld('Contact Sample Renter.', 0);
});
