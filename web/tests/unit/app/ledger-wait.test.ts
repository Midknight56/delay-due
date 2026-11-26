// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { expect, it } from 'vitest';
import type { Job } from '@kit';
import { app, set, start } from '../../../src/app/core';
import { Ledger } from '../../../src/screens/S22Ledger';

it.each([
  [false, 'none', 'Waiting for signal'],
  [true, 'none', 'Still waiting for sign in.'],
  [true, 'anonymous', 'Waiting for the cloud.'],
] as const)('shows the reason for a waiting job when online is %s and the account is %s', async (online, account, words) => {
  history.replaceState(null, '', '/?fake=1');
  const root = document.createElement('main');
  try {
    await start();
    app.hybrid.queue.stop();
    const now = Date.now();
    const job: Job = {
      id: 'waiting-job', kind: 'f5_cards', feature: 'f5_cards', status: 'waiting',
      attempts: 0, modelIndex: 0, quotaHits: 0, nextTryAt: null, claimedBy: null, claimUntil: null,
      deviceId: app.state.prefs.device_id, payload: null, payloadRef: null, bytes: 0,
      lastError: 'offline', result: null, createdAt: now, updatedAt: now,
    };
    set({ jobs: [job], account });
    if (!online) window.dispatchEvent(new Event('offline'));
    await act(() => render(h(Ledger, {}), root));

    const reason = () => root.querySelector('[data-job="waiting"] .err')?.textContent;
    expect(reason()).toBe(words);
    if (online && account === 'none') {
      await act(() => { window.dispatchEvent(new Event('offline')); });
      expect(reason()).toBe('Waiting for signal');
    }
  } finally {
    await act(() => render(null, root));
    app.hybrid?.queue.stop();
  }
});
