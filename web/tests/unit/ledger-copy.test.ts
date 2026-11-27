import { expect, it } from 'vitest';
import type { Job } from '@kit';
import { ledgerText } from '../../src/screens/S22Ledger';

it('copies words for a job error and an older feature', () => {
  const job: Job = {
    id: 'old-job', kind: 'old_feature', feature: 'old_feature', status: 'waiting_quota',
    attempts: 1, modelIndex: 0, quotaHits: 1, nextTryAt: 1, claimedBy: null,
    claimUntil: null, deviceId: 'this-device', payload: null, payloadRef: null,
    bytes: 0, lastError: 'rate_limited', result: null, createdAt: 1, updatedAt: 1,
  };
  const copy = ledgerText({}, [job], true, true);
  expect(copy).not.toMatch(/old_feature|rate_limited/);
  expect(copy).toContain('Other request');
  expect(copy).toContain('Waiting for the cloud.');
});
