import { describe, it, expect, afterEach } from 'vitest';
import { boot, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));
const file = (o: unknown) => new Blob([JSON.stringify(o)], { type: 'application/json' });

describe('Save a copy and Open a saved copy', () => {
  it('restores the workspace and keeps the one in use reachable', async () => {
    core = await boot('', { seedWorkspace: true });
    const { app } = core;
    const workspaces = await import('../../../src/app/workspaces');
    const before = app.repo.snap().workspace!;
    const copy = await workspaces.buildCopy();
    expect(copy.workspace).toEqual(before);
    expect(JSON.stringify(copy)).not.toContain('"consent"');
    await app.repo.updateWorkspace({ name: 'Current workspace' });
    await core.saveConsent({ current_country: 'CA' });

    const result = await workspaces.restoreFromFile(file(copy));
    expect(result.ok).toBe(true);
    if (!result.ok) throw new Error('Restore failed');
    expect(app.repo.snap().workspace?.name).toBe('Current workspace');
    expect(await workspaces.olderWorkspaces()).toContainEqual(expect.objectContaining({ key: result.key }));
    expect(await workspaces.openOlderWorkspace(result.key)).toBe(true);
    expect(app.repo.snap().workspace).toEqual(before);
    expect(app.state.consent.current_country).toBe('CA');
    const previous = (await workspaces.olderWorkspaces()).find((x) => x.name === 'Current workspace')!;
    expect(await workspaces.openOlderWorkspace(previous.key)).toBe(true);
    expect(app.repo.snap().workspace?.name).toBe('Current workspace');
    expect(app.events.filter((e) => e.name === 'restore_end').at(-1)?.params).toEqual({ ok: '1' });
  });

  it('rejects invalid, foreign and oversized files before changing saved data', async () => {
    core = await boot('', { seedWorkspace: true });
    const workspaces = await import('../../../src/app/workspaces');
    const copy = await workspaces.buildCopy();
    const before = await workspaces.olderWorkspaces();
    for (const bad of [{ ...copy, format: 'foreign' }, { ...copy, workspace: { ...copy.workspace, id: '../bad' } }, { ...copy, workspace: { ...copy.workspace, name: 'Changed name' } }, { ...copy, consent: {} }]) {
      expect(await workspaces.restoreFromFile(file(bad))).toEqual({ ok: false, why: 'bad' });
    }
    expect(await workspaces.restoreFromFile(new Blob(['{broken']))).toEqual({ ok: false, why: 'bad' });
    const huge = { size: workspaces.COPY_MAX_BYTES + 1, text: () => { throw new Error('read oversized file'); } } as unknown as Blob;
    expect(await workspaces.restoreFromFile(huge)).toEqual({ ok: false, why: 'too_big' });
    expect(await workspaces.olderWorkspaces()).toEqual(before);
  });
});
