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
const billPath = workspacePath + '/bills/00000000-0000-4000-8000-000000000003';
const billDetails = {
  customer_name: 'Ada Renter',
  details: [{ account_number: ' 40021187 ' }, [' Q ', 24, true, null]],
};

afterEach(async () => {
  await stop(core);
  vi.doUnmock('@shared/tables/device_only.json');
  vi.resetModules();
});

async function start(fields: string[], savedRental?: Record<string, unknown>, savedBill = false) {
  await stop(core);
  vi.resetModules();
  vi.doMock('@shared/tables/device_only.json', () => ({ default: fields }));
  const owner = await import('../../../src/data/ownerStore');
  const store = owner.createMemoryOwnerStore('local/personal-values');
  await store.put('records', workspacePath, workspace);
  if (savedRental) await store.put('records', rentalPath, savedRental);
  if (savedBill) await store.put('private', billPath, billDetails);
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

it('holds a saved private name even with an empty device only table', async () => {
  await start([], undefined, true);
  await expectHeld('Contact ada renter.', 0);
});

it('holds a nested private account number saved after startup', async () => {
  await start(['renter']);
  await core.app.store.put('private', billPath, billDetails);
  await expectHeld('Check account 40021187.', 0);
});

it('sends unrelated text including a one-character value and non-strings', async () => {
  await start([], undefined, true);
  await expect(send('Q and 24 are true examples.')).resolves.toMatchObject({ source: 'cloud' });
  expect(core.app.demo!.calls).toHaveLength(1);
});

it("sends normal words that the shell keeps in its own private rows", async () => {
  await start([], undefined, true);
  const consent = await core.app.store.get<Record<string, unknown>>('private', 'consent');
  expect(consent).toMatchObject({ owner_key: 'local/personal-values', adult: 'yes' });
  await core.app.store.put('private', 'consent', { ...consent, current_country: 'us', text_features: ['model_test'] });
  expect(await core.app.store.get('private', 'prefs')).toMatchObject({ private_device: 'unknown' });
  await expect(send('Tell us yes or no: are local personal values unknown in model_test?')).resolves.toMatchObject({ source: 'cloud' });
  await expectHeld('Contact ada renter.', 1);
});

it('sends record ids that an app keeps in its private rows', async () => {
  const uuid = '4f9c2b1e-8d3a-4c6f-9b2e-7a1d5c3e8f60';
  const kitId = '01JD3K8Q4R7T2V9W5X6Y8Z0A1B';
  await start([], undefined, true);
  await core.app.store.put('private', 'cut-status/bill-test', [uuid, kitId]);
  await expect(send(`Things ${uuid} and ${kitId} were cut.`)).resolves.toMatchObject({ source: 'cloud' });
  await expectHeld('Contact ada renter.', 1);
});

it('sends short words and schema enum words that an app keeps in its private rows', async () => {
  await start([], undefined, true);
  await core.app.store.put('private', 'card-source/test', { source: 'device', other: ['cloud', 'us', 'yes'] });
  await expect(send('Is the device or the cloud ok with us? yes.')).resolves.toMatchObject({ source: 'cloud' });
  await expectHeld('Contact ada renter.', 1);
  await expectHeld('Check account 40021187.', 1);
});
