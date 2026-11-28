// Wires the kit for this app: config with in app defaults, schema guard, router, gate, preview, ledger, queue.
import {
  createKitConfig, createRouter, createWebGate, createPreview, createLedger, createKvLedgerStore,
  createCloudQueue, createMemoryJobStore, exponentialBackoff, nextHourTop, type AiBackend, type KeyValueStore,
  type PayloadDescription, type PreviewDecision, type RemoteSource, type SignalWatcher, type Job, type JobStore, type JobHandler,
  type QueuePolicy, type Router, type ModelGate, type Preview, type Ledger, type LedgerRow, type CloudQueue, type KitConfig,
  type CallInput, type RunOptions, type RunCheckedOptions, type RunResult, type LedgerEntry,
} from '@kit';
import { features, modelTest } from './features';
import type { OwnerStore } from '../data/ownerStore';
import allow from '@shared/tables/model-allowlist.json';
import personalCodes from '@shared/tables/personal_codes.json';
import template from '../../../firebase/remoteconfig.template.json';
import { schemaGuard } from '../data/schemas';

/** In app defaults: the template's default values, with cloud_enabled false (16.A2: compiled defaults never open the cloud). */
export function defaults(): Record<string, string | number | boolean> {
  const d: Record<string, string | number | boolean> = {};
  for (const [k, v] of Object.entries((template as { parameters: Record<string, { defaultValue: { value: string } }> }).parameters)) d[k] = v.defaultValue.value;
  d.cloud_enabled = 'false';
  d.cloud_allowed_countries = '[]';
  return d;
}


/** 5a numbers for the queue. */
export function queuePolicy(minGapMs: number): QueuePolicy {
  return {
    backoffMs: (attempt, failure) => (failure === 'rate_limited' ? Math.min(15000 * 2 ** (attempt - 1), 900000) : exponentialBackoff(2000, 8000)(attempt)),
    jitterMs: 5000,
    stepDownAfter: 2,
    onListSpent: 'wait_quota',
    quotaRetryAt: (now, _w, retryAfterMs) => (retryAfterMs != null ? now + retryAfterMs : nextHourTop(now)),
    maxAttempts: 20,
    minGapMs,
    leaseMs: 180000,
    // R10: a run that lapsed with no saved answer may have reached the cloud; it waits for Try now, never resent by itself.
    onLapse: 'hold',
    busyRetriesMs: [2000, 4000, 8000],
  };
}

/** Kit jobs kept in the owner store (the authoritative local record, 16.A3). */
export function createKvJobStore(owner: () => OwnerStore): JobStore {
  const subscribers = new Set<(jobs: Job[]) => void>();
  const key = (id: string) => 'job:' + id;
  const list = async () => {
    const rows = await owner().all<Job>('work');
    return rows.filter((row) => row.key.startsWith('job:')).map((row) => row.value).sort((a, b) => a.createdAt - b.createdAt);
  };
  const emit = async () => {
    const jobs = await list();
    for (const subscriber of subscribers) subscriber(jobs);
  };
  const reads = {
    get: (id: string) => owner().get<Job>('work', key(id)),
    list,
    subscribe(cb: (jobs: Job[]) => void) {
      subscribers.add(cb);
      void list().then(cb);
      return () => subscribers.delete(cb);
    },
    async clearLocal() {
      await owner().tx(['work'], async (tx) => {
        for (const k of await tx.keys('work')) if (k.startsWith('job:')) tx.del('work', k);
      });
      await emit();
    },
  } satisfies Partial<JobStore>;

  // Run the kit state changes against one saved job inside the owner transaction.
  // This keeps the same lease rules in memory and on disk, including across tabs.
  return new Proxy({ ...createMemoryJobStore(), ...reads }, {
    get(base, op: keyof JobStore) {
      if (op in reads) return base[op];
      if (typeof base[op] !== 'function') return base[op];
      return async (first: Job | string, ...args: unknown[]) => {
        const id = typeof first === 'string' ? first : first.id;
        const result = await owner().tx(['work'], async (tx) => {
          const job = createMemoryJobStore();
          const previous = await tx.get<Job>('work', key(id));
          if (previous) await job.add(previous);
          const value = await Reflect.apply(job[op]!, job, [first, ...args]);
          const updated = await job.get(id);
          if (updated && updated !== previous) tx.put('work', key(id), updated);
          return value;
        });
        await emit();
        return result;
      };
    },
  });
}

type AnswerLedgerRow = LedgerRow & { sourceReported?: false };
type AnswerLedgerEntry = LedgerEntry & { sourceReported?: false };

function isUnsourcedAnswer(row: AnswerLedgerEntry): boolean {
  return row.ok && row.sourceReported === false;
}

