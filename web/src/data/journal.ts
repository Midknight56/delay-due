// The durable journal (16.A4). Every edit is a change row saved with its record in one local transaction.
// Replay sends the rows in order, each in a Firestore transaction that compares the cloud record to base_sha256.
import type { OwnerStore, Tx } from './ownerStore';
import { cloudBody, syncPath, validCloudRecord } from './schemas';
import { pulledRecord } from './domainPull';

export type ChangeState = 'pending' | 'sending' | 'acknowledged' | 'conflict' | 'rejected';
export interface Change {
  schema_version: 1;
  id: string;
  owner_key: string;
  /** Workspace or child document, relative to the signed-in user. */
  path: string;
  base_sha256: string | null;
  after: Record<string, unknown> | null;
  state: ChangeState;
}

export const validSyncPayload = validCloudRecord;

/** Canonical JSON: object keys sorted at every depth, arrays kept in order. */
export function canonical(v: unknown): string {
  if (v === null || typeof v !== 'object') return JSON.stringify(v);
  if (Array.isArray(v)) return `[${v.map(canonical).join(',')}]`;
  const o = v as Record<string, unknown>;
  return `{${Object.keys(o).filter((k) => o[k] !== undefined).sort().map((k) => `${JSON.stringify(k)}:${canonical(o[k])}`).join(',')}}`;
}

