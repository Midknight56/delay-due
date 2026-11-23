import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { createSchemaGuard } from '@kit';
import { changes, keepLocal, recordChange, replay, takeCloud, writeTables } from '../../../src/data/journal';
import { createMemoryOwnerStore } from '../../../src/data/ownerStore';
import { workspacePath, type JobDoc } from '../../../src/data/repo';
import { isWorkspaceRecord, schemaGuard, schemas } from '../../../src/data/schemas';
import { createMemoryRemote } from '../../../src/data/syncRemote';
import { buildCopy, olderWorkspaces, openOlderWorkspace, restoreFromFile } from '../../../src/app/workspaces';
import { boot, openGate, stop } from './boot';

const sample = vi.hoisted(() => ({ currency: 'USD' }));
vi.mock('@shared/fixtures/workspace_fields.sample.json', () => ({ default: sample }));
vi.mock('../../../src/ai/jobs', async (original) => ({
  ...await original<typeof import('../../../src/ai/jobs')>(),
  jobHandlers: () => ({ task: async () => 'finished' }),
}));

const guard = createSchemaGuard(schemas({
  'workspace_fields.schema.json': {
    $schema: 'https://json-schema.org/draft/2020-12/schema',
    $id: 'workspace_fields.schema.json',
    type: 'object', properties: { currency: { type: 'string' } }, required: ['currency'], additionalProperties: false,
  },
}));
let core: Awaited<ReturnType<typeof boot>>;

beforeEach(() => { vi.spyOn(schemaGuard, 'check').mockImplementation(guard.check); });
afterEach(async () => {
  await stop(core);
  vi.restoreAllMocks();
});

async function start(query = '') {
  core = await boot(query);
  core.app.hybrid.queue.stop();
  await core.saveConsent({ sync_on: false });
  return core.app;
}

async function create() {
  const app = await start();
  const record = await app.repo.createWorkspace({ name: 'Local hours', ...sample });
  return { app, record, path: workspacePath(record.id) };
}

const sync = (store: ReturnType<typeof createMemoryOwnerStore>, remote: ReturnType<typeof createMemoryRemote>) =>
  replay(store, remote, { canSync: () => true });

// Copies, pulls and account choices can leave no pending edit. Send the record read from storage through
// the same payload checks in a fresh store, without changing the active owner's sync state.
async function expectStoredAndSendable(name: string, currency = sample.currency) {
  const { repo, store } = core.app;
  await repo.load();
  const record = repo.snap().workspace!;
  expect(record).toMatchObject({ name, currency });
  const path = workspacePath(record.id);
  expect(await store.get('records', path)).toEqual(record);
  const outgoing = createMemoryOwnerStore('local/send-check');
  const remote = createMemoryRemote();
  await outgoing.tx([...writeTables], (tx) => recordChange(outgoing, tx, path, record));
  expect(await sync(outgoing, remote)).toMatchObject({ sent: 1, denied: 0 });
  expect(await remote.read(path)).toEqual(record);
}

it('refuses a missing currency in both the workspace check and the sync payload', async () => {
  const { app, record, path } = await create();
  const { currency, ...missing } = record;
  expect(isWorkspaceRecord(missing)).toBe(false);
  await app.store.put('records', path, missing);
  await expect(app.repo.load()).rejects.toThrow('Saved workspace could not be read');

  const [{ key, value }] = await changes(app.store);
  await app.store.put('changes', key, { ...value, after: missing });
  const remote = createMemoryRemote();
  expect(await sync(app.store, remote)).toMatchObject({ sent: 0, denied: 1 });
  expect(await remote.read(path)).toBeNull();
});

it('keeps currency on rename and sends it in the sync push', async () => {
  const { app, path } = await create();
  await app.repo.updateWorkspace({ name: 'Renamed hours' });
  await expectStoredAndSendable('Renamed hours');
  const remote = createMemoryRemote();
  expect(await sync(app.store, remote)).toMatchObject({ sent: 2, denied: 0 });
  expect(await remote.read(path)).toMatchObject({ name: 'Renamed hours', ...sample, revision: 2 });
  await expectStoredAndSendable('Renamed hours');
});

