import { describe, it, expect, afterEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { boot, stop } from './boot';
import { waitingCount } from '../../../src/data/journal';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

describe('an account with an existing workspace', () => {
  it('shows both workspaces and archives this device before the switch', async () => {
    core = await boot('&link=collision', { seedWorkspace: true });
    const { app } = core;
    const { linkGoogle, useAccountWorkspace } = await import('../../../src/app/account');
    const { olderWorkspaces, openOlderWorkspace } = await import('../../../src/app/workspaces');
    const old = app.store;
    const device = app.state.snap.workspace!;
    const result = await linkGoogle();
    expect(result).toMatchObject({ kind: 'collision' });
    if (result.kind !== 'collision') throw new Error('Expected account in use');
    expect(result.device).toMatchObject({ name: device.name, count: 1, updated: device.updated_at });
    expect(result.account.count).toBe(1);
    expect(result.account.name).not.toBe(device.name);
    const tree = app.remote.tree.bind(app.remote);
    app.remote.tree = async () => {
      expect(await app.boot.get<string[]>('archives')).toContain(old.ownerKey);
      return tree(result.uid);
    };
    await useAccountWorkspace(result.uid);
    expect(app.store.ownerKey).toBe('accounts/' + result.uid);
    expect(app.state.snap.workspace?.name).toBe(result.account.name);
    expect(await waitingCount(app.store)).toBe(0);
    expect(await app.store.all('records')).toHaveLength(1);
    expect(await olderWorkspaces()).toContainEqual(expect.objectContaining({ key: old.ownerKey, name: device.name }));
    expect(await openOlderWorkspace(old.ownerKey)).toBe(true);
    expect(app.state.snap.workspace).toEqual(device);
  });

  it('Keep this only closes the choice', () => {
    const src = readFileSync(new URL('../../../src/screens/S19More.tsx', import.meta.url), 'utf8');
    const keep = src.split('\n').find((line) => line.includes("t('more.keep_this')"));
    expect(keep).toContain('setLink(null)');
    expect(keep).not.toMatch(/adoptAccount|useAccountWorkspace|app\.store|app\.repo|put\(/);
  });
});
