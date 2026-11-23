import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import * as firestore from 'firebase/firestore';
import { replaySyncPayloads, refusals, type FirestoreFns, type SyncPayloads } from '../../web/kit/testing';

const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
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

function readPayloads(platform: SyncPayloads['platform']): SyncPayloads {
  return JSON.parse(readFileSync(new URL(`../../shared/fixtures/sync-payloads/${platform}.json`, import.meta.url), 'utf8'));
}

function replay(payloads: SyncPayloads) {
  const uid = `${payloads.platform}-user`;
  const db = env.authenticatedContext(uid).firestore();
  return replaySyncPayloads(payloads, { db, uid, fs: firestore as unknown as FirestoreFns });
}

describe('saved sync payloads', () => {
  it.each(['web', 'android', 'ios'] as const)('accepts every %s write', async (platform) => {
    const payloads = readPayloads(platform);
    expect(payloads.app).toBe('delay-due');
    expect(payloads.platform).toBe(platform);
    const results = await replay(payloads);
    expect(results).toHaveLength(payloads.writes.length);
    expect(refusals(results)).toEqual([]);
  });

  it('refuses database timestamps for workspace fields that use strings', async () => {
    const payloads = readPayloads('android');
    const write = payloads.writes.find((entry) => entry.kind === 'workspace' && entry.op === 'set')!;
    const data = write.data as Record<string, unknown>;
    payloads.writes = [{ ...write, data: { ...data, created_at: { $timestamp: data.created_at } } }];
    const results = await replay(payloads);
    expect(results.map(({ ok }) => ok)).toEqual([false]);
    expect(refusals(results)[0]).toContain('PERMISSION_DENIED');
  });
});
