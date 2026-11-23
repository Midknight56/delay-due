import { afterEach, expect, it, vi } from 'vitest';
import { recordChange, replay, writeTables } from '../../src/data/journal';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { withWorkspaceFields } from '../../../shared/fixtures/workspace-fields';
import { boot, stop } from './app/boot';
import type { CloudDelete } from '../../src/app/account';

vi.mock('@shared/tables/collections.domain.json', () => ({
  default: {
    things: { schema: 'sync-thing.schema.json' },
    bills: { schema: 'sync-bill.schema.json', derived: ['split'] },
    revisions: { schema: 'sync-thing.schema.json', parent: ['things'] },
  },
}));
vi.mock('@shared/tables/device_only.json', () => ({ default: ['photo_local_id'] }));
vi.mock('../../src/data/schemas', async (load) => {
  const original = await load<typeof import('../../src/data/schemas')>();
  const { createSchemaGuard } = await import('@kit');
  const common = { id: { type: 'string' }, name: { type: 'string' } };
  const add = (properties: Record<string, object>, required: string[]) => ({
    type: 'object', additionalProperties: false, properties, required,
  });
  const guard = createSchemaGuard(original.schemas({
    'sync-thing.schema.json': add(common, ['id', 'name']),
    'sync-bill.schema.json': add({ ...common, split: { type: ['integer', 'null'] } }, ['id', 'name', 'split']),
  }));
  vi.spyOn(original.schemaGuard, 'check').mockImplementation(guard.check);
  return original;
});

const fill = vi.hoisted(() => vi.fn((path: string, value: Record<string, unknown>) =>
  path.includes('/bills/') ? { ...value, split: 9 } : value));
vi.mock('../../src/app/domain', () => ({ fillDerived: fill }));

const id = '00000000-0000-4000-8000-000000000001';
const root = `workspaces/${id}`;
const thingPath = `${root}/things/abc_123`;
const billPath = `${root}/bills/bill-1`;
const revisionPath = `${thingPath}/revisions/rev-1`;
const thing = { id: 'abc_123', name: 'Fan' };
const bill = { id: 'bill-1', name: 'May', split: 3 };
const revision = { id: 'rev-1', name: 'Before' };
const sync = { canSync: () => true };
const write = (store: ReturnType<typeof createMemoryOwnerStore>, path: string, value: Record<string, unknown>) =>
  store.tx([...writeTables], (tx) => recordChange(store, tx, path, value));

async function setup() {
  const store = createMemoryOwnerStore('local/domain');
  const repo = createRepo({ store, id: () => id });
  const workspace = await repo.createWorkspace(withWorkspaceFields({ name: 'Domain test' }));
  const remote = createMemoryRemote();
  await replay(store, remote, sync);
  return { store, repo, remote, workspace };
}

async function syncedRecords() {
  const fixture = await setup();
  const { store, remote } = fixture;
  await write(store, thingPath, thing);
  await write(store, revisionPath, revision);
  await write(store, billPath, bill);
  expect(await replay(store, remote, sync)).toMatchObject({ sent: 3 });
  expect(await store.all('changes')).toEqual([]);
  return fixture;
}

it('keeps three synced records when pulling from a fresh memory remote', async () => {
  const { store, repo } = await syncedRecords();
  const fresh = createMemoryRemote();
  expect(fresh.docs.size).toBe(0);
  await repo.pullChildren(fresh);
  expect(await store.get('records', thingPath)).toEqual(thing);
  expect(await store.get('records', revisionPath)).toEqual(revision);
  expect(await store.get('records', billPath)).toEqual(bill);
});

it('removes synced records when a populated remote reports they were deleted', async () => {
  const { store, repo, remote } = await syncedRecords();
  for (const path of [revisionPath, thingPath, billPath]) remote.docs.delete(path);
  await repo.pullChildren(remote);
  expect((await store.all('records')).map(({ key }) => key)).toEqual([root]);
});

it('keeps every record and pending change when the server read throws', async () => {
  const { store, repo, remote } = await syncedRecords();
  await write(store, billPath, { ...bill, name: 'Pending edit' });
  const records = await store.all('records');
  const changes = await store.all('changes');
  expect(changes).toHaveLength(1);
  const children = vi.fn(async () => { throw new Error('server unavailable'); });
  await expect(repo.pullChildren({ ...remote, children })).rejects.toThrow('server unavailable');
  expect(children).toHaveBeenCalledWith(id);
  expect(await store.all('records')).toEqual(records);
  expect(await store.all('changes')).toEqual(changes);
});

