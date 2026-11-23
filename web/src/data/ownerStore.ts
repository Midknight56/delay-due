// The owner keyed device store (16.A4). One store per owner: `local/<install id>` before sign in, then
// `accounts/<uid>`. Every table lives in one IndexedDB database, so a record and its journal row commit together.

export const TABLES = ['records', 'changes', 'blobs', 'private', 'work', 'ledger', 'meta'] as const;
export type Table = (typeof TABLES)[number];

export interface Tx {
  get<T = unknown>(table: Table, key: string): Promise<T | undefined>;
  keys(table: Table): Promise<string[]>;
  put(table: Table, key: string, value: unknown): void;
  del(table: Table, key: string): void;
}

export interface OwnerStore {
  readonly ownerKey: string;
  get<T = unknown>(table: Table, key: string): Promise<T | undefined>;
  all<T = unknown>(table: Table): Promise<Array<{ key: string; value: T }>>;
  put(table: Table, key: string, value: unknown): Promise<void>;
  del(table: Table, key: string): Promise<void>;
  /** One atomic transaction over the named tables. A throw inside rolls every write back. */
  tx<R>(tables: Table[], fn: (t: Tx) => Promise<R> | R): Promise<R>;
  clear(): Promise<void>;
  close(): void;
}

/** A store key may hold only these characters, so no path tricks reach a file name (16.A3). */
export function safeKey(k: string): string {
  if (!/^[A-Za-z0-9_:./-]{1,200}$/.test(k) || k.includes('..') || k.startsWith('/')) throw new Error(`store: bad key "${k}"`);
  return k;
}

export function dbName(ownerKey: string): string {
  return `delay-due-${ownerKey.replace(/[^A-Za-z0-9_-]/g, '_')}`;
}

export function createMemoryOwnerStore(ownerKey: string, opts: { failWrites?: () => boolean } = {}): OwnerStore {
  const data = new Map<Table, Map<string, unknown>>(TABLES.map((t) => [t, new Map()]));
  const clone = <T>(v: T): T => (v === undefined ? v : structuredClone(v));
  const check = () => {
    if (opts.failWrites?.()) throw new Error('QuotaExceededError');
  };
  let pending: Promise<unknown> = Promise.resolve();
  return {
    ownerKey,
    async get(t, k) { return clone(data.get(t)!.get(k)) as never; },
    async all(t) { return [...data.get(t)!.entries()].map(([key, value]) => ({ key, value: clone(value) as never })); },
    async put(t, k, v) { check(); data.get(t)!.set(safeKey(k), clone(v)); },
    async del(t, k) { check(); data.get(t)!.delete(k); },
    tx(tables, fn) {
      const run = async () => {
        const writes: Array<[Table, string, unknown, boolean]> = [];
        const r = await fn({
          get: async (t, k) => {
            for (let i = writes.length - 1; i >= 0; i--) if (writes[i][0] === t && writes[i][1] === k) return (writes[i][3] ? undefined : clone(writes[i][2])) as never;
            return clone(data.get(t)!.get(k)) as never;
          },
          keys: async (t) => {
            const keys = new Set(data.get(t)!.keys());
            for (const [table, key, , removed] of writes) if (table === t) removed ? keys.delete(key) : keys.add(key);
            return [...keys];
          },
          put: (t, k, v) => { if (!tables.includes(t)) throw new Error(`tx: ${t} not in this transaction`); writes.push([t, safeKey(k), clone(v), false]); },
          del: (t, k) => { writes.push([t, k, undefined, true]); },
        });
        check();
        for (const [t, k, v, d] of writes) d ? data.get(t)!.delete(k) : data.get(t)!.set(k, v);
        return r;
      };
      const result = pending.then(run);
      pending = result.catch(() => undefined);
      return result;
    },
    async clear() { for (const m of data.values()) m.clear(); },
    close() {},
  };
}

