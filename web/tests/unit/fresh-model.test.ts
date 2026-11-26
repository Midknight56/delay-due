// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterEach, expect, it, vi } from 'vitest';
import type { CaseRecord } from '../../src/data/cases';
import { FlightSheet } from '../../src/screens/S05Flight';
import { WordsSheet } from '../../src/screens/S06Words';

const state = vi.hoisted(() => ({ fake: true, gate: { kind: 'downloadable', reason: undefined as undefined | 'check_failed' } }));
const check = vi.hoisted(() => vi.fn(async () => ({ kind: 'unavailable' })));
vi.mock('../../src/app/core', () => ({ app: { state, hybrid: { gate: { check } } }, useApp: () => state }));
vi.mock('../../src/ai/caseReads', () => ({ confirmNotice: vi.fn(), readPhoto: vi.fn() }));

const root = document.createElement('div');
afterEach(() => { render(null, root); state.gate.reason = undefined; });

it.each([
  ['downloadable', 'Get the model'],
  ['downloading', 'Getting the model'],
  ['unavailable', 'Type or paste the words'],
  ['no_api', 'Type or paste the words'],
  ['error', 'The on device model did not start.'],
  ['check_failed', 'Could not check the model. Try again.'],
])('shows the %s model state when Photo is pressed', async (kind, words) => {
  state.gate.kind = kind === 'check_failed' ? 'error' : kind!;
  state.gate.reason = kind === 'check_failed' ? kind : undefined;
  await act(() => render(h(WordsSheet, { record: { notice_text: '' } as CaseRecord, showVerdict: vi.fn() }), root));
  await act(() => [...root.querySelectorAll('button')].find((button) => button.textContent === 'Photo')!.click());
  expect(root.textContent).toContain(words);
});

it('offers the model before opening a booking paste', async () => {
  state.gate.kind = 'downloadable';
  await act(() => render(h(FlightSheet, { record: {} as CaseRecord, close: vi.fn() }), root));
  await act(() => [...root.querySelectorAll('button')].find((button) => button.textContent === 'Paste booking')!.click());
  expect(root.textContent).toContain('Get the model');
  expect(root.querySelector('#booking-paste')).toBeNull();
});

it('explains when the browser model cannot read images', async () => {
  state.gate.kind = 'available';
  await act(() => render(h(WordsSheet, { record: { notice_text: '' } as CaseRecord, showVerdict: vi.fn() }), root));
  await act(() => [...root.querySelectorAll('button')].find((button) => button.textContent === 'Photo')!.click());
  expect(check).toHaveBeenCalledWith(['text', 'image'], expect.any(AbortSignal));
  expect(root.textContent).toContain('Type or paste the words');
});
