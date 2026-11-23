// Account lifecycle (16.A4): Link Google, a sign in that already has a list, sign out, and deleting the data.
import { deleteDeviceData } from '../../kit/deviceData';
import { app, set, adoptAccountInside, duringOwnerChange, rememberArchive, signIn, kvOf, dropOwner, beginDeletion } from './core';
import { waitingCount } from '../data/journal';
import { readWorkspace } from '../data/syncRemote';
import { childCollections, domainCollections } from '../data/schemas';
import type { Workspace } from '../data/repo';

type Side = { name: string; count: number; updated: string | null };
export type LinkResult = { kind: 'linked' } | { kind: 'collision'; uid: string; credential?: unknown; device: Side; account: Side } | { kind: 'blocked' } | { kind: 'cancelled' } | { kind: 'failed' };

function side(workspace?: Workspace | null): Side {
  return { name: workspace?.name ?? '', count: workspace ? 1 : 0, updated: workspace?.updated_at ?? null };
}

async function collision(uid: string, credential?: unknown, other?: Workspace | null): Promise<LinkResult> {
  return { kind: 'collision', uid, credential, device: side(app.repo.snap().workspace), account: side(other) };
}

export async function linkGoogle(): Promise<LinkResult> {
  app.telemetry.log('link_start', { provider: 'google' });
  if (app.state.fake) {
    if (new URLSearchParams(location.search).get('link') === 'collision') {
      const uid = 'test-account';
      return collision(uid, undefined, (await app.remote.tree(uid))?.workspace);
    }
    set({ account: 'google' });
    app.telemetry.log('link_end', { provider: 'google', ok: '1', choice: 'this' });
    return { kind: 'linked' };
  }
  if (!app.fb) return linkFailed();
  try {
    if (app.state.account === 'none' && !(await signIn())) return linkFailed();
    const result = await app.fb.kit.linkGoogle();
    if (result.linked) {
      set({ account: 'google' });
      app.telemetry.log('link_end', { provider: 'google', ok: '1', choice: 'this' });
      return { kind: 'linked' };
    }
    if (result.reason === 'blocked' || result.reason === 'cancelled') {
      app.telemetry.log('link_end', { provider: 'google', ok: '0', reason: result.reason });
      return { kind: result.reason };
    }
    if (result.reason !== 'in_use' || !result.credential) return linkFailed();
    // Inspect the other account in a separate Firebase session.
    const { initializeApp, deleteApp } = await import('firebase/app');
    const { initializeAuth, inMemoryPersistence, signInWithCredential } = await import('firebase/auth');
    const { initializeAppCheck, ReCaptchaEnterpriseProvider } = await import('firebase/app-check');
    const { getFirestore } = await import('firebase/firestore');
    const temporary = initializeApp(app.fb.kit.app.options, 'inspect-' + crypto.randomUUID());
    try {
      const key = import.meta.env.VITE_RECAPTCHA_ENTERPRISE_SITE_KEY;
      if (key) initializeAppCheck(temporary, { provider: new ReCaptchaEnterpriseProvider(key) });
      const auth = initializeAuth(temporary, { persistence: inMemoryPersistence });
      const { user } = await signInWithCredential(auth, result.credential as never);
      return collision(user.uid, result.credential, (await readWorkspace(getFirestore(temporary), user.uid))?.workspace);
    } finally {
      await deleteApp(temporary).catch(() => undefined);
    }
  } catch { return linkFailed(); }
}

// The reason is blocked, cancelled or failed only; the auth code goes to the console (kit linkGoogle), never to the log.
function linkFailed(): LinkResult {
  app.telemetry.log('link_end', { provider: 'google', ok: '0', reason: 'failed' });
  return { kind: 'failed' };
}

/** The line S19 shows under Link Google: allow pop-ups, the sign in did not finish, or did not work. Null when there is nothing to say. */
export function linkLineKey(r: LinkResult | null): 'more.link_blocked' | 'more.link_cancelled' | 'more.link_failed' | null {
  if (r?.kind === 'blocked') return 'more.link_blocked';
  if (r?.kind === 'cancelled') return 'more.link_cancelled';
  if (r?.kind === 'failed') return 'more.link_failed';
  return null;
}