it('keeps currency when a finished job is saved', async () => {
  const { app, path } = await create();
  await openGate(core);
  const job = await app.hybrid.queue.enqueue('task', 'task', 'work', { approved: true, bytes: 4 });
  await app.hybrid.queue.tick();
  expect(await app.hybrid.jobs.get(job.id)).toMatchObject({ status: 'done' });
  const [mirror] = (await app.store.all<JobDoc>('records')).filter(({ key }) => key.startsWith(`${path}/jobs/`));
  expect(mirror?.value).toMatchObject({ state: 'done' });
  expect(schemaGuard.check('job.schema.json', mirror!.value).ok).toBe(true);
  await expectStoredAndSendable('Local hours');
});

it('keeps the remote currency when the account workspace is pulled and applied', async () => {
  const { app, record } = await create();
  const remote = createMemoryRemote();
  remote.docs.set(workspacePath(record.id), { ...record, name: 'Remote hours', currency: 'CAD' });
  app.remote = remote;
  await core.adoptAccount('pull-test');
  await expectStoredAndSendable('Remote hours', 'CAD');
});

it('keeps currency when a saved copy is restored and opened', async () => {
  const { app } = await create();
  const copy = await buildCopy();
  await app.repo.updateWorkspace({ name: 'New hours', currency: 'CAD' });
  const restored = await restoreFromFile(new Blob([JSON.stringify(copy)]));
  expect(restored).toMatchObject({ ok: true });
  if (!restored.ok) throw new Error('Restore failed');
  expect(await openOlderWorkspace(restored.key)).toBe(true);
  await expectStoredAndSendable('Local hours');
});

it('keeps currency when an owner switch saves the older workspace and it is reopened', async () => {
  const { app } = await create();
  const owner = app.store.ownerKey;
  await core.adoptAccount('other-owner', { copyLocal: false });
  expect(app.repo.snap().workspace).toBeNull();
  expect(await olderWorkspaces()).toContainEqual(expect.objectContaining({ key: owner }));
  expect(await openOlderWorkspace(owner)).toBe(true);
  await expectStoredAndSendable('Local hours');
});

it.each(['this phone', 'the account'] as const)('keeps the chosen currency when the conflict choice is %s', async (choice) => {
  const { app, path, record } = await create();
  const remote = createMemoryRemote();
  expect(await sync(app.store, remote)).toMatchObject({ sent: 1 });
  remote.docs.set(path, { ...record, name: 'Account hours', currency: 'CAD', revision: 2 });
  await app.repo.updateWorkspace({ name: 'Phone hours' });
  expect(await sync(app.store, remote)).toMatchObject({ conflicts: 1 });
  const [{ key }] = await changes(app.store);
  if (choice === 'this phone') {
    await keepLocal(app.store, key, remote, (local, cloud) => ({ ...local, revision: Number(cloud?.revision) + 1 }));
    expect(await sync(app.store, remote)).toMatchObject({ sent: 1, denied: 0 });
    expect(await remote.read(path)).toMatchObject({ name: 'Phone hours', ...sample, revision: 3 });
    await expectStoredAndSendable('Phone hours');
  } else {
    await takeCloud(app.store, key, remote);
    expect(await changes(app.store)).toEqual([]);
    await expectStoredAndSendable('Account hours', 'CAD');
  }
});

it('seeds the test device workspace with the app sample', async () => {
  await start('&seed=workspace');
  await expectStoredAndSendable(core.app.repo.snap().workspace!.name);
});

it('seeds the test account workspace with the app sample', async () => {
  const app = await start();
  expect((await app.remote.tree('test-account'))?.workspace).toMatchObject(sample);
  await core.adoptAccount('test-account');
  await expectStoredAndSendable(app.repo.snap().workspace!.name);
});
