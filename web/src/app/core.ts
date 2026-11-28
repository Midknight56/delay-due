// The app core: start up, the owner store, the repository, sign in, sync, consent, the kit, and one state object
// the screens read through useApp().
import { useEffect, useState } from 'preact/hooks';
import { createSignalWatcher, createManualSignal, createTelemetry, createIdbStore, createMemoryStore, type GateState, type PayloadDescription, type PreviewDecision, type Job, type KeyValueStore, type SignalWatcher, type RemoteSource, type Kit } from '@kit';
import { guardCounts, eventLog, eventTable } from './telemetry';
import { createIdbOwnerStore, createMemoryOwnerStore, deleteOwnerDb, TABLES, type OwnerStore } from '../data/ownerStore';
import { createRepo, emptySnapshot, workspacePath, type Repo, type Snapshot } from '../data/repo';
import { storedPersonalValues } from '../data/schemas';
import { replay, waitingCount, changes, type Change } from '../data/journal';
import { createMemoryRemote, type TreeRemote } from '../data/syncRemote';
import { createHybrid, type Hybrid } from '../ai/hybrid';
import { features } from '../ai/features';
import { traceBackend, traceRouter } from '../ai/trace';
// Types only: the demo model loads through a dynamic import in start(), so a production build leaves it out.
import type { DemoBackend, DeviceState } from '../ai/demoBackend';
import { defaultConsent, cloudClosed, type Consent, type Closed, REGION_CODES } from '../ai/consent';
import { jobHandlers, mirrorJob } from '../ai/jobs';
import { reviewPendingSeconds } from '../ai/caseReads';
import { t } from './copy';
import { logJobChanges, logReject } from './events';
import { syncLoop } from './syncLoop';
import { deviceReady, signedInFirst, type DeviceAvailability } from './signedInFirst';

export interface Prefs {
  schema_version: 1; device_id: string; tour_done: boolean; private_device: 'yes' | 'no' | 'unknown';
}
export interface AskRequest { desc: PayloadDescription; needAnswers: boolean; resolve: (d: PreviewDecision) => void; image?: { url: string; width: number; height: number }; allowOffline?: boolean }
export interface ToastMsg { text: string; action?: string; onAction?: () => void }
export type AppGateState = GateState | { kind: 'checking' };

export interface AppState {
  ready: boolean;
  snap: Snapshot;
  prefs: Prefs;
  consent: Consent;
  online: boolean;
  waiting: number;
  account: 'none' | 'anonymous' | 'google';
  gate: AppGateState;
  gateChecking: boolean;
  freshFetch: boolean;
  conflicts: Array<{ key: string; change: Change }>;
  jobs: Job[];
  ask: AskRequest | null;
  toast: ToastMsg | null;
  storageError: boolean;
  /** The offline shell (app/offline.ts). */
  offline: { ready: boolean; noShell: boolean; updateReady: boolean };
  fake: boolean;
}

type Firebase = typeof import('./firebase');

const localEvents = eventLog();

export const app = {
  state: null as unknown as AppState,
  store: null as unknown as OwnerStore,
  repo: null as unknown as Repo,
  hybrid: null as unknown as Hybrid,
  boot: null as unknown as KeyValueStore,
  signal: null as unknown as SignalWatcher,
  remote: null as unknown as TreeRemote,
  demo: null as DemoBackend | null,
  fb: null as null | Awaited<ReturnType<Firebase['startFirebase']>>,
  // Debug builds assert on a refused event or a count outside 0 to 999 (T32); release builds drop or cap it quietly.
  // Events go only to the local log in memory until Analytics is on (7d, PRIVACY.md).
  telemetry: guardCounts(createTelemetry({
    events: eventTable, featureIds: () => features.map((feature) => feature.id),
    sink: localEvents.sink, strict: import.meta.env.DEV,
  }), import.meta.env.DEV),
  events: localEvents.list,
  subs: new Set<(s: AppState) => void>(),
};

export function set(patch: Partial<AppState>) {
  app.state = { ...app.state, ...patch };
  app.subs.forEach((cb) => cb(app.state));
}

let gateCheck: Promise<GateState> | undefined;