export async function useAccountWorkspace(uid: string, credential?: unknown) {
  return duringOwnerChange(async () => {
    if (app.repo.snap().workspace) await rememberArchive(app.store.ownerKey);
    if (!app.state.fake) {
      if (!app.fb || !credential) return false;
      const { signInWithCredential } = await import('firebase/auth');
      const signed = await signInWithCredential(app.fb.kit.auth, credential as never);
      if (signed.user.uid !== uid) throw new Error('owner_changed_during_signin');
    }
    await adoptAccountInside(uid, { copyLocal: false, account: 'google' });
    app.telemetry.log('link_end', { provider: 'google', ok: '1', choice: 'account' });
    return true;
  });
}

export async function pendingCount() { return waitingCount(app.store); }

export async function signOut() {
  return duringOwnerChange(async () => {
    app.telemetry.log('sign_out_start');
    if (app.repo.snap().workspace) await rememberArchive(app.store.ownerKey);
    if (app.fb) await app.fb.kit.auth.signOut();
    const install = (await app.boot.get<string>('install'))!;
    await app.boot.set('owner', 'local/' + install);
    app.telemetry.log('sign_out_end', { ok: '1' });
    location.reload();
  });
}

export interface DeleteProgress { schema_version: 1; owner_key: string; scope: 'local' | 'local_and_cloud'; phase: 'requested' | 'children' | 'workspace' | 'auth' | 'local' | 'done' | 'failed'; started_at: string }

/** The cloud side of a delete. Tests pass their own; the app uses Firestore and Firebase Auth. */
export interface CloudDelete {
  /** Writes users/{uid}/deletion/marker with the server time when the server does not have it yet. After it the rules
   * refuse every record write from any device, so nothing can be written back during or after the delete. */
  markDeletion(): Promise<void>;
  /** True while the server still holds the workspace (read from the server). */
  workspaceLeft(): Promise<boolean>;
  /** Ids left in one child collection, read from the server (never the cache). */
  serverIds(kind: string): Promise<string[]>;
  deleteChildren(kind: string, ids: string[]): Promise<void>;
  deleteWorkspace(): Promise<void>;
  deleteUser(): Promise<void>;
  clearCache(): Promise<void>;
}

const CHILDREN = ['jobs', ...Object.keys(domainCollections).filter((kind) => domainCollections[kind]!.parent), ...childCollections()];
const ORDER: DeleteProgress['phase'][] = ['requested', 'children', 'workspace', 'auth', 'local', 'done'];

async function firestoreDelete(ownerKey: string): Promise<CloudDelete | null> {
  const kit = app.fb?.kit;
  const user = kit?.currentUser();
  if (!kit || !user || ownerKey !== 'accounts/' + user.uid) return null;
  const { collection, getDocsFromServer, getDocFromServer, setDoc, serverTimestamp, writeBatch, doc } = await import('firebase/firestore');
  const db = kit.db;
  const workspaces = collection(db, 'users', user.uid, 'workspaces');
  const roots = async () => (await getDocsFromServer(workspaces)).docs;
  return {
    async markDeletion() {
      const marker = doc(db, 'users', user.uid, 'deletion', 'marker');
      if (!(await getDocFromServer(marker)).exists()) await setDoc(marker, { schema_version: 1, started_at: serverTimestamp() });
    },
    async workspaceLeft() { return (await roots()).length > 0; },
    async serverIds(kind) {
      const workspaces = await roots();
      const parentKinds = domainCollections[kind]?.parent;
      const parents = parentKinds
        ? (await Promise.all(workspaces.flatMap((root) => parentKinds.map((parent) =>
          getDocsFromServer(collection(root.ref, parent)))))).flatMap((found) => found.docs)
        : workspaces;
      const rows = await Promise.all(parents.map((parent) => getDocsFromServer(collection(parent.ref, kind))));
      return rows.flatMap((query) => query.docs.map((row) => row.ref.path));
    },
    async deleteChildren(_kind, ids) {
      const batch = writeBatch(db);
      for (const id of ids) batch.delete(doc(db, id));
      await batch.commit();
    },
    async deleteWorkspace() {
      const pending = await roots();
      for (let i = 0; i < pending.length; i += 400) {
        const batch = writeBatch(db);
        for (const row of pending.slice(i, i + 400)) batch.delete(row.ref);
        await batch.commit();
      }
    },
    async deleteUser() { await user.delete(); },
    async clearCache() { await kit.clearLocalCache(); },
  };
}

/**
 * Deletes the cloud copy (children in batches and checked empty on the server, then the workspace, then the user, then the
 * Firestore cache), then the local copy (16.A4). The deletion record is kept until the end, so a restart resumes at the
 * saved phase and rechecks the server rather than trusting an earlier call.
 */