it('journals, pushes and reads a thing and its revision', async () => {
  const { store, remote } = await setup();
  await write(store, thingPath, thing);
  await write(store, revisionPath, revision);
  expect(await store.get('records', thingPath)).toEqual(thing);
  expect(await replay(store, remote, sync)).toMatchObject({ sent: 2 });
  expect(await remote.read(thingPath)).toEqual(thing);
  expect(await remote.tree('uid')).toMatchObject({
    children: [{ path: thingPath, value: thing }, { path: revisionPath, value: revision }],
  });
});

it.each([
  [`${revisionPath}/x/deeper`, revision],
  [`${root}/unknown/abc_123`, thing],
  [`${root}/Things/abc_123`, thing],
  [`${root}/jobs/abc_123/revisions/rev-1`, revision],
  [`${billPath}/revisions/rev-1`, revision],
  [thingPath, { ...thing, id: 'another' }],
  [thingPath, { ...thing, name: 9 }],
])('refuses invalid app data at %s', async (path, record) => {
  const store = createMemoryOwnerStore('local/domain');
  await expect(write(store, path, record)).rejects.toThrow();
  expect(await store.all('changes')).toEqual([]);
});

it('sends derived fields as null and keeps cloud hashes stable on later writes', async () => {
  const { store, remote } = await setup();
  await write(store, billPath, bill);
  expect(await replay(store, remote, sync)).toMatchObject({ sent: 1 });
  expect(remote.docs.get(billPath)).toEqual({ ...bill, split: null });
  await write(store, billPath, { ...bill, name: 'June' });
  expect(await replay(store, remote, sync)).toMatchObject({ sent: 1 });
  remote.docs.set(billPath, bill);
  await expect(remote.tree('uid')).rejects.toThrow();
});

it('keeps device-only fields local and refuses them in a cloud body', async () => {
  const { store, remote } = await setup();
  const local = { ...thing, photo_local_id: 'private' };
  await write(store, thingPath, local);
  expect(await replay(store, remote, sync)).toMatchObject({ sent: 1 });
  expect(await store.get('records', thingPath)).toEqual(local);
  expect(remote.docs.get(thingPath)).toEqual(thing);
  remote.docs.set(thingPath, { ...thing, photo_local_id: null });
  await expect(remote.read(thingPath)).rejects.toThrow();
  await expect(remote.tree('uid')).rejects.toThrow();
});

let core: Awaited<ReturnType<typeof boot>> | undefined;
afterEach(async () => { if (core) await stop(core); core = undefined; });

it('switches to the new owner’s full tree and fills derived fields after pull', async () => {
  const { remote, workspace } = await setup();
  remote.docs.set(thingPath, thing);
  remote.docs.set(billPath, { ...bill, split: null });
  remote.docs.set(revisionPath, revision);
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  const previous = core.app.store;
  await previous.put('records', `${root}/things/private`, { id: 'private', name: 'Old owner' });
  core.app.remote.tree = () => remote.tree('uid-b');
  await core.adoptAccount('uid-b', { copyLocal: false });
  expect(core.app.store.ownerKey).toBe('accounts/uid-b');
  expect(await core.app.store.get('records', root)).toEqual(workspace);
  expect(await core.app.store.get('records', thingPath)).toEqual(thing);
  expect(await core.app.store.get('records', revisionPath)).toEqual(revision);
  expect(await core.app.store.get('records', billPath)).toEqual({ ...bill, split: 9 });
  expect(fill).toHaveBeenCalledWith(billPath, { ...bill, split: null }, expect.anything());
  expect(await core.app.store.get('records', `${root}/things/private`)).toBeUndefined();
  expect(await previous.get('records', `${root}/things/private`)).toBeTruthy();
});

it('deletes every app collection before its parent and clears the local rows', async () => {
  core = await boot('', { seedWorkspace: true });
  Object.assign(location, { reload: () => {} });
  await core.signIn();
  const local = core.app.store;
  await local.put('records', thingPath, thing);
  const docs = new Map([['things', [thingPath]], ['bills', [billPath]], ['revisions', [revisionPath]]]);
  const deleted: string[] = [];
  let workspace = true;
  const cloud: CloudDelete = {
    async markDeletion() {},
    async workspaceLeft() { return workspace; },
    async serverIds(kind) { return docs.get(kind) ?? []; },
    async deleteChildren(kind, paths) { deleted.push(...paths); docs.delete(kind); },
    async deleteWorkspace() { expect(docs.size).toBe(0); workspace = false; },
    async deleteUser() {},
    async clearCache() {},
  };
  const { deleteData } = await import('../../src/app/account');
  await deleteData('local_and_cloud', () => {}, { cloud });
  expect(deleted).toHaveLength(3);
  expect(deleted.indexOf(revisionPath)).toBeLessThan(deleted.indexOf(thingPath));
  expect(await local.all('records')).toEqual([]);
});
