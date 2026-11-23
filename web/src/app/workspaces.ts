import appInfo from '@shared/tables/app.json';
import { activateOwner, app, copyStore, duringOwnerChange, openOwner, rememberArchive } from './core';
import { createRepo, workspacePath, type Workspace } from '../data/repo';
import { act } from './act';
import { canonical, sha256Hex } from '../data/journal';
import { isWorkspaceRecord } from '../data/schemas';

const FORMAT = 'delay-due-copy/1';
export const COPY_MAX_BYTES = 1024 * 1024;

interface CopyFile {
  format: typeof FORMAT;
  app: string;
  made_on: string;
  workspace: Workspace | null;
  sha256: string;
}

export async function buildCopy(): Promise<CopyFile> {
  await app.repo.load();
  const contents = {
    format: FORMAT, app: appInfo.app_id,
    made_on: new Date().toISOString(), workspace: app.repo.snap().workspace,
  } as const;
  return { ...contents, sha256: await sha256Hex(canonical(contents)) };
}

async function archiveKeys() {
  return ((await app.boot.get<string[]>('archives')) ?? []).filter((key) => key !== app.store.ownerKey);
}

function isCopy(value: unknown): value is CopyFile {
  if (!value || typeof value !== 'object') return false;
  const copy = value as CopyFile;
  return Object.keys(copy).length === 5 && copy.format === FORMAT && copy.app === appInfo.app_id
    && typeof copy.sha256 === 'string'
    && typeof copy.made_on === 'string' && Number.isFinite(Date.parse(copy.made_on))
    && (copy.workspace === null || isWorkspaceRecord(copy.workspace));
}

type RestoreResult = { ok: true; key: string; copy: CopyFile } | { ok: false; why: 'bad' | 'too_big' };

export async function restoreFromFile(file: Blob): Promise<RestoreResult> {
  const result = await act('archive', { action: 'restore' }, async (): Promise<RestoreResult> => {
    app.telemetry.log('restore_start');
    let result: RestoreResult = { ok: false, why: 'bad' };
    try {
      if (file.size > COPY_MAX_BYTES) return (result = { ok: false, why: 'too_big' });
      let copy: unknown;
      try { copy = JSON.parse(await file.text()); } catch { return result; }
      if (!isCopy(copy)) return result;
      const { sha256, ...contents } = copy;
      if (sha256 !== await sha256Hex(canonical(contents))) return result;
      const key = 'copies/' + crypto.randomUUID();
      const store = await openOwner(key);
      try {
        if (copy.workspace) await store.put('records', workspacePath(copy.workspace.id), copy.workspace);
        await store.put('meta', 'kept_on', copy.made_on);
        await rememberArchive(key);
      } finally {
        store.close();
      }
      return (result = { ok: true, key, copy });
    } finally {
      app.telemetry.log('restore_end', { ok: result.ok ? '1' : '0' });
    }
  }, (result) => result.ok ? 'success' : 'blocked');
  return result ?? { ok: false, why: 'bad' };
}

export interface OlderWorkspace { key: string; date: string; name: string; count: number }

export async function olderWorkspaces(): Promise<OlderWorkspace[]> {
  const rows = await Promise.all((await archiveKeys()).map(async (key) => {
    const store = await openOwner(key);
    try {
      const repo = createRepo({ store });
      await repo.load();
      const value = repo.snap().workspace;
      return { key, date: (await store.get<string>('meta', 'kept_on')) ?? value?.updated_at ?? '', name: value?.name ?? '', count: value ? 1 : 0 };
    } finally {
      store.close();
    }
  }));
  return rows.sort((a, b) => b.date.localeCompare(a.date));
}

export function openOlderWorkspace(key: string): Promise<boolean> {
  return duringOwnerChange(async () => {
    if (!(await archiveKeys()).includes(key)) return false;
    const from = await openOwner(key);
    const next = key.startsWith('copies/') ? from : await openOwner('copies/' + crypto.randomUUID());
    try {
      if (next !== from) await copyStore(from, next);
      const repo = createRepo({ store: next });
      await repo.load();
      await rememberArchive(app.store.ownerKey);
      await next.put('private', 'prefs', app.state.prefs);
      await next.put('private', 'consent', { ...app.state.consent, owner_key: next.ownerKey, sync_on: false });
      await activateOwner(next, repo, 'none');
      return true;
    } finally {
      if (from !== app.store) from.close();
      if (next !== from && next !== app.store) next.close();
    }
  });
}