export function refreshModelGate(): Promise<GateState> {
  if (gateCheck) return gateCheck;
  const gate = app.hybrid.gate;
  set({ gateChecking: true });
  gateCheck = gate.refresh().then((result) => {
    // An unchanged result does not call the gate subscriber.
    if (app.hybrid?.gate === gate && app.state.gate.kind === 'checking') set({ gate: result });
    return result;
  }).finally(() => {
    if (app.hybrid?.gate !== gate) return;
    gateCheck = undefined;
    set({ gateChecking: false });
  });
  return gateCheck;
}

export function useApp(): AppState {
  const [s, setS] = useState(app.state);
  useEffect(() => { const cb = (x: AppState) => setS(x); app.subs.add(cb); setS(app.state); return () => { app.subs.delete(cb); }; }, []);
  return s;
}

/** Dev and the e2e build. Vite replaces both parts at build time, so in a release build every `if (TEST_BUILD)` block,
 *  and the demo model it imports, is left out of the bundle (tools/gates/prod_guard.mjs proves it). */
const TEST_BUILD = import.meta.env.DEV || import.meta.env.MODE === 'e2e';
const workspaceSample = TEST_BUILD ? Object.values(import.meta.glob<Record<string, unknown>>(
  '@shared/fixtures/workspace_fields.sample.json', { eager: true, import: 'default' },
))[0] ?? {} : {};

/** Fake mode: dev builds only. A production URL with ?fake=1 gets the real app (R37). */
/** Dev builds and the end to end test build only (`vite build --mode e2e`). A release build drops this code. */
export function isFake(): boolean {
  if (!TEST_BUILD) return false;
  return new URLSearchParams(location.search).get('fake') === '1';
}

const nowIso = () => new Date().toISOString();

const memoryOwners = new Map<string, OwnerStore>();
export async function openOwner(key: string): Promise<OwnerStore> {
  if (globalThis.indexedDB) return createIdbOwnerStore(key, indexedDB, app.state.fake);
  if (!memoryOwners.has(key)) memoryOwners.set(key, createMemoryOwnerStore(key));
  return memoryOwners.get(key)!;
}

export async function dropOwner(key: string) {
  if (globalThis.indexedDB) await deleteOwnerDb(key, indexedDB, app.state.fake);
  else memoryOwners.delete(key);
}

export async function copyStore(from: OwnerStore, to: OwnerStore) {
  const data = await Promise.all(TABLES.map((table) => from.all(table)));
  await to.tx([...TABLES], (tx) => {
    for (const [i, rows] of data.entries()) {
      const table = TABLES[i]!;
      for (const { key, value } of rows) tx.put(table, key, table === 'changes' ? { ...value as Change, owner_key: to.ownerKey } : value);
    }
  });
}

export async function loadPrivate() {
  const store = app.store;
  const prefs = (await store.get<Prefs>('private', 'prefs')) ?? app.state.prefs;
  const consent = (await store.get<Consent>('private', 'consent')) ?? defaultConsent(store.ownerKey, nowIso());
  set({ prefs, consent: { ...consent, owner_key: store.ownerKey } });
}

export async function rememberArchive(key: string) {
  const archives = (await app.boot.get<string[]>('archives')) ?? [];
  if (!archives.includes(key)) await app.boot.set('archives', [...archives, key]);
}
export async function savePrefs(patch: Partial<Prefs>) {
  const prefs = { ...app.state.prefs, ...patch };
  await app.store.put('private', 'prefs', prefs);
  set({ prefs });
}

export async function saveConsent(patch: Partial<Consent>) {
  const previous = app.state.consent;
  const consent: Consent = { ...previous, ...patch, owner_key: app.store.ownerKey, updated_at: nowIso() };
  // Turning Cloud help off takes back every Send for queued work (16.A2): a later yes does not revive them.
  if (!consent.cloud_help_on) {
    consent.file_grants = [];
    consent.text_features = [];
  }
  await app.store.put('private', 'consent', consent);
  set({ consent });
  for (const feature of previous.text_features) if (!consent.text_features.includes(feature)) await app.hybrid.preview.setDontAsk(feature, false);
  if (!consent.cloud_help_on) await cancelUnsent();
  kickSync();
}