/** Older lists this device keeps ("Use account list", 16.A4): Delete my data names them and removes them. */
export async function archiveCount(): Promise<number> {
  return ((await app.boot.get<string[]>('archives')) ?? []).filter((k) => k !== app.store.ownerKey).length;
}

async function deleteDataInside(scope: 'local' | 'local_and_cloud', onPhase: (p: DeleteProgress['phase']) => void, o: { resume?: DeleteProgress; cloud?: CloudDelete | null; dropDb?: (ownerKey: string) => Promise<void> } = {}) {
  if (!o.resume) app.telemetry.log('delete_data_start');
  const rec: DeleteProgress = o.resume ? { ...o.resume } : { schema_version: 1, owner_key: app.store.ownerKey, scope, phase: 'requested', started_at: new Date().toISOString() };
  const from = ORDER.indexOf(rec.phase === 'failed' ? 'requested' : rec.phase);
  const todo = (p: DeleteProgress['phase']) => ORDER.indexOf(p) >= from;
  const step = async (phase: DeleteProgress['phase']) => { rec.phase = phase; await app.boot.set('deletion', rec); onPhase(phase); };
  await step(rec.phase === 'failed' ? 'requested' : rec.phase);
  app.hybrid.queue.stop();
  if (rec.scope === 'local_and_cloud') {
    const cloud = o.cloud !== undefined ? o.cloud : await firestoreDelete(rec.owner_key);
    // No Firebase user to delete with: stop with the record kept, never clear only this device (16.A4). Fake mode
    // (dev builds only) has no cloud to delete.
    if (!cloud && !app.state.fake) throw new Error('delete: no account to delete from');
    if (cloud) {
      if (todo('children')) {
        await step('children');
        await cloud.markDeletion();
        for (const k of CHILDREN) {
          for (let ids = await cloud.serverIds(k); ids.length; ids = await cloud.serverIds(k)) await cloud.deleteChildren(k, ids.slice(0, 400));
        }
      }
      if (todo('workspace')) { await step('workspace'); await cloud.deleteWorkspace(); }
      // A read from the server that the workspace is gone, before the sign in that could still reach it goes.
      if (todo('auth') && (await cloud.workspaceLeft())) throw new Error('delete: the workspace is still in the account');
      if (todo('auth')) { await step('auth'); await cloud.deleteUser(); }
      await cloud.clearCache();
    }
  }
  await step('local');
  // The kit's stores on this device: the queue's jobs, the key value store (ledger, payload log, byte totals, ticks)
  // and Firestore's offline cache. Every step runs even when one fails; the owner store below goes either way.
  await deleteDeviceData({ stores: [kvOf(app)], jobs: app.hybrid.jobs, cache: app.fb?.kit }).catch(() => undefined);
  const key = app.store.ownerKey;
  // Every table is emptied first, so the owner store is empty even where its files cannot be removed at once.
  await app.store.clear();
  app.store.close();
  // The active owner and this device's own older workspaces (kept as archives by "Use account list", 16.A4) go. Another
  // account's workspace on a shared device stays: spec 16.A4 deletes "that owner's local files" and Sign out keeps data.
  const drop = o.dropDb ?? dropOwner;
  const archives = (await app.boot.get<string[]>('archives')) ?? [];
  for (const k of [key, ...archives.filter((a) => a !== key)]) await drop(k);
  await app.boot.delete('archives');
  const install = crypto.randomUUID();
  await app.boot.set('install', install);
  await app.boot.set('owner', `local/${install}`);
  await step('done');
  await app.boot.delete('deletion');
  app.telemetry.log('delete_data_end', { ok: '1' });
  location.hash = '#/tour';
  location.reload();
}

export async function deleteData(...args: Parameters<typeof deleteDataInside>) {
  const release = await beginDeletion();
  try { await deleteDataInside(...args); } finally { release(); }
}

/** At start: a deletion record left by a killed delete is finished from its saved phase. True when one ran. */
export async function resumeDeletion(o: { cloud?: CloudDelete | null } = {}): Promise<boolean> {
  const rec = await app.boot.get<DeleteProgress>('deletion');
  if (!rec || rec.owner_key !== app.store.ownerKey) return false;
  if (rec.scope === 'local_and_cloud' && o.cloud === undefined && ORDER.indexOf(rec.phase) < ORDER.indexOf('local')) {
    if (app.fb) await app.fb.kit.auth.authStateReady();
    if (!app.state.fake && app.fb?.kit.currentUser()?.uid !== rec.owner_key.slice('accounts/'.length)) return false;
  }
  await deleteData(rec.scope, () => {}, { resume: rec, ...o });
  return true;
}

