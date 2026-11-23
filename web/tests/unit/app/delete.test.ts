import { describe, it, expect, afterEach } from 'vitest';
import { boot, stop, openGate } from './boot';
import { TABLES } from '../../../src/data/ownerStore';
import type { CloudDelete, DeleteProgress } from '../../../src/app/account';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

function fakeCloud(o: { killAt?: string; workspaceLingers?: boolean } = {}) {
  const docs: Record<string, string[]> = { jobs: Array.from({ length: 24 }, (_, i) => 'j' + i) };
  const log: string[] = [];
  let workspace = true;
  let user = true;
  const kill = (at: string) => { if (o.killAt === at) { o.killAt = undefined; throw new Error('killed'); } };
  let marker = false;
  let workspaceLingers = o.workspaceLingers ?? false;
  const cloud: CloudDelete = {
    async markDeletion() { kill('marker'); if (!marker) log.push('set marker'); marker = true; },
    async workspaceLeft() { log.push('read workspace'); const l = workspace || workspaceLingers; workspaceLingers = false; return l; },
    async serverIds(k) { log.push(`read ${k}`); return [...(docs[k] ?? [])]; },
    async deleteChildren(k, ids) { kill(`children ${k}`); log.push(`delete ${k} ${ids.length}`); docs[k] = docs[k]!.filter((x) => !ids.includes(x)); },
    async deleteWorkspace() { if (Object.values(docs).some((d) => d.length)) throw new Error('workspace before children'); kill('workspace'); log.push('delete workspace'); workspace = false; },
    async deleteUser() { if (workspace) throw new Error('user before data'); kill('user'); log.push('delete user'); user = false; },
    async clearCache() { log.push('clear cache'); },
  };
  return { cloud, log, docs, state: () => ({ workspace, user, marker }) };
}

async function fill() {
  core = await boot('', { seedWorkspace: true });
  await core.signIn();
  await core.saveConsent({ sync_on: false });
  await openGate(core);
  await core.app.store.put('private', 'local-note', { value: 'private' });
  core.app.hybrid.queue.stop();
  await core.app.hybrid.queue.enqueue('task', 'task', { prompt: 'Example' }, { private: true, bytes: 7, approved: true });
  (globalThis as unknown as { location: URL & { reload: () => void } }).location.reload = () => {};
}

async function storeRows(store: { all: (t: never) => Promise<unknown[]> }) {
  let n = 0;
  for (const t of TABLES) n += (await store.all(t as never)).length;
  return n;
}

