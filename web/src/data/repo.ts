import { newId } from '@kit';
import { canonical, recordChange, writeTables, type Change } from './journal';
import type { OwnerStore, Tx } from './ownerStore';
import { childCollections, cloudBody, syncPath, validCloudRecord, type DomainRecord } from './schemas';
import { pulledRecord } from './domainPull';
import type { DomainRow, Tree, TreeRemote } from './syncRemote';
import { caseVerdict, cleanCaseNotice, draftCase, reminderChange, type CaseRecord, type ReminderEdit } from './cases';
import { parseDay } from '@shared/logic/calendarDay';
import type { TariffCard } from '@shared/logic/quote';

export interface Workspace extends Record<string, unknown> {
  id: string;
  schema_version: 1;
  name: string;
  revision: number;
  created_at: string;
  updated_at: string;
}

export interface JobDoc extends Record<string, unknown> {
  id: string;
  schema_version: 1;
  kind: string;
  state: 'queued' | 'running' | 'waiting_quota' | 'paused' | 'done' | 'failed' | 'cancelled';
  device_id: string;
  payload_ref: string;
  payload_bytes: number;
  attempts: number;
  model_index: number;
  next_try_at: string | null;
  last_error: string | null;
  created_at: string;
  updated_at: string;
}

export interface EvidenceRecord extends DomainRecord {
  id: string;
  case_id: string;
  at: string;
  kind: 'photo' | 'note';
  text: string;
  photo_local_id?: string;
}

export interface StoredCard extends DomainRecord, TariffCard { id: string; source_name: string }

export interface Snapshot {
  workspace: Workspace | null;
  jobs: JobDoc[];
  cases: CaseRecord[];
  evidence: EvidenceRecord[];
  cards: StoredCard[];
}

export const emptySnapshot: Snapshot = { workspace: null, jobs: [], cases: [], evidence: [], cards: [] };

export const workspacePath = (id: string) => 'workspaces/' + id;
const isWorkspace = (key: string) => /^workspaces\/[^/]+$/.test(key);
export const workspaceName = (name: string) => Array.from(name.trim()).slice(0, 60).join('');

export class WorkspaceExistsError extends Error {}
export class LoadError extends Error {
  constructor(readonly cause: unknown) { super('Saved workspace could not be read'); }
}