export interface Hybrid {
  config: KitConfig;
  router: Router;
  gate: ModelGate;
  preview: Preview;
  ledger: Ledger & {
    summary(jobs?: Job[]): Promise<{ counts: Awaited<ReturnType<Ledger['counts']>>; hasUnsourcedAnswer: boolean }>;
  };
  queue: CloudQueue;
  jobs: JobStore;
  guard: typeof schemaGuard;
  log: string[];
}

export function createHybrid(o: {
  backend: AiBackend;
  source?: RemoteSource;
  kv: KeyValueStore;
  owner: () => OwnerStore;
  signal: SignalWatcher;
  deviceId: string;
  ask: (d: PayloadDescription) => Promise<PreviewDecision>;
  personalValues?: () => readonly string[] | Promise<readonly string[]>;
  isCloudOn: () => boolean;
  /** A yes saved for this feature that lets a queued job send with no Send of its own (spec 16.A2). */
  hasStandingYes: (feature: string) => boolean;
  handlers: Record<string, JobHandler>;
  onFinished?: (job: Job) => void | Promise<void>;
  /** Each ledger row the router writes (check_reject). */
  onRecord?: (row: LedgerRow) => void;
  refreshAuth?: () => Promise<void>;
  languageModel?: unknown;
  now?: () => number;
  /** Dev and test builds: keep the last raw answers and router calls for the device proof receipt (trace.ts). */
  trace?: { backend: (b: AiBackend) => AiBackend; router: (r: Router) => Router };
}): Hybrid {
  const log: string[] = [];
  const config = createKitConfig({ defaults: defaults(), allowList: allow as string[], modelListKeys: ['cloud_models_light', 'cloud_models_heavy'], source: o.source, log: (l) => log.push(l) });
  const guard = schemaGuard;
  const preview = createPreview({
    store: o.kv, ask: o.ask, account: () => o.owner().ownerKey,
    // The build spec names no "do not ask again" for any feature, and F4 (second reader) is queued: every feature asks
    // each time, so a saved yes can never send a queued job without the sheet.
    canRemember: () => false,
    personalCodes, personalValues: o.personalValues,
  });
  const store = createKvLedgerStore(o.kv);
  const kitLedger = createLedger({ store, now: o.now });
  const record = async (row: AnswerLedgerRow) => {
    const entry = await kitLedger.record(row);
    o.onRecord?.(row);
    return entry;
  };
  const summary: Hybrid['ledger']['summary'] = async (jobs) => {
    const rows = await store.list();
    const counted = createLedger({ store: { ...store, list: async () => rows.filter((row) => !isUnsourcedAnswer(row)) } });
    return { counts: await counted.counts(jobs), hasUnsourcedAnswer: rows.some(isUnsourcedAnswer) };
  };
  const ledger: Hybrid['ledger'] = { ...kitLedger, record, summary, counts: async (jobs) => (await summary(jobs)).counts };
  let router: Router;
  const gate = createWebGate({
    expectedInputs: ['text'],
    init: (cb) => router.initializeDeviceModel(cb),
    ...('languageModel' in o ? { languageModel: o.languageModel as never } : {}),
  });
  const backend = o.trace ? o.trace.backend(o.backend) : o.backend;
  // The kit's success row drops sourceReported. Record successes from the returned answer instead.
  const base = createRouter({
    backend, config, gate, features: [...features, modelTest], guard, preview,
    ledger: { ...ledger, record: (row) => row.ok ? Promise.resolve({ ...row, id: '', at: row.at ?? 0 }) : record(row) },
    signal: o.signal, now: o.now,
  });
  const recordAnswer = (feature: string, result: RunResult) => record({
    feature, source: result.source, ok: true, modelName: result.modelName, ms: result.ms, bytesUp: result.bytesUp,
    ...(result.sourceReported === false ? { sourceReported: false } : {}),
  });
  const withAnswerLedger: Router = {
    ...base,
    async run<T>(feature: string, input: CallInput, opts?: RunOptions) {
      const result = await base.run<T>(feature, input, opts);
      await recordAnswer(feature, result);
      return result;
    },
    async runChecked<T>(feature: string, input: CallInput, opts?: RunCheckedOptions<T>) {
      const result = await base.runChecked<T>(feature, input, opts);
      if (result.ok) await recordAnswer(feature, result);
      return result;
    },
  };
  router = o.trace ? o.trace.router(withAnswerLedger) : withAnswerLedger;
  const jobs = createKvJobStore(o.owner);
  const queue = createCloudQueue({
    store: jobs, payloads: o.kv, deviceId: o.deviceId, policy: queuePolicy(Number(config.number('queue_min_gap_ms')) || 4000),
    handlers: o.handlers, signal: o.signal, isCloudOn: o.isCloudOn, hasStandingYes: o.hasStandingYes,
    modelCount: (feature) => config.modelList(features.find((f) => f.id === feature)?.modelListKey ?? 'cloud_models_light').length,
    refreshAuth: o.refreshAuth, onFinished: o.onFinished, now: o.now,
  });
  return { config, router, gate, preview, ledger, queue, jobs, guard, log };
}