// ---------- cloud gate ----------

export function closedReason(): Closed | null {
  const src = app.hybrid?.config;
  return cloudClosed({
    ownerKey: app.store.ownerKey, activeOwner: app.store.ownerKey, consent: app.state.consent, freshFetch: app.state.freshFetch,
    cloudEnabled: !!src && app.state.freshFetch && src.string('cloud_enabled') === 'true',
    allowedRaw: app.state.freshFetch ? src?.string('cloud_allowed_countries') : undefined,
  });
}
export const cloudOpen = () => closedReason() === null;

/** Opens S21 and waits for the answer. */
// One What goes up sheet at a time: a second ask waits its turn (a second sheet overwrote the first, which waited forever).
let askTurn: Promise<unknown> = Promise.resolve();
export function askUp(desc: PayloadDescription, image?: AskRequest['image'], allowOffline = false): Promise<PreviewDecision> {
  const mine = askTurn.then(() => new Promise<PreviewDecision>((resolve) => {
    const needAnswers = app.state.consent.adult !== 'yes' || !app.state.consent.current_country;
    set({ ask: { desc, needAnswers, image, allowOffline, resolve: (d) => { set({ ask: null }); resolve(d); } } });
  }));
  askTurn = mine.catch(() => undefined);
  return mine;
}

// ---------- sync ----------

let switching = false;
let deleting = false;
let ownerChange: Promise<unknown> | undefined;
let replaying: Promise<unknown> | undefined;
export function canSync() {
  return !deleting && !switching && app.store.ownerKey.startsWith('accounts/') && app.state.consent.sync_on && app.state.online && app.state.account !== 'none';
}

export async function refreshWaiting() {
  const store = app.store;
  const n = await waitingCount(store);
  const conflicts = (await changes(store)).filter((c) => c.value.state === 'conflict' || c.value.state === 'rejected').map((c) => ({ key: c.key, change: c.value }));
  // Writes made while start() runs can land before the hybrid layer exists.
  const jobs = app.hybrid ? await app.hybrid.jobs.list() : [];
  const open = jobs.filter((j) => j.status !== 'done' && j.status !== 'removed' && j.status !== 'failed').length;
  if (store !== app.store) return;
  logJobChanges(jobs);
  set({ waiting: n + open, conflicts, jobs });
}

// One round: replay the waiting writes, then pull. A round that throws leaves its writes waiting (syncLoop).
export const kickSync = syncLoop(async () => {
  if (deleting || switching || await app.boot.get('deletion')) return false;
  if (app.state.consent.sync_on && app.state.online && app.state.account === 'none' && !app.store.ownerKey.startsWith('copies/')) await signIn();
  const store = app.store;
  if (canSync()) {
    const repo = app.repo;
    const remote = app.remote;
    const current = () => store === app.store && canSync();
    replaying = (async () => {
      const result = await replay(store, remote, { canSync: current });
      if (!result.offline && current()) await repo.pullChildren(remote, current);
    })();
    await replaying;
    replaying = undefined;
  }
  return true;
}, async () => {
  replaying = undefined;
  await refreshWaiting();
});

export async function beginDeletion() {
  if (deleting) throw new Error('deletion_in_progress');
  deleting = true;
  await ownerChange?.catch(() => undefined);
  await replaying?.catch(() => undefined);
  app.hybrid.queue.stop();
  return () => { deleting = false; };
}

export async function duringOwnerChange<T>(fn: () => Promise<T>): Promise<T> {
  if (switching || deleting || await app.boot.get('deletion')) throw new Error('owner_change_in_progress');
  if (switching || deleting) throw new Error('owner_change_in_progress');
  switching = true;
  app.hybrid.queue.stop();
  const run = async () => {
    await replaying?.catch(() => undefined);
    return fn();
  };
  const next = run();
  ownerChange = next;
  try {
    return await next;
  } finally {
    switching = false;
    ownerChange = undefined;
    if (!deleting) app.hybrid.queue.start();
  }
}