export async function sha256Hex(data: string | Uint8Array | ArrayBuffer): Promise<string> {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data instanceof Uint8Array ? data : new Uint8Array(data);
  const h = await crypto.subtle.digest('SHA-256', bytes as BufferSource);
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export const recordHash = async (r: unknown | null | undefined): Promise<string | null> => (r == null ? null : sha256Hex(canonical(r)));

/** What the cloud side of replay must do. The Firestore form is in syncRemote.ts. */
export interface SyncRemote {
  /** In one transaction: cloud hash == afterHash -> 'same'; cloud hash == base -> write `after` (null deletes) -> 'ok';
   * else 'conflict'. A rules refusal -> 'denied'. No signal throws. */
  apply(path: string, base: string | null, after: Record<string, unknown> | null, afterHash: string | null): Promise<'ok' | 'same' | 'conflict' | 'denied'>;
  read(path: string): Promise<Record<string, unknown> | null>;
}

const key = (seq: number) => `c:${String(seq).padStart(10, '0')}`;

export const writeTables = ['records', 'changes', 'meta'] as const;

export async function recordChange(store: OwnerStore, tx: Tx, path: string, after: Record<string, unknown> | null): Promise<void> {
  const target = syncPath(path);
  if (!target) throw new Error('Invalid change path');
  if (!validSyncPayload(path, cloudBody(path, after))) {
    throw new Error(target.kind === 'workspace' ? 'Invalid workspace record' : 'Invalid sync record');
  }
  const before = await tx.get<Record<string, unknown>>('records', path);
  const seq = ((await tx.get<number>('meta', 'seq')) ?? 0) + 1;
  const change: Change = {
    schema_version: 1, id: crypto.randomUUID(), owner_key: store.ownerKey, path,
    base_sha256: await recordHash(cloudBody(path, before ?? null)), after, state: 'pending',
  };
  tx.put('meta', 'seq', seq);
  tx.put('changes', key(seq), change);
  if (after) tx.put('records', path, after); else tx.del('records', path);
}

export async function changes(store: OwnerStore): Promise<Array<{ key: string; value: Change }>> {
  return (await store.all<Change>('changes')).sort((a, b) => (a.key < b.key ? -1 : 1));
}

export async function waitingCount(store: OwnerStore): Promise<number> {
  return (await changes(store)).filter((c) => c.value.state !== 'acknowledged').length;
}

export interface ReplayResult { sent: number; same: number; conflicts: number; denied: number; offline: boolean }

/** Sends waiting rows in order. A conflict holds later rows of the same path and of its children. A refusal holds
 *  only later rows of the same path: the refused row stays waiting with its reason, and one bad record cannot keep
 *  the rest of the queue from the account (judge walk H0, 18 Nov). A child the rules truly need the parent for is
 *  refused on its own, and shows as refused too. */
export async function replay(store: OwnerStore, remote: SyncRemote, o: { canSync: () => boolean }): Promise<ReplayResult> {
  const res: ReplayResult = { sent: 0, same: 0, conflicts: 0, denied: 0, offline: false };
  const held = new Set<string>();
  const heldSelf = new Set<string>();
  for (const { key: k, value: c } of await changes(store)) {
    if (!o.canSync()) break;
    if (c.state === 'acknowledged') { await store.del('changes', k); continue; }
    if (c.state === 'rejected' || heldSelf.has(c.path)) {
      heldSelf.add(c.path);
      continue;
    }
    if (c.state === 'conflict' || [...held].some((h) => c.path === h || c.path.startsWith(`${h}/`))) {
      held.add(c.path);
      continue;
    }
    let out: Awaited<ReturnType<SyncRemote['apply']>> = 'denied';
    const body = cloudBody(c.path, c.after);
    if (validSyncPayload(c.path, body)) {
      await store.put('changes', k, { ...c, state: 'sending' });
      try {
        out = await remote.apply(c.path, c.base_sha256, body, await recordHash(body));
      } catch {
        await store.put('changes', k, { ...c, state: 'pending' });
        res.offline = true;
        break;
      }
    }
    if (out === 'ok' || out === 'same') {
      await store.del('changes', k);
      out === 'ok' ? res.sent++ : res.same++;
    } else {
      await store.put('changes', k, { ...c, state: out === 'conflict' ? 'conflict' : 'rejected' });
      (out === 'conflict' ? held : heldSelf).add(c.path);
      out === 'conflict' ? res.conflicts++ : res.denied++;
    }
  }
  return res;
}

/** "Use this version": the local record wins. The change is rebuilt on the cloud record's hash. */
export async function keepLocal(store: OwnerStore, changeKey: string, remote: SyncRemote, bump: (r: Record<string, unknown>, cloud: Record<string, unknown> | null) => Record<string, unknown>): Promise<void> {
  const c = await store.get<Change>('changes', changeKey);
  if (!c) return;
  const target = syncPath(c.path);
  if (!target) throw new Error('Invalid change path');
  const cloud = await remote.read(c.path);
  if (!validSyncPayload(c.path, cloud)) throw new Error('Invalid cloud record');
  const after = c.after && (!target.domain || (typeof c.after.revision === 'number' && typeof cloud?.revision === 'number'))
    ? bump(c.after, cloud) : c.after;
  if (!validSyncPayload(c.path, cloudBody(c.path, after))) throw new Error('Invalid sync record');
  await store.tx(['changes', 'records'], async (t) => {
    t.put('changes', changeKey, { ...c, after, base_sha256: await recordHash(cloud), state: 'pending' });
    if (after) t.put('records', c.path, after);
  });
}

/** "Use account version": the cloud record replaces the local one; the change row goes. */
export async function takeCloud(store: OwnerStore, changeKey: string, remote: SyncRemote): Promise<void> {
  const c = await store.get<Change>('changes', changeKey);
  if (!c) return;
  if (!syncPath(c.path)) throw new Error('Invalid change path');
  const cloud = await remote.read(c.path);
  if (!validSyncPayload(c.path, cloud)) throw new Error('Invalid sync record');
  await store.tx(['changes', 'records'], async (t) => {
    t.del('changes', changeKey);
    if (cloud) {
      const rows = new Map<string, Record<string, unknown>>();
      for (const path of await t.keys('records')) {
        if (syncPath(path)?.domain && path.split('/')[1] === c.path.split('/')[1]) {
          rows.set(path, (await t.get<Record<string, unknown>>('records', path))!);
        }
      }
      const previous = await t.get<Record<string, unknown>>('records', c.path);
      rows.set(c.path, cloud);
      t.put('records', c.path, pulledRecord(c.path, cloud, previous, rows));
    } else t.del('records', c.path);
  });
}
