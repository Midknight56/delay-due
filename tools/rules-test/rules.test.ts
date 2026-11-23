import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, serverTimestamp, setDoc, updateDoc, type Firestore } from 'firebase/firestore';

const id = '00000000-0000-4000-8000-000000000001';
const path = `users/alice/workspaces/${id}`;
const date = '2026-11-17T12:00:00.000Z';
const workspace = { id, schema_version: 1, name: 'Example', revision: 1, created_at: date, updated_at: date };
const rulesFile = process.env.RULES_FILE ?? new URL('../../firebase/firestore.rules', import.meta.url);
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
let env: RulesTestEnvironment;

const signedIn = (uid: string) => env.authenticatedContext(uid).firestore() as unknown as Firestore;

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-delay-due',
    firestore: { rules: readFileSync(rulesFile, 'utf8'), host, port: Number(port) },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

describe('workspace access', () => {
  it('allows the owner to create and read a workspace', async () => {
    const ref = doc(signedIn('alice'), path);
    await assertSucceeds(setDoc(ref, workspace));
    await assertSucceeds(getDoc(ref));
  });

  it('denies a stranger reads, writes, and deletes', async () => {
    await setDoc(doc(signedIn('alice'), path), workspace);
    const ref = doc(signedIn('bob'), path);
    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, { ...workspace, revision: 2 }));
    await assertFails(deleteDoc(ref));
  });

  it('requires the exact fields, the document ID, and a name from 1 to 60 characters', async () => {
    const ref = doc(signedIn('alice'), path);
    await assertFails(setDoc(ref, { ...workspace, extra: true }));
    await assertFails(setDoc(ref, { ...workspace, id: '00000000-0000-4000-8000-000000000002' }));
    await assertFails(setDoc(ref, { ...workspace, name: '' }));
    await assertFails(setDoc(ref, { ...workspace, name: 'a'.repeat(61) }));
    await assertSucceeds(setDoc(ref, { ...workspace, name: 'a'.repeat(60) }));
  });

  it('requires the next revision and keeps the original creation time', async () => {
    const ref = doc(signedIn('alice'), path);
    await setDoc(ref, workspace);
    await assertFails(updateDoc(ref, { name: 'Stale', revision: 1 }));
    await assertFails(updateDoc(ref, { name: 'Skipped', revision: 3 }));
    await assertFails(updateDoc(ref, { created_at: '2026-11-18T12:00:00.000Z', revision: 2 }));
    await assertSucceeds(updateDoc(ref, { name: 'Renamed', revision: 2 }));
  });

  it('rejects signed out access and paths outside the shell records', async () => {
    const owner = signedIn('alice');
    await setDoc(doc(owner, path), workspace);
    const guest = env.unauthenticatedContext().firestore() as unknown as Firestore;
    await assertFails(getDoc(doc(guest, path)));
    await assertFails(setDoc(doc(owner, `${path}/extra/example`), { enabled: true }));
    await assertFails(getDoc(doc(owner, 'other/example')));
  });
});

describe('deletion marker', () => {
  it('uses server time, belongs to the owner, and blocks later writes', async () => {
    const owner = signedIn('alice');
    const ref = doc(owner, path);
    const markerPath = 'users/alice/deletion/marker';
    const marker = doc(owner, markerPath);
    const data = { schema_version: 1, started_at: serverTimestamp() };
    await setDoc(ref, workspace);
    await assertFails(setDoc(doc(signedIn('bob'), markerPath), data));
    await assertFails(setDoc(marker, { ...data, started_at: date }));
    await assertSucceeds(setDoc(marker, data));
    await assertSucceeds(getDoc(marker));
    await assertFails(getDoc(doc(signedIn('bob'), markerPath)));
    await assertFails(setDoc(marker, data));
    await assertFails(deleteDoc(marker));
    await assertFails(updateDoc(ref, { revision: 2 }));
    await assertSucceeds(deleteDoc(ref));
    await assertFails(setDoc(ref, workspace));
  });
});
