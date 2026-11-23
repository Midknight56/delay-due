// The cloud side of journal replay: Firestore transactions under users/<uid>/, and an in memory twin for tests.
import { doc, collection, getDocs, getDocsFromServer, runTransaction, getDoc, query, limit, orderBy, type Firestore } from 'firebase/firestore';
import type { Workspace } from './repo';
import { recordHash, type SyncRemote } from './journal';
import { childCollections, syncPath, validCloudRecord, type DomainRecord } from './schemas';
import { recordId } from '@shared/logic/collections';

export type DomainRow = { path: string; value: DomainRecord };
export type Tree = { workspace: Workspace; children?: DomainRow[] };
export type TreeRemote = SyncRemote & {
  tree(ownerUid: string): Promise<Tree | null>;
  children?(workspaceId: string): Promise<DomainRow[]>;
  isFreshEmptyMemoryRemote?(): boolean;
};

type ListRecords = (collection: string) => Promise<Array<{ id: string; value: DomainRecord }>>;

async function readChildren(workspaceId: string, list: ListRecords): Promise<DomainRow[]> {
  if (!recordId.test(workspaceId)) throw new Error('Invalid workspace id');
  async function readLevel(parent: string, kind?: string): Promise<DomainRow[]> {
    return (await Promise.all(childCollections(kind).map(async (child) => {
      const shelf = `${parent}/${child}`;
      return (await Promise.all((await list(shelf)).map(async ({ id, value }) => {
        const path = `${shelf}/${id}`;
        if (!validCloudRecord(path, value)) throw new Error('Invalid domain record');
        return [{ path, value }, ...(await readLevel(path, child))];
      }))).flat();
    }))).flat();
  }
  return readLevel(`workspaces/${workspaceId}`);
}

function firestoreChildren(db: Firestore, uid: string, workspaceId: string) {
  return readChildren(workspaceId, async (path) =>
    (await getDocsFromServer(collection(db, `users/${uid}/${path}`))).docs.map((row) => ({ id: row.id, value: row.data() })));
}

export async function readWorkspace(db: Firestore, uid: string): Promise<Tree | null> {
  const roots = await getDocs(query(collection(db, 'users', uid, 'workspaces'), orderBy('updated_at', 'desc'), limit(1)));
  if (roots.empty) return null;
  const root = roots.docs[0]!;
  const workspace = root.data();
  if (!validCloudRecord(`workspaces/${root.id}`, workspace)) throw new Error('Invalid workspace record');
  return { workspace: workspace as Workspace, children: await firestoreChildren(db, uid, root.id) };
}

export function createFirestoreRemote(db: Firestore, uid: () => string | null): TreeRemote {
  const ref = (p: string) => {
    const u = uid();
    if (!u) throw new Error('no sign in');
    return doc(db, `users/${u}/${p}`);
  };
  return {
    async apply(p, base, after, afterHash) {
      if (!validCloudRecord(p, after)) return 'denied';
      try {
        return await runTransaction(db, async (tx) => {
          const r = ref(p);
          const snap = await tx.get(r);
          const current = snap.exists() ? snap.data() : null;
          if (!validCloudRecord(p, current)) return 'denied' as const;
          const cloudHash = await recordHash(current);
          if (cloudHash === afterHash) return 'same' as const;
          if (cloudHash !== base) return 'conflict' as const;
          if (after) tx.set(r, after); else tx.delete(r);
          return 'ok' as const;
        });
      } catch (e) {
        const code = (e as { code?: string }).code ?? '';
        if (code === 'permission-denied') return 'denied';
        throw e;
      }
    },
    async read(p) {
      if (!syncPath(p)) throw new Error('Invalid change path');
      const s = await getDoc(ref(p));
      const value = s.exists() ? s.data() : null;
      if (!validCloudRecord(p, value)) throw new Error('Invalid sync record');
      return value;
    },
    tree: (ownerUid) => readWorkspace(db, ownerUid),
    children(workspaceId) {
      const owner = uid();
      if (!owner) throw new Error('no sign in');
      return firestoreChildren(db, owner, workspaceId);
    },
  };
}

/** In memory cloud for tests. `crashAfterCommit` makes the next apply commit and then throw, like a killed app. */
export function createMemoryRemote(storage?: Storage) {
  const storageKey = 'delay-due-test-cloud';
  const saved = storage?.getItem(storageKey);
  const docs = new Map<string, Record<string, unknown>>(saved ? JSON.parse(saved) : []);
  let hasSavedDocs = docs.size > 0;
  let online = true;
  let crashNext = false;
  let validate: (p: string, d: Record<string, unknown> | null) => boolean = () => true;
  const remote: TreeRemote & {
    docs: Map<string, Record<string, unknown>>;
    setOnline(v: boolean): void;
    crashAfterCommit(): void;
    setValidator(f: typeof validate): void;
  } = {
    docs,
    isFreshEmptyMemoryRemote: () => !hasSavedDocs && docs.size === 0,
    setOnline(v) { online = v; },
    crashAfterCommit() { crashNext = true; },
    setValidator(f) { validate = f; },
    async apply(p, base, after, afterHash) {
      if (!online) throw new Error('unavailable');
      const cur = docs.get(p) ?? null;
      if (!validCloudRecord(p, cur) || !validCloudRecord(p, after)) return 'denied';
      const h = await recordHash(cur);
      if (h === afterHash) return 'same';
      if (h !== base) return 'conflict';
      // Revisions advance one step per write, as in Firestore rules.
      if (cur && after && 'revision' in cur && !(after.id === cur.id && after.created_at === cur.created_at && after.revision === Number(cur.revision) + 1)) return 'denied';
      if (!validate(p, after)) return 'denied';
      const value = after ? structuredClone(after) : null;
      if (storage) {
        const updated = new Map(docs);
        if (value) updated.set(p, value); else updated.delete(p);
        storage.setItem(storageKey, JSON.stringify([...updated]));
      }
      if (value) docs.set(p, value); else docs.delete(p);
      hasSavedDocs ||= docs.size > 0;
      if (crashNext) { crashNext = false; throw new Error('killed after commit'); }
      return 'ok';
    },
    async read(p) {
      if (!online) throw new Error('unavailable');
      const value = docs.get(p) ?? null;
      if (!validCloudRecord(p, value)) throw new Error('Invalid sync record');
      return structuredClone(value);
    },
    children(workspaceId) {
      if (!online) throw new Error('unavailable');
      return readChildren(workspaceId, async (path) => [...docs].flatMap(([key, value]) => {
        if (!key.startsWith(path + '/')) return [];
        const id = key.slice(path.length + 1);
        return id.includes('/') ? [] : [{ id, value: structuredClone(value) }];
      }));
    },
    async tree() {
      if (!online) throw new Error('unavailable');
      const roots = [...docs.entries()].filter(([path]) => /^workspaces\/[^/]+$/.test(path));
      roots.sort((a, b) => String(b[1].updated_at).localeCompare(String(a[1].updated_at)));
      const root = roots[0];
      if (!root) return null;
      if (!validCloudRecord(root[0], root[1])) throw new Error('Invalid workspace record');
      const workspace = structuredClone(root[1]) as Workspace;
      return { workspace, children: await remote.children!(workspace.id) };
    },
  };
  return remote;
}
