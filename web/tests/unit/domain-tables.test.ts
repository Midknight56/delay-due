import { afterAll, describe, expect, it, vi } from 'vitest';
import { createSchemaGuard } from '@kit';
import { schemaGuard } from '../../src/data/schemas';
import { joinWorkspaceSchemas } from '@shared/logic/domainTables';
import { pickTourCopy } from '@shared/logic/domainTables';
import workspaceSchema from '@shared/schemas/workspace.schema.json';
import enums from '@shared/schemas/enums.json';
import { app } from '../../src/app/core';
import { t } from '../../src/app/copy';
import { changes, replay } from '../../src/data/journal';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo, workspacePath } from '../../src/data/repo';
import { createMemoryRemote } from '../../src/data/syncRemote';

const fixture = await vi.hoisted(async () => {
  const { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync } = await import('node:fs');
  const { tmpdir } = await import('node:os');
  const { dirname, join } = await import('node:path');
  const { fileURLToPath } = await import('node:url');
  const source = fileURLToPath(new URL('../fixtures/domain-sample/', import.meta.url));
  const temp = mkdtempSync(join(tmpdir(), 'shell-domain-tables-'));
  const shared = join(temp, 'shell', 'shared');

  function copy(path: string) {
    const target = join(shared, path);
    mkdirSync(dirname(target), { recursive: true });
    copyFileSync(join(source, path), target);
    return JSON.parse(readFileSync(target, 'utf8'));
  }

  const cleanup = () => rmSync(temp, { recursive: true, force: true });
  try {
    return {
      strings: copy('tables/strings.domain.en.json'),
      events: copy('tables/events.domain.json'),
      schemas: {
        'workspace_fields.schema.json': copy('schemas/workspace_fields.schema.json'),
        'domain_enums.json': copy('schemas/domain_enums.json'),
      },
      cleanup,
    };
  } catch (error) {
    cleanup();
    throw error;
  }
});

vi.mock('@shared/tables/strings.domain.en.json', () => ({ default: fixture.strings }));
vi.mock('@shared/tables/events.domain.json', () => ({ default: fixture.events }));
afterAll(fixture.cleanup);

describe('app shared files', () => {
  it('uses app tour words first and falls back to shell words card by card', () => {
    const shell = { 'tour.1.title': 'Shell title', 'tour.1.line': 'Shell first line', 'tour.3.title': 'Third title', 'tour.3.line': 'Shell third line', 'tour.2.line_model': 'Model shell', 'tour.2.line_none': 'No model shell' };
    const domain = { 'app.tour.1.title': 'Your hours, kept by you.', 'app.tour.1.line': 'Track your hours.' };
    expect(pickTourCopy(shell, domain, 1)).toEqual({ title: 'Your hours, kept by you.', line: 'Track your hours.' });
    expect(pickTourCopy(shell, domain, 3)).toEqual({ title: 'Third title', line: 'Shell third line' });
  });
  // These sample schemas reference each other, independently of the app's schemas.
  const guard = createSchemaGuard({
    'enums.json': enums,
    'workspace.schema.json': joinWorkspaceSchemas(workspaceSchema, fixture.schemas['workspace_fields.schema.json']),
    ...fixture.schemas,
  });
  const workspace = {
    id: '00000000-0000-4000-8000-000000000001',
    schema_version: 1, name: 'Hours', revision: 1,
    created_at: '2026-11-17T20:00:00.000Z', updated_at: '2026-11-17T20:00:00.000Z',
    rate: 25, currency: 'USD', period_kind: 'weekly', period_anchor: '2026-11-16',
    week_start: 1, ot_rule: { kind: 'none' }, rounding_min: 5,
  };

  it('finds app and shell strings through the same lookup', () => {
    expect(t('s02.title')).toBe('Set up your hours');
    expect(t('home.title')).not.toBe('home.title');
  });

  it('allows app and shell events through telemetry', () => {
    expect(app.telemetry.log('hours_setup', { period_kind: 'weekly', rule_kind: 'none' })).toBe(true);
    expect(app.telemetry.log('save_copy_start')).toBe(true);
  });

  it('checks both sets of workspace fields and rejects unknown fields', () => {
    const check = (record: unknown) => guard.check('workspace.schema.json', record).ok;
    expect(check(workspace)).toBe(true);
    expect(check({ ...workspace, unexpected: true })).toBe(false);
    expect(check({ ...workspace, rounding_min: 7 })).toBe(false);
    const { rate, ...missingRate } = workspace;
    expect(check(missingRate)).toBe(false);
  });

  it('keeps app fields on save and refuses an invalid queued workspace before sync', async () => {
    const check = vi.spyOn(schemaGuard, 'check').mockImplementation(guard.check);
    try {
      const store = createMemoryOwnerStore('local/domain-tables');
      const remote = createMemoryRemote();
      const { id, schema_version, revision, created_at, updated_at, ...fields } = workspace;
      const repo = createRepo({ store, id: () => id, now: () => created_at });
      await expect(repo.createWorkspace({ ...fields, unexpected: true })).rejects.toThrow('Invalid workspace record');
      expect(await changes(store)).toHaveLength(0);
      await expect(repo.createWorkspace(fields)).resolves.toEqual(workspace);
      const [{ key, value }] = await changes(store);
      await store.put('changes', key, { ...value, after: { ...workspace, unexpected: true } });
      await expect(replay(store, remote, { canSync: () => true })).resolves.toMatchObject({ sent: 0, denied: 1 });
      expect(remote.docs.size).toBe(0);
      await store.put('changes', key, value);
      await expect(replay(store, remote, { canSync: () => true })).resolves.toMatchObject({ sent: 1, denied: 0 });
      expect(remote.docs.get(workspacePath(id))).toEqual(workspace);
    } finally {
      check.mockRestore();
    }
  });

  it('rejects a string key that also belongs to the shell', async () => {
    vi.resetModules();
    vi.doMock('@shared/tables/strings.domain.en.json', () => ({
      default: { ...fixture.strings, 'home.title': 'Duplicate' },
    }));
    try {
      await expect(import('../../src/ui/parts')).rejects.toThrow(/home\.title/);
    } finally {
      vi.doUnmock('@shared/tables/strings.domain.en.json');
    }
  });
});
