import { describe, expect, it, vi } from 'vitest';
import { createManualSignal, createMemoryStore } from '@kit';
import { createFakeBackend } from '../../kit/testing';
import { createHybrid } from '../../src/ai/hybrid';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';

async function openCloud(personalValues: () => string[] = () => []) {
  const backend = createFakeBackend();
  backend.answer(/./, [{ text: 'answer' }]);
  const ask = vi.fn(async () => 'send' as const);
  const owner = createMemoryOwnerStore('local/test');
  const options = {
    backend, kv: createMemoryStore(), ask, owner: () => owner, signal: createManualSignal(true), deviceId: 'test',
    source: {
      fetchAndActivate: async () => true,
      getString: (key: string) => key === 'cloud_enabled' ? 'true' : undefined,
      hasFetched: () => true,
    },
    isCloudOn: () => true, hasStandingYes: () => false, handlers: {}, personalValues,
  };
  const hybrid = createHybrid(options);
  await hybrid.config.fetch();
  return { backend, ask, run: (prompt: string, consentGiven: boolean) =>
    hybrid.router.run('model_test', { prompt }, { mode: 'ONLY_IN_CLOUD', consentGiven }) };
}

describe('shell cloud send scan', () => {
  it.each([false, true])('blocks a booking code before the cloud call (existing consent: %s)', async (consentGiven) => {
    const { run, backend, ask } = await openCloud();
    await expect.soft(run('Booking qx7k2m', consentGiven)).rejects.toMatchObject({ kind: 'forbidden_mode' });
    expect.soft(backend.calls).toHaveLength(0);
    expect(ask).not.toHaveBeenCalled();
  });

  it('sends an allowed flight number', async () => {
    const { run, backend } = await openCloud();
    await run('Flight ac1234', true);
    expect(backend.calls).toHaveLength(1);
  });

  it('reads values added after the shell starts', async () => {
    const values: string[] = [];
    const { run, backend } = await openCloud(() => values);
    values.push('Dana Reyes');
    await expect.soft(run('Owner Dana-Reyes', true)).rejects.toMatchObject({ kind: 'forbidden_mode' });
    expect(backend.calls).toHaveLength(0);
  });
});