describe('T34 delete my data', () => {
  it('the first step names the older workspaces it removes, only when there are some', async () => {
    await fill();
    const { archiveCount } = await import('../../../src/app/account');
    await core.app.boot.delete('archives');
    expect(await archiveCount()).toBe(0);
    await core.app.boot.set('archives', ['local/old-install-1', 'local/old-install-2']);
    expect(await archiveCount()).toBe(2);
    const { readFileSync } = await import('node:fs');
    const src = readFileSync(new URL('../../../src/screens/S19More.tsx', import.meta.url), 'utf8');
    expect(src).toContain("archives > 0 && <p>{t('delete.scope_archives', { n: archives })}</p>");
  });
  it('drops the own workspaces of this device too: the active owner DB and every archived workspace (16.A4), and forgets the archives', async () => {
    await fill();
    const active = core.app.store.ownerKey;
    await core.app.boot.set('archives', ['local/old-install-1', 'local/old-install-2']);
    const dropped: string[] = [];
    const { deleteData } = await import('../../../src/app/account');
    await deleteData('local_and_cloud', () => {}, { cloud: null, dropDb: async (k) => { dropped.push(k); } });
    expect(dropped.sort()).toEqual([active, 'local/old-install-1', 'local/old-install-2'].sort());
    expect(await core.app.boot.get('archives')).toBeUndefined();
  });

  it('children in batches checked empty on the server, then the workspace, then the user, then the cache; owner store empty; back at S1', async () => {
    await fill();
    const store = core.app.store;
    expect(await storeRows(store)).toBeGreaterThan(3);
    const oldOwner = await core.app.boot.get<string>('owner') ?? store.ownerKey;
    const f = fakeCloud();
    const phases: string[] = [];
    const { deleteData } = await import('../../../src/app/account');
    await deleteData('local_and_cloud', (p) => phases.push(p), { cloud: f.cloud });
    expect(phases).toEqual(['requested', 'children', 'workspace', 'auth', 'local', 'done']);
    expect(f.log.indexOf('delete workspace')).toBeGreaterThan(f.log.lastIndexOf('read jobs'));
    expect(f.log.slice(-4)).toEqual(['delete workspace', 'read workspace', 'delete user', 'clear cache']);
    for (const k of ['jobs']) expect(f.log.filter((l) => l === `read ${k}`).length).toBeGreaterThanOrEqual(2);
    expect(f.state()).toEqual({ workspace: false, user: false, marker: true });
    expect(await storeRows(store)).toBe(0);
    expect(await core.app.boot.get('deletion')).toBeUndefined();
    expect(await core.app.boot.get('owner')).not.toBe(oldOwner);
    expect(location.hash).toBe('#/tour');
  });

  it('killed half way (after the workspace, before the user): the record stays; a restart resumes at "auth" and rechecks', async () => {
    await fill();
    const f = fakeCloud({ killAt: 'user' });
    const { deleteData, resumeDeletion } = await import('../../../src/app/account');
    await expect(deleteData('local_and_cloud', () => {}, { cloud: f.cloud })).rejects.toThrow('killed');
    const rec = await core.app.boot.get<DeleteProgress>('deletion');
    expect(rec).toMatchObject({ scope: 'local_and_cloud', phase: 'auth', owner_key: core.app.store.ownerKey });
    expect(f.state()).toEqual({ workspace: false, user: true, marker: true });
    expect(await storeRows(core.app.store)).toBeGreaterThan(0);
    expect(await resumeDeletion({ cloud: f.cloud })).toBe(true);
    expect(f.state().user).toBe(false);
    expect(f.log.filter((l) => l === 'delete workspace')).toHaveLength(1);
    expect(await storeRows(core.app.store)).toBe(0);
    expect(await core.app.boot.get('deletion')).toBeUndefined();
  });

  it('killed in the children: the restart reads the server again and deletes what is left', async () => {
    await fill();
    const f = fakeCloud({ killAt: 'children jobs' });
    const { deleteData, resumeDeletion } = await import('../../../src/app/account');
    await expect(deleteData('local_and_cloud', () => {}, { cloud: f.cloud })).rejects.toThrow('killed');
    expect(await core.app.boot.get<DeleteProgress>('deletion')).toMatchObject({ phase: 'children' });
    expect(f.docs.jobs).toHaveLength(24);
    await resumeDeletion({ cloud: f.cloud });
    expect(Object.values(f.docs).every((d) => d.length === 0)).toBe(true);
    expect(f.state()).toEqual({ workspace: false, user: false, marker: true });
  });

  it('the marker is the first cloud write, once, before any delete; a resumed delete does not write it again', async () => {
    await fill();
    const f = fakeCloud({ killAt: 'children jobs' });
    const { deleteData, resumeDeletion } = await import('../../../src/app/account');
    await expect(deleteData('local_and_cloud', () => {}, { cloud: f.cloud })).rejects.toThrow('killed');
    expect(f.log.find((l) => l.startsWith('set') || l.startsWith('delete'))).toBe('set marker');
    await resumeDeletion({ cloud: f.cloud });
    expect(f.log.filter((l) => l === 'set marker')).toHaveLength(1);
    expect(f.state()).toEqual({ workspace: false, user: false, marker: true });
  });

  it('a refused marker stops it: nothing is deleted and the record says where to go on', async () => {
    await fill();
    const f = fakeCloud({ killAt: 'marker' });
    const { deleteData } = await import('../../../src/app/account');
    await expect(deleteData('local_and_cloud', () => {}, { cloud: f.cloud })).rejects.toThrow('killed');
    expect(f.log.filter((l) => l.startsWith('delete'))).toEqual([]);
    expect(await core.app.boot.get<DeleteProgress>('deletion')).toMatchObject({ phase: 'children' });
    expect(await storeRows(core.app.store)).toBeGreaterThan(0);
  });

  it('a workspace the server still holds after its delete stops it before the user goes', async () => {
    await fill();
    const f = fakeCloud({ workspaceLingers: true });
    const { deleteData } = await import('../../../src/app/account');
    await expect(deleteData('local_and_cloud', () => {}, { cloud: f.cloud })).rejects.toThrow();
    expect(f.state().user).toBe(true);
    expect(await storeRows(core.app.store)).toBeGreaterThan(0);
  });

  it('the cloud delete with no Firebase user stops instead of clearing only this device', async () => {
    await fill();
    const { deleteData } = await import('../../../src/app/account');
    core.app.state.fake = false;
    await expect(deleteData('local_and_cloud', () => {}, { cloud: null })).rejects.toThrow();
    expect(await storeRows(core.app.store)).toBeGreaterThan(0);
    expect(await core.app.boot.get<DeleteProgress>('deletion')).toBeDefined();
  });

  it('the kit clears its stores on this device: the queue jobs, the key value store and the Firestore cache', async () => {
    await fill();
    const { app } = core;
    let cleared = 0;
    let jobsCleared = 0;
    const realClear = app.hybrid.jobs.clearLocal!.bind(app.hybrid.jobs);
    app.hybrid.jobs.clearLocal = async () => { jobsCleared++; await realClear(); };
    (app as unknown as { fb: unknown }).fb = { kit: { clearLocalCache: async () => { cleared++; } } };
    expect((await app.hybrid.jobs.list()).length).toBeGreaterThan(0);
    const { deleteData } = await import('../../../src/app/account');
    await deleteData('local', () => {}, { dropDb: async () => {} });
    expect(jobsCleared).toBe(1);
    expect(cleared).toBe(1);
    (app as unknown as { fb: unknown }).fb = null;
  });

  it('fake mode (dev builds) has no cloud: the delete clears this device', async () => {
    await fill();
    expect(core.app.state.fake).toBe(true);
    const { deleteData } = await import('../../../src/app/account');
    await deleteData('local_and_cloud', () => {}, { cloud: null });
    expect(await storeRows(core.app.store)).toBe(0);
  });
});