export function createIdbOwnerStore(ownerKey: string, idb: IDBFactory = globalThis.indexedDB, test = false): OwnerStore {
  let dbp: Promise<IDBDatabase> | null = null;
  const open = () =>
    (dbp ??= new Promise<IDBDatabase>((resolve, reject) => {
      const req = idb.open((test ? 'test-' : '') + dbName(ownerKey), 1);
      req.onupgradeneeded = () => { for (const t of TABLES) if (!req.result.objectStoreNames.contains(t)) req.result.createObjectStore(t); };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    }));
  const done = (tx: IDBTransaction) => new Promise<void>((res, rej) => {
    tx.oncomplete = () => res();
    tx.onerror = () => rej(tx.error);
    tx.onabort = () => rej(tx.error ?? new Error('aborted'));
  });
  const req = <T>(r: IDBRequest<T>) => new Promise<T>((res, rej) => { r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error); });

  return {
    ownerKey,
    async get(t, k) { const db = await open(); return req(db.transaction(t).objectStore(t).get(k)) as never; },
    async all(t) {
      const db = await open();
      const s = db.transaction(t).objectStore(t);
      const [keys, values] = await Promise.all([req(s.getAllKeys()), req(s.getAll())]);
      return keys.map((key, i) => ({ key: String(key), value: values[i] as never }));
    },
    async put(t, k, v) { const db = await open(); const tx = db.transaction(t, 'readwrite'); tx.objectStore(t).put(v, safeKey(k)); await done(tx); },
    async del(t, k) { const db = await open(); const tx = db.transaction(t, 'readwrite'); tx.objectStore(t).delete(k); await done(tx); },
    async tx(tables, fn) {
      // Keep this read/write transaction open during the async journal hash.
      const db = await open();
      const tx = db.transaction(tables, 'readwrite');
      const committed = done(tx);
      void committed.catch(() => undefined);
      const anchor = tx.objectStore(tables[0]!);
      let finish: (() => void) | undefined;
      let queued: Array<() => void> = [];
      const pump = () => {
        anchor.get('').onsuccess = () => {
          const next = queued;
          queued = [];
          for (const run of next) run();
          if (finish) finish(); else pump();
        };
      };
      const read = <T,>(request: () => IDBRequest<T>) => new Promise<T>((resolve, reject) => {
        queued.push(() => {
          try { req(request()).then(resolve, reject); } catch (error) { reject(error); }
        });
        void committed.catch(reject);
      });
      const writes = new Map<Table, Map<string, { value: unknown; deleted: boolean }>>();
      for (const table of tables) writes.set(table, new Map());
      pump();
      try {
        const result = await fn({
          get: (table, key) => {
            const staged = writes.get(table)?.get(key);
            return staged ? Promise.resolve(staged.value as never) : read(() => tx.objectStore(table).get(key));
          },
          keys: async (table) => {
            const keys = new Set((await read(() => tx.objectStore(table).getAllKeys())).map(String));
            for (const [key, row] of writes.get(table)!) row.deleted ? keys.delete(key) : keys.add(key);
            return [...keys];
          },
          put: (table, key, value) => { writes.get(table)!.set(safeKey(key), { value, deleted: false }); },
          del: (table, key) => { writes.get(table)!.set(key, { value: undefined, deleted: true }); },
        });
        finish = () => {
          try {
            for (const [table, rows] of writes) {
              const store = tx.objectStore(table);
              for (const [key, row] of rows) row.deleted ? store.delete(key) : store.put(row.value, key);
            }
          } catch { tx.abort(); }
        };
        await committed;
        return result;
      } catch (error) {
        try { tx.abort(); } catch { /* already ended */ }
        await committed.catch(() => undefined);
        throw error;
      }
    },
    async clear() {
      const db = await open();
      const tx = db.transaction([...TABLES], 'readwrite');
      for (const t of TABLES) tx.objectStore(t).clear();
      await done(tx);
    },
    close() { dbp?.then((d) => d.close()); dbp = null; },
  };
}

/** Deletes an owner's whole database (the last step of Delete my data). */
export function deleteOwnerDb(ownerKey: string, idb: IDBFactory = globalThis.indexedDB, test = false): Promise<void> {
  return new Promise((res, rej) => {
    const r = idb.deleteDatabase((test ? 'test-' : '') + dbName(ownerKey));
    r.onsuccess = () => res();
    r.onerror = () => rej(r.error);
    r.onblocked = () => res();
  });
}
