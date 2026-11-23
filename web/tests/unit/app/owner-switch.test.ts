import { describe, it, expect, afterEach } from 'vitest';
import { boot, stop } from './boot';
import { waitingCount } from '../../../src/data/journal';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

describe('a different account on the same device', () => {
  for (const uid of ['uid-b', 'uid-new-anon']) {
    it('keeps private data and waiting writes with their owner when switching to ' + uid, async () => {
      core = await boot('', { seedWorkspace: true });
      await core.signIn();
      const { app } = core;
      const old = app.store;
      expect(old.ownerKey).toBe('accounts/fake-user');
      await old.put('private', 'private-note', { text: 'Private data' });
      await app.repo.updateWorkspace({ name: 'Updated on this device' });
      expect(await waitingCount(old)).toBeGreaterThan(0);
      app.remote.tree = async () => {
        expect(await app.boot.get<string[]>('archives')).toContain(old.ownerKey);
        return null;
      };
      await core.adoptAccount(uid);
      expect(app.store.ownerKey).toBe('accounts/' + uid);
      expect(app.state.snap.workspace).toBeNull();
      expect(await app.store.all('records')).toEqual([]);
      expect(await app.store.all('private')).toEqual([]);
      expect(await waitingCount(app.store)).toBe(0);
      expect(await waitingCount(old)).toBeGreaterThan(0);
      const { olderWorkspaces, openOlderWorkspace } = await import('../../../src/app/workspaces');
      expect(await olderWorkspaces()).toContainEqual(expect.objectContaining({ key: old.ownerKey, name: 'Updated on this device' }));
      expect(await openOlderWorkspace(old.ownerKey)).toBe(true);
      expect(app.state.snap.workspace?.name).toBe('Updated on this device');
    });
  }
});
