import { it, expect } from 'vitest';
import { Timestamp, serverTimestamp, increment, doc, setDoc, updateDoc, deleteDoc } from 'firebase/firestore';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { replay } from '../../src/data/journal';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { jobDoc } from '../../src/data/jobDoc';
import { syncPayloadsFile, type FirestoreFns, type SyncOp } from '../../kit/testing';

import { stableIds } from '../../kit/syncPayloads';
import { createCloudQueue, createManualSignal, createMemoryJobStore, createMemoryStore } from '../../kit';
import { queuePolicy } from '../../src/ai/hybrid';
import { withWorkspaceFields } from '../../../shared/fixtures/workspace-fields';
import { webSyncFixture } from './workspace-fixtures';

const fs = { doc, setDoc, updateDoc, deleteDoc, Timestamp, serverTimestamp, increment } as unknown as FirestoreFns;
const UID = 'uid-test';

it('the saved payloads match the workspace create, job and revision update sent to sync', async () => {
  const at = (ms: number) => new Date(Date.UTC(2026, 10, 17, 20, 0, 0, ms)).toISOString();
  const id = '00000000-0000-4000-8000-000000000001';
  const jobId = '00000000-0000-4000-8000-000000000005';
  const deviceId = '00000000-0000-4000-8000-000000000006';
  let time = 1;
  const store = createMemoryOwnerStore('local/payloads');
  const repo = createRepo({ store, now: () => at(time), id: () => id });
  const memory = createMemoryRemote();
  const writes: { kind: string; path: string; op: SyncOp; data?: unknown }[] = [];
  const remote = { ...memory, async apply(path: string, base: string | null, after: Record<string, unknown> | null, hash: string | null) {
    const out = await memory.apply(path, base, after, hash);
    if (out === 'ok') writes.push({ kind: path.includes('/jobs/') ? 'job' : 'workspace', path: 'users/' + UID + '/' + path, op: after ? 'set' : 'delete', ...(after ? { data: after } : {}) });
    return out;
  } };
  const sync = async () => expect(await replay(store, remote, { canSync: () => true })).toMatchObject({ denied: 0, conflicts: 0 });
  await repo.createWorkspace(withWorkspaceFields({ name: 'Example workspace' }));
  const created = Date.UTC(2026, 10, 17, 20, 30);
  const queue = createCloudQueue({
    store: createMemoryJobStore(), payloads: createMemoryStore(), deviceId,
    signal: createManualSignal(false), policy: queuePolicy(4000), handlers: {},
    isCloudOn: () => false, hasStandingYes: () => false, modelCount: () => 1, now: () => created,
  });
  const job = await queue.enqueue('task', 'task', null, { private: true, bytes: 2048 });
  await repo.putJob(jobDoc({ ...job, id: jobId, kind: 'task', feature: 'task', status: 'waiting_quota', attempts: 1, modelIndex: 0, quotaHits: 1, nextTryAt: created + 60_000, deviceId, payload: null, payloadRef: 'work/' + jobId, bytes: 2048, lastError: 'rate_limited', result: null, createdAt: created, updatedAt: created }, jobId, undefined, deviceId, at(4)));
  await sync();
  time = 5;
  await repo.updateWorkspace({ name: 'Example workspace' });
  await sync();
  const fixture = webSyncFixture();
  expect(JSON.parse(syncPayloadsFile(fixture.app, 'web', writes, UID, fs))).toEqual(JSON.parse(stableIds(JSON.stringify(fixture))));
});
