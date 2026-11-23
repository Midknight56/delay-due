import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc, updateDoc, writeBatch, type Firestore } from 'firebase/firestore';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import payloads from '../../shared/fixtures/sync-payloads/web.json';

const uid = 'walker';
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
const workspace = payloads.writes.find((write) => write.kind === 'workspace')!;
const job = payloads.writes.find((write) => write.kind === 'job')!;
let env: RulesTestEnvironment;

beforeAll(async () => {
  const rules = readFileSync(process.env.RULES_FILE ?? new URL('../../firebase/firestore.rules', import.meta.url), 'utf8');
  env = await initializeTestEnvironment({
    projectId: 'demo-delay-due',
    firestore: { rules, host, port: Number(port) },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

const database = (user: string) => env.authenticatedContext(user).firestore() as unknown as Firestore;
const ref = (db: Firestore, path: string) => doc(db, path.replace('{uid}', uid));

describe('workspace job sync', () => {
  it('creates the workspace and job in one batch, updates them, then removes both', async () => {
    const db = database(uid);
    const root = ref(db, workspace.path);
    const child = ref(db, job.path);
    const batch = writeBatch(db);
    batch.set(root, workspace.data);
    batch.set(child, job.data);
    await assertSucceeds(batch.commit());

    await assertSucceeds(updateDoc(root, { name: 'New name', revision: 2 }));
    await assertSucceeds(updateDoc(child, { state: 'running', attempts: 1 }));
    expect((await getDoc(root)).data()?.name).toBe('New name');
    expect((await getDoc(child)).data()?.state).toBe('running');
    await assertSucceeds(deleteDoc(child));
    await assertSucceeds(deleteDoc(root));
    expect((await getDoc(root)).exists()).toBe(false);
    expect((await getDoc(child)).exists()).toBe(false);
  });

  it('refuses a job with no workspace and denies strangers access to jobs', async () => {
    const db = database(uid);
    const child = ref(db, job.path);
    await assertFails(setDoc(child, job.data));
    await setDoc(ref(db, workspace.path), workspace.data);
    await setDoc(child, job.data);
    await assertFails(updateDoc(child, { device_id: '00000000-0000-4000-8000-000000000099' }));
    await assertFails(updateDoc(child, { state: 'unknown' }));

    const other = ref(database('stranger'), job.path);
    await assertFails(getDoc(other));
    await assertFails(updateDoc(other, { state: 'running' }));
    await assertFails(deleteDoc(other));
  });
});