export async function activateOwner(next: OwnerStore, repo: Repo, account: AppState["account"]) {
  await app.boot.set('owner', next.ownerKey);
  app.store.close();
  app.store = next;
  app.repo = repo;
  repo.subscribe((snap) => { if (app.repo === repo) set({ snap }); });
  await loadPrivate();
  await app.hybrid.preview.load();
  set({ snap: repo.snap(), account });
  await refreshWaiting();
}

export function adoptAccount(uid: string, opts: { copyLocal?: boolean; account?: AppState["account"] } = {}) {
  return duringOwnerChange(() => adoptAccountInside(uid, opts));
}

export async function adoptAccountInside(uid: string, opts: { copyLocal?: boolean; account?: AppState["account"] } = {}) {
  const target = 'accounts/' + uid;
  const old = app.store;
  const account = opts.account ?? app.state.account;
  if (old.ownerKey === target) { set({ account }); return; }
  const next = await openOwner(target);
  const local = old.ownerKey.startsWith('local/');
  const canMove = local && opts.copyLocal !== false;
  const oldWorkspace = app.repo.snap().workspace;
  const repo = createRepo({ store: next, onWrite: kickSync });
  try {
    await repo.load();
    if (oldWorkspace && (!canMove || repo.snap().workspace)) await rememberArchive(old.ownerKey);
    if (!repo.snap().workspace) {
      const remote = await app.remote.tree(uid).catch(() => undefined);
      if (remote) {
        if (oldWorkspace) await rememberArchive(old.ownerKey);
        await repo.pullTree(remote);
      } else if (canMove && oldWorkspace && remote === null) await copyStore(old, next);
      else if (oldWorkspace) await rememberArchive(old.ownerKey);
      await repo.load();
    }
    await activateOwner(next, repo, account);
  } catch (error) {
    if (app.store !== next) next.close();
    throw error;
  }
}

async function pullWorkspace(uid: string) {
  if (app.repo.snap().workspace) return;
  const repo = app.repo;
  const tree = await app.remote.tree(uid).catch(() => null);
  if (tree && app.repo === repo && !repo.snap().workspace) {
    await repo.pullTree(tree, () => app.repo === repo && !repo.snap().workspace);
  }
}
// One Firebase sign in at a time: two anonymous sign ups at once make two users, and sync could adopt the first
// while the SDK keeps the second.
let quiet: ReturnType<Kit['signInQuietly']> | null = null;
function quietSignIn() {
  if (!quiet) quiet = app.fb!.kit.signInQuietly().finally(() => { quiet = null; });
  return quiet;
}

// One app sign in at a time: sync and Link Google can both ask, and two at once would open the account's store twice.
let signingIn: Promise<boolean> | null = null;
export function signIn(): Promise<boolean> {
  if (!signingIn) signingIn = signInOnce().finally(() => { signingIn = null; });
  return signingIn;
}

async function signInOnce(): Promise<boolean> {
  if (app.state.fake) {
    await adoptAccount('fake-user', { account: 'anonymous' });
    return true;
  }
  if (!app.fb) return false;
  const r = await quietSignIn();
  const u = app.fb.kit.currentUser();
  if (r !== 'signed_in' || !u) return false;
  await adoptAccount(u.uid, { account: u.isAnonymous ? 'anonymous' : 'google' });
  await pullWorkspace(u.uid);
  return true;
}

async function cancelUnsent() {
  for (const j of await app.hybrid.jobs.list()) if (j.status === 'waiting' || j.status === 'waiting_quota') await app.hybrid.queue.remove(j.id);
  await refreshWaiting();
}

// ---------- start ----------

const emptyState = (fake: boolean): AppState => ({
  ready: false, snap: emptySnapshot,
  prefs: { schema_version: 1, device_id: crypto.randomUUID(), tour_done: false, private_device: 'unknown' },
  consent: defaultConsent('pending', nowIso()), online: navigator.onLine, offline: { ready: false, noShell: false, updateReady: false }, waiting: 0, account: 'none', gate: { kind: 'checking' }, gateChecking: false,
  freshFetch: false, conflicts: [], jobs: [], ask: null, toast: null, storageError: false, fake,
});

