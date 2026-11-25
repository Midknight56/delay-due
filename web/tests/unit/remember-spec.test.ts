import { describe, expect, it, vi } from 'vitest';
import { createManualSignal, createMemoryStore } from '@kit';
import { createFakeBackend } from '../../kit/testing';
import { createHybrid } from '../../src/ai/hybrid';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';

// The build spec names no "do not ask again" for any feature, and F4 (second reader) is queued: a standing yes would
// let a queued job send without the sheet. So every feature asks each time.
describe('What goes up offers no standing yes', () => {
  it.each(['notice_reason', 'second_reader', 'f5_cards', 'f6_letter', 'model_test'])('%s asks each time', (feature) => {
    const owner = createMemoryOwnerStore('local/test');
    const hybrid = createHybrid({
      backend: createFakeBackend(), kv: createMemoryStore(), ask: vi.fn(async () => 'send' as const), owner: () => owner,
      signal: createManualSignal(true), deviceId: 'test',
      source: { fetchAndActivate: async () => true, getString: () => undefined, hasFetched: () => true },
      isCloudOn: () => true, hasStandingYes: () => false, handlers: {}, personalValues: () => [],
    });
    expect(hybrid.preview.canRemember(feature)).toBe(false);
  });
});
