// T15 offline first run (and R27 conflicts): the journal makes exactly one cloud copy, even after a kill.
import { describe, it, expect } from 'vitest';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { replay, waitingCount, takeCloud, changes } from '../../src/data/journal';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { withWorkspaceFields } from '../../../shared/fixtures/workspace-fields';

const fields = withWorkspaceFields({ name: 'Example workspace' });

describe('T15 offline first run', () => {
  it('one workspace reaches the cloud once; a kill after commit doubles nothing', async () => {
    const store = createMemoryOwnerStore('local/x');
    const repo = createRepo({ store });
    const remote = createMemoryRemote();
    remote.setOnline(false);
    await repo.createWorkspace(fields);
    const off = await replay(store, remote, { canSync: () => true });
    expect(off.offline).toBe(true);
    expect(await waitingCount(store)).toBe(1);

    remote.setOnline(true);
    remote.crashAfterCommit(); // the first write commits, then the app dies before the journal row is cleared
    await expect(replay(store, remote, { canSync: () => true })).resolves.toMatchObject({ offline: true });
    const again = await replay(store, remote, { canSync: () => true });
    expect(again).toMatchObject({ conflicts: 0, denied: 0, offline: false });
    expect(again.same).toBe(1);

    expect(remote.docs.size).toBe(1);
    expect(await waitingCount(store)).toBe(0);
  });

  it('sync off sends nothing (R06)', async () => {
    const store = createMemoryOwnerStore('local/y');
    const repo = createRepo({ store });
    const remote = createMemoryRemote();
    await repo.createWorkspace(fields);
    const r = await replay(store, remote, { canSync: () => false });
    expect(r.sent).toBe(0);
    expect(remote.docs.size).toBe(0);
  });

  it('R27: a workspace changed on two devices keeps both; nothing is overwritten silently', async () => {
    const store = createMemoryOwnerStore('local/z');
    const repo = createRepo({ store });
    const remote = createMemoryRemote();
    const ws = await repo.createWorkspace(fields);
    await replay(store, remote, { canSync: () => true });
    const p = 'workspaces/' + ws.id;
    remote.docs.set(p, { ...remote.docs.get(p)!, name: 'Other phone', revision: 2 });
    await repo.updateWorkspace({ name: 'This phone' });
    const r = await replay(store, remote, { canSync: () => true });
    expect(r.conflicts).toBe(1);
    expect(remote.docs.get(p)!.name).toBe('Other phone');
    expect(repo.snap().workspace?.name).toBe('This phone');
    const [c] = await changes(store);
    await takeCloud(store, c.key, remote);
    await repo.load();
    expect(repo.snap().workspace?.name).toBe('Other phone');
    expect(await waitingCount(store)).toBe(0);
  });

  it('a failed disk write is not saved (R30)', async () => {
    let full = false;
    const store = createMemoryOwnerStore('local/w', { failWrites: () => full });
    const repo = createRepo({ store });
    await repo.createWorkspace(fields);
    full = true;
    await expect(repo.updateWorkspace({ name: 'Unsaved' })).rejects.toThrow();
    expect(repo.snap().workspace?.name).toBe(fields.name);
    expect(await waitingCount(store)).toBe(1);
  });
});
