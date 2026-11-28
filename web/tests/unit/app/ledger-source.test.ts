// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { expect, it, vi } from 'vitest';
import { app, start } from '../../../src/app/core';
import { Ledger } from '../../../src/screens/S22Ledger';

const note = 'Source not reported. An answer with no reported source counts in none of the columns.';
const prompt = 'Crew scheduling error';
const text = JSON.stringify({ class: 'control', quote: prompt });

it.each([
  ['hides the note when every answer has a source', true],
  ['shows the note when one answer has no source', false],
] as const)('%s', async (_, allSourced) => {
  history.replaceState(null, '', '/?fake=1&device=available');
  const root = document.createElement('main');
  try {
    await start();
    app.hybrid.queue.stop();
    app.demo!.scripts.unshift({ match: prompt, steps: [{ text, source: 'device' }] });
    const read = () => app.hybrid.router.runChecked('notice_reason', { prompt }, { opts: { mode: 'ONLY_ON_DEVICE' } });
    expect(await read()).toMatchObject({ ok: true, source: 'device', sourceReported: true });
    if (!allSourced) {
      app.demo!.scripts.unshift({ match: prompt, steps: [{ text, sourceReported: false }] });
      expect(await read()).toMatchObject({ ok: true, sourceReported: false });
    }

    await act(() => render(h(Ledger, {}), root));
    const row = [...root.querySelectorAll('[data-ledger] tbody tr')]
      .find((entry) => entry.querySelector('th')?.textContent === 'Notice reason');
    await vi.waitFor(() => expect(row?.querySelector('td')?.textContent).toBe('1'));
    expect(root.textContent!.includes(note)).toBe(!allSourced);
  } finally {
    await act(() => render(null, root));
    app.hybrid?.queue.stop();
  }
});