export async function start(): Promise<void> {
  const fake = isFake();
  app.fb = null;
  app.demo = null;
  app.hybrid = null as unknown as Hybrid;
  gateCheck = undefined;
  memoryOwners.clear();
  app.state = emptyState(fake);
  const params = new URLSearchParams(location.search);
  app.boot = globalThis.indexedDB ? createIdbStore(fake ? 'delay-due-test-boot' : 'delay-due-boot', 'kv') : createMemoryStore();
  let install = await app.boot.get<string>('install');
  if (!install) { install = crypto.randomUUID(); await app.boot.set('install', install); }
  const owner = (await app.boot.get<string>('owner')) ?? `local/${install}`;
  app.store = await openOwner(owner);
  app.repo = createRepo({ store: app.store, onWrite: () => { kickSync(); } });
  await app.repo.load();
  set({ snap: app.repo.snap() });
  app.repo.subscribe((snap) => set({ snap }));
  await loadPrivate();
  if (!(await app.store.get('private', 'prefs'))) await savePrefs({});

  let source: RemoteSource | undefined;
  let backend;
  let languageModel: DeviceAvailability | undefined;
  if (TEST_BUILD && fake) {
    const { createDemoBackend, demoLanguageModel } = await import('../ai/demoBackend');
    const manual = createManualSignal(params.get('offline') === '1' ? false : navigator.onLine);
    window.addEventListener('online', () => manual.set(true));
    window.addEventListener('offline', () => manual.set(false));
    app.signal = manual;
    const demo = createDemoBackend({ state: (params.get('device') as DeviceState) ?? 'unavailable', online: () => app.signal.online() });
    app.demo = demo;
    backend = demo;
    languageModel = demoLanguageModel(demo);
    const cloud = params.get('cloud') !== '0';
    let fetched = false;
    source = {
      async fetchAndActivate() { if (!app.signal.online()) throw new Error('offline'); fetched = true; return true; },
      getString: (k) => (!fetched ? undefined : k === 'cloud_enabled' ? String(cloud) : k === 'cloud_allowed_countries' ? JSON.stringify(REGION_CODES) : undefined),
      hasFetched: () => fetched,
    };
    const memory = createMemoryRemote(import.meta.env.MODE === 'e2e' ? window.sessionStorage : undefined);
    const other = { ...workspaceSample, id: crypto.randomUUID(), schema_version: 1 as const, name: t('test.account_workspace'), revision: 1, created_at: nowIso(), updated_at: nowIso() };
    app.remote = { ...memory, tree: async (uid) => uid === "test-account" ? { workspace: other } : null };
    if (owner.startsWith("accounts/")) set({ account: "anonymous" });
    (window as unknown as { __shell: unknown }).__shell = app;
  } else {
    app.signal = createSignalWatcher(window);
    const { startFirebase } = await import('./firebase');
    app.fb = await startFirebase();
    if (app.fb) {
      backend = app.fb.backend;
      source = app.fb.source;
      app.remote = app.fb.remote;
    } else {
      // No Firebase: only dev and test builds reach here (a production build stops without its keys).
      if (!TEST_BUILD) throw new Error('no firebase keys in this build');
      const { createDemoBackend } = await import('../ai/demoBackend');
      backend = createDemoBackend({ state: 'no_api', online: () => false });
      app.remote = createMemoryRemote();
      (app.remote as ReturnType<typeof createMemoryRemote>).setOnline(false);
    }
  }

  app.hybrid = createHybrid({
    // Dev server, unit tests, e2e and proof builds keep the model trace; the release build (mode production) does not.
    trace: import.meta.env.MODE !== 'production' ? { backend: traceBackend, router: traceRouter } : undefined,
    backend: signedInFirst(backend!, {
      hasUser: () => !app.fb || Boolean(app.fb.kit.currentUser()),
      isOnline: () => app.signal.online(),
      // The model only needs a Firebase user. Account adoption belongs to signIn().
      startSignIn: quietSignIn,
      deviceReady: (params) => deviceReady(params, fake ? languageModel :
        (globalThis as { LanguageModel?: DeviceAvailability }).LanguageModel),
      waitingMessage: () => t('wait.sign_in'),
    }), source, kv: kvOf(app), owner: () => app.store, signal: app.signal, deviceId: app.state.prefs.device_id,
    ask: (d) => askUp(d), isCloudOn: () => !switching && !deleting && cloudOpen() && app.state.online,
    personalValues: () => storedPersonalValues(app.store),
    hasStandingYes: (feature) => app.state.consent.text_features.includes(feature),
    handlers: jobHandlers(), onFinished: mirrorJob, onRecord: logReject,
    refreshAuth: app.fb ? () => app.fb!.kit.refreshAuth() : undefined, ...(languageModel !== undefined || fake ? { languageModel } : {}),
  });
  await app.hybrid.preview.load();
  app.hybrid.gate.subscribe((g) => set({ gate: g }));
  void refreshModelGate();
  app.hybrid.jobs.subscribe(() => { refreshWaiting(); });

  const deletion = await app.boot.get('deletion');
  if (deletion) {
    const { resumeDeletion } = await import('./account');
    if (await resumeDeletion().catch(() => false)) return;
    if (typeof history !== 'undefined') history.replaceState(null, '', '#/more?sheet=delete');
  }
  app.signal.subscribe((on) => {
    set({ online: on });
    if (on) { void fetchConfig(); void kickSync(); void app.hybrid.queue.tick(); }
  });
  set({ online: app.signal.online(), ready: true });
  void fetchConfig();
  // Direct test links open shell screens with a saved workspace for the layout checks.
  const shellRoute = /^#\/(home|more|model|up|ledger|about|conflicts)(\?|$)/.test(location.hash);
  if (TEST_BUILD && fake && (params.get('seed') === 'workspace' || shellRoute) && !app.repo.snap().workspace) {
    const stamp = nowIso();
    const workspace = { ...workspaceSample, id: crypto.randomUUID(), schema_version: 1, name: t('test.workspace'), revision: 1, created_at: stamp, updated_at: stamp };
    await app.store.put('records', workspacePath(workspace.id), workspace);
    await app.repo.load();
    await savePrefs({ tour_done: true });
  }
  if (TEST_BUILD && fake && params.get('consent') === 'yes') await saveConsent({ cloud_help_on: true, adult: 'yes', current_country: 'CA' });
  if (!deletion && app.state.consent.sync_on && app.state.snap.workspace && !fake) void kickSync();
  app.hybrid.queue.start();
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') app.hybrid.queue.stop(); else app.hybrid.queue.start(); });
  await refreshWaiting();
}

