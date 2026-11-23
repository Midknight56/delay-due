import { describe, it, expect } from 'vitest';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo, WorkspaceExistsError } from '../../src/data/repo';
import { changes, replay } from '../../src/data/journal';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { routeFor } from '../../src/app/route';
import { withWorkspaceFields } from '../../../shared/fixtures/workspace-fields';

const fields = withWorkspaceFields({ name: 'Example workspace' });

describe('a workspace is made once', () => {
  it('a second Start on a saved workspace is refused and writes one record', async () => {
    const store = createMemoryOwnerStore('accounts/u1');
    const repo = createRepo({ store });
    await repo.createWorkspace(fields);
    const first = repo.snap().workspace;
    await expect(repo.createWorkspace(fields)).rejects.toBeInstanceOf(WorkspaceExistsError);
    expect(await store.all('records')).toHaveLength(1);
    expect(repo.snap().workspace).toEqual(first);
    expect((await changes(store)).filter((c) => c.value.path.split('/').length === 2)).toHaveLength(1);
  });

  it('a fresh repo over a store that holds a workspace refuses too (the screen lost the workspace, the store did not)', async () => {
    const store = createMemoryOwnerStore('accounts/u1');
    await createRepo({ store }).createWorkspace(fields);
    const other = createRepo({ store }); // never loaded: its snapshot has no workspace
    await expect(other.createWorkspace(fields)).rejects.toBeInstanceOf(WorkspaceExistsError);
    expect(await store.all('records')).toHaveLength(1);
  });

  it('checks for an existing workspace inside the same write, even across repositories', async () => {
    const store = createMemoryOwnerStore('accounts/concurrent');
    const results = await Promise.allSettled([
      createRepo({ store }).createWorkspace(fields),
      createRepo({ store }).createWorkspace({ ...fields, name: 'Second workspace' }),
    ]);
    expect(results.map((r) => r.status).sort()).toEqual(['fulfilled', 'rejected']);
    const error = results.find((r) => r.status === 'rejected');
    expect(error?.reason).toBeInstanceOf(WorkspaceExistsError);
    expect(await store.all('records')).toHaveLength(1);
    expect(await changes(store)).toHaveLength(1);
  });

  it('with the refusal in place, nothing reaches the cloud as a refused workspace', async () => {
    const store = createMemoryOwnerStore('accounts/u1');
    const repo = createRepo({ store });
    const remote = createMemoryRemote();
    await repo.createWorkspace(fields);
    await replay(store, remote, { canSync: () => true });
    await repo.createWorkspace(fields).catch(() => undefined);
    expect(await replay(store, remote, { canSync: () => true })).toMatchObject({ denied: 0, conflicts: 0 });
  });
});

describe('the route a saved workspace allows', () => {
  it('Setup and the tour go to Home when a workspace is saved', () => {
    expect(routeFor({ hasWorkspace: true, tourDone: true, route: 'setup' })).toBe('home');
    expect(routeFor({ hasWorkspace: true, tourDone: true, route: 'tour' })).toBe('home');
    expect(routeFor({ hasWorkspace: true, tourDone: false, route: 'tour' })).toBe('home');
  });
  it('with no workspace the app still starts at the tour, then Setup', () => {
    expect(routeFor({ hasWorkspace: false, tourDone: false, route: 'home' })).toBe('tour');
    expect(routeFor({ hasWorkspace: false, tourDone: true, route: 'more' })).toBe('setup');
    expect(routeFor({ hasWorkspace: false, tourDone: true, route: 'setup' })).toBeNull();
    expect(routeFor({ hasWorkspace: false, tourDone: false, route: 'about' })).toBeNull();
  });
  it('a saved workspace leaves every other screen where it is', () => {
    for (const r of ['home', 'more', 'about', 'ledger']) expect(routeFor({ hasWorkspace: true, tourDone: true, route: r })).toBeNull();
  });
});