export function createRepo({ store, now = () => new Date().toISOString(), id = () => crypto.randomUUID(), onWrite }: {
  store: OwnerStore;
  now?: () => string;
  id?: () => string;
  onWrite?: () => void;
}) {
  let snapshot = emptySnapshot;
  const subscribers = new Set<(value: Snapshot) => void>();

  async function load() {
    try {
      const records = await store.all<DomainRecord>('records');
      const saved = records.find(({ key }) => isWorkspace(key));
      const workspace = saved?.value as Workspace | undefined;
      if (saved && !validCloudRecord(saved.key, cloudBody(saved.key, saved.value))) throw new Error('Invalid workspace record');
      const prefix = workspace ? workspacePath(workspace.id) + '/jobs/' : '';
      const jobs = workspace ? records.filter(({ key }) => key.startsWith(prefix)).map(({ value }) => value as JobDoc) : [];
      const casePrefix = workspace ? workspacePath(workspace.id) + '/cases/' : '';
      const cases = workspace ? records
        .filter(({ key }) => key.startsWith(casePrefix) && !key.slice(casePrefix.length).includes('/'))
        .map(({ value }) => value as CaseRecord)
        .sort((a, b) => b.created_at.localeCompare(a.created_at) || a.id.localeCompare(b.id)) : [];
      const root = workspace ? workspacePath(workspace.id) + '/' : '';
      const evidence = workspace ? records
        .filter(({ key }) => key.startsWith(root) && syncPath(key)?.kind === 'events')
        .map(({ value }) => value as EvidenceRecord)
        .sort((a, b) => b.at.localeCompare(a.at) || b.id.localeCompare(a.id)) : [];
      const cards = workspace ? records
        .filter(({ key }) => key.startsWith(root) && syncPath(key)?.kind === 'cards')
        .map(({ value }) => value as StoredCard) : [];
      snapshot = { workspace: workspace ?? null, jobs, cases, evidence, cards };
    } catch (error) {
      throw new LoadError(error);
    }
    for (const fn of subscribers) fn(snapshot);
  }

  const root = async (tx: Tx) => (await tx.keys('records')).find(isWorkspace);
  async function write<T>(fn: (tx: Tx) => Promise<T>, blobs = false) {
    const result = await store.tx(blobs ? [...writeTables, 'blobs'] : [...writeTables], fn);
    await load();
    onWrite?.();
    return result;
  }

  function putDomainRecord(path: string, record: DomainRecord | null) {
    return write(async (tx) => {
      const workspace = await root(tx);
      if (!workspace || !path.startsWith(workspace + '/') || !syncPath(path)?.domain) {
        throw new Error('Invalid app record path');
      }
      await recordChange(store, tx, path, record);
    });
  }

  function updateCase(id: string, edit: (current: CaseRecord) => CaseRecord | null) {
    return write(async (tx) => {
      const workspace = await root(tx);
      if (!workspace) return null;
      const path = workspace + '/cases/' + id;
      const current = await tx.get<CaseRecord>('records', path);
      if (!current) return null;
      const updated = edit(current);
      if (!updated) return null;
      const next = cleanCaseNotice(updated);
      if (next.state === 'draft' || next.state === 'verdict') {
        next.state = caseVerdict(next).amount ? 'verdict' : 'draft';
      }
      const saved = { ...next, revision: current.revision + 1, updated_at: now() };
      await recordChange(store, tx, path, saved);
      return saved;
    });
  }

  async function savePull(
    workspace: Workspace, rows: DomainRow[], stillCurrent: () => boolean, baseline?: Map<string, string>, seq?: number,
  ) {
    const path = workspacePath(workspace.id);
    if (!validCloudRecord(path, workspace)) throw new Error('Invalid workspace record');
    const isChild = (key: string) => key.startsWith(path + '/') && !!syncPath(key)?.domain;
    for (const row of rows) {
      if (!isChild(row.path) || !validCloudRecord(row.path, row.value)) throw new Error('Invalid remote child');
    }
    await store.tx(['records', 'changes', 'meta'], async (tx) => {
      const current = await root(tx);
      if (!stillCurrent() || (current && current !== path) || (!current && baseline)) return;
      if (baseline && (await tx.get<number>('meta', 'seq')) !== seq) return;
      const waiting = new Set<string>();
      for (const key of await tx.keys('changes')) {
        const change = await tx.get<Change>('changes', key);
        if (change) waiting.add(change.path);
      }
      const existing = new Map<string, DomainRecord>();
      for (const key of await tx.keys('records')) {
        if (isChild(key)) existing.set(key, (await tx.get<DomainRecord>('records', key))!);
      }
      const unchanged = (key: string) => !waiting.has(key) &&
        (!baseline || baseline.get(key) === (existing.has(key) ? canonical(existing.get(key)) : undefined));
      const merged = new Map(existing);
      if (baseline) {
        const received = new Set(rows.map((row) => row.path));
        for (const key of baseline.keys()) {
          if (!received.has(key) && unchanged(key)) merged.delete(key);
        }
      }
      const updated = rows.filter(({ path }) => unchanged(path));
      for (const row of updated) merged.set(row.path, row.value);
      const filled = updated.map(({ path, value }) => ({ path, value: pulledRecord(path, value, existing.get(path), merged) }));
      if (!stillCurrent()) return;
      if (!current) tx.put('records', path, workspace);
      for (const key of existing.keys()) if (!merged.has(key)) tx.del('records', key);
      for (const row of filled) tx.put('records', row.path, row.value);
    });
    await load();
  }

  return {
    load,
    snap: () => snapshot,
    subscribe(fn: (value: Snapshot) => void) {
      subscribers.add(fn);
      return () => subscribers.delete(fn);
    },
    createWorkspace<T extends { name: string }>(fields: T) {
      return write(async (tx) => {
        if (await root(tx)) throw new WorkspaceExistsError();
        const name = workspaceName(fields.name);
        if (!name) throw new Error('Workspace name is required');
        const timestamp = now();
        const workspace: Workspace = { ...fields, id: id(), schema_version: 1, name, revision: 1, created_at: timestamp, updated_at: timestamp };
        await recordChange(store, tx, workspacePath(workspace.id), workspace);
        return workspace;
      });
    },
    updateWorkspace<T extends { name: string }>(fields: T) {
      return write(async (tx) => {
        const path = await root(tx);
        if (!path) return;
        const name = workspaceName(fields.name);
        if (!name) throw new Error('Workspace name is required');
        const previous = (await tx.get<Workspace>('records', path))!;
        if (previous.revision >= 1_000_000) throw new Error('Workspace revision limit reached');
        const next = {
          ...previous, ...fields, id: previous.id, schema_version: previous.schema_version,
          name, revision: previous.revision + 1, created_at: previous.created_at, updated_at: now(),
        };
        await recordChange(store, tx, path, next);
        return next;
      });
    },
    deleteWorkspace() {
      return write(async (tx) => {
        const path = await root(tx);
        if (!path) return;
        const children = (await tx.keys('records')).filter((key) => key.startsWith(path + '/') && syncPath(key));
        for (const key of children.sort((a, b) => b.split('/').length - a.split('/').length)) {
          await recordChange(store, tx, key, null);
        }
        await recordChange(store, tx, path, null);
      });
    },
    putJob(job: JobDoc) {
      return write(async (tx) => {
        const path = await root(tx);
        if (path) await recordChange(store, tx, path + '/jobs/' + job.id, job);
      });
    },
    putDomainRecord,
    updateCase,
    async createCase(workspaceId: string) {
      const stamp = now();
      const record = draftCase(newId(Date.parse(stamp)), stamp);
      await putDomainRecord(workspacePath(workspaceId) + '/cases/' + record.id, record);
      return record;
    },
    addEvidence(workspaceId: string, caseId: string, date: string, note: string, photo?: Blob) {
      const noteText = note.trim();
      if (!parseDay(date) || (!noteText && !photo)) throw new Error('Evidence needs a date and a note or photo');
      return write(async (tx) => {
        const workspace = workspacePath(workspaceId);
        const parent = workspace + '/cases/' + caseId;
        if (await root(tx) !== workspace || !await tx.get('records', parent)) throw new Error('Case changed');
        const eventId = newId(Date.parse(now()));
        const photoId = photo ? 'evidence/' + eventId : undefined;
        const record: EvidenceRecord = {
          id: eventId, case_id: caseId, at: date + 'T00:00:00.000Z', kind: photo ? 'photo' : 'note', text: noteText,
          ...(photoId ? { photo_local_id: photoId } : {}),
        };
        if (photoId) tx.put('blobs', photoId, photo);
        await recordChange(store, tx, parent + '/events/' + eventId, record);
      }, !!photo);
    },
    evidencePhoto(evidence: EvidenceRecord) {
      return evidence.photo_local_id ? store.get<Blob>('blobs', evidence.photo_local_id) : Promise.resolve(undefined);
    },
    saveReminder(workspaceId: string, caseId: string, edit: ReminderEdit, date: string) {
      return write(async (tx) => {
        const workspace = workspacePath(workspaceId);
        const path = workspace + '/cases/' + caseId;
        const record = await tx.get<CaseRecord>('records', path);
        const change = record && reminderChange(record, edit, date);
        if (await root(tx) !== workspace || !record || !change || record.revision >= 1_000_000) return false;
        await recordChange(store, tx, path, { ...record, ...change, revision: record.revision + 1, updated_at: now() });
        return true;
      });
    },
    saveTariffCards(workspaceId: string, rows: StoredCard[]) {
      return write(async (tx) => {
        const workspace = workspacePath(workspaceId);
        if (await root(tx) !== workspace) throw new Error('Workspace changed');
        for (const row of rows) {
          const path = workspace + '/cards/' + row.id;
          if (!await tx.get('records', path)) await recordChange(store, tx, path, row);
        }
      });
    },
    pullTree(tree: Tree, stillCurrent: () => boolean = () => true) {
      return savePull(tree.workspace, tree.children ?? [], stillCurrent);
    },
    async pullChildren(remote: TreeRemote, stillCurrent: () => boolean = () => true) {
      const workspace = snapshot.workspace;
      if (!workspace || !remote.children || !childCollections().length) return;
      const prefix = workspacePath(workspace.id) + '/';
      const baseline = await store.tx(['records', 'changes', 'meta'], async (tx) => {
        const rows = new Map<string, string>();
        for (const path of await tx.keys('records')) {
          if (path.startsWith(prefix) && syncPath(path)?.domain) rows.set(path, canonical(await tx.get('records', path)));
        }
        const pending = new Set<string>();
        for (const key of await tx.keys('changes')) {
          const change = await tx.get<Change>('changes', key);
          if (change) pending.add(change.path);
        }
        return { rows, pending, seq: await tx.get<number>('meta', 'seq') };
      });
      const rows = await remote.children(workspace.id);
      if (rows.length === 0 && remote.isFreshEmptyMemoryRemote?.()) return;
      // If anything was journaled during the read, retry on the next sync instead of applying an old snapshot.
      await savePull(workspace, rows.filter(({ path }) => !baseline.pending.has(path)), stillCurrent,
        new Map([...baseline.rows].filter(([path]) => !baseline.pending.has(path))), baseline.seq);
    },
  };
}

export type Repo = ReturnType<typeof createRepo>;