/** A KeyValueStore over the owner store's `work` table, for the kit's preview, ledger and jobs. Follows owner changes. */
export function kvOf(a: typeof app): KeyValueStore {
  return {
    get: (k) => a.store.get('work', k) as never,
    set: (k, v) => a.store.put('work', k, v),
    delete: (k) => a.store.del('work', k),
    keys: async () => (await a.store.all('work')).map((r) => r.key),
  };
}

let fetching = false;
async function fetchConfig() {
  if (fetching || !app.signal.online()) return;
  fetching = true;
  try {
    await app.hybrid.config.fetch();
    set({ freshFetch: true });
    void reviewPendingSeconds().catch(() => undefined);
  } catch { /* failure leaves device and manual paths usable (16.A2) */ }
  finally { fetching = false; }
}

export function runModelCheck(mode: 'ONLY_ON_DEVICE' | 'ONLY_IN_CLOUD' = 'ONLY_ON_DEVICE') {
  return app.hybrid.router.run<string>('model_test', { prompt: t('gate.test_prompt') }, { mode, consentGiven: true });
}

export function toast(text: string, action?: string, onAction?: () => void) { set({ toast: { text, action, onAction } }); }

/** Runs a write and turns a disk failure into the storage error line (R30). */
export async function guarded<T>(fn: () => Promise<T>): Promise<T | undefined> {
  try {
    const r = await fn();
    if (app.state.storageError) set({ storageError: false });
    return r;
  } catch (e) {
    const name = (e as { name?: string; message?: string }).name ?? '';
    if (/Quota/i.test(name) || /Quota/i.test(String((e as Error).message))) set({ storageError: true });
    else toast((await import('../ui/parts')).t('err.save'));
    return undefined;
  }
}

export { createMemoryRemote };
