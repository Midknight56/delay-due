// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { app, start } from '../../../src/app/core';
import { readBookingHere } from '../../../src/ai/caseReads';
import { FlightSheet } from '../../../src/screens/S05Flight';

const root = document.createElement('main');
const words = 'This device could not read it. Try again or type it.';

beforeEach(async () => {
  history.replaceState(null, '', '/?fake=1&device=available&seed=workspace');
  await start();
  app.hybrid.queue.stop();
  vi.spyOn(app.hybrid.router, 'runChecked').mockResolvedValue({
    ok: false, tries: 1, reason: 'timeout', failure: 'timeout', source: 'device',
  });
});

afterEach(async () => {
  await act(() => render(null, root));
  app.hybrid?.queue.stop();
  vi.restoreAllMocks();
});

it('keeps the booking timeout distinct from an empty answer', async () => {
  await expect(readBookingHere('Flight ZZ123')).resolves.toBe('timeout');
});

it('shows the timeout and leaves the booking fields ready to type', async () => {
  const record = await app.repo.createCase(app.repo.snap().workspace!.id);
  const saved = await app.repo.updateCase(record.id, (current) => ({ ...current, flight_no: 'ZZ123' }));
  const click = async (label: string) => {
    const button = [...root.querySelectorAll('button')].find((node) => node.textContent === label);
    expect(button).toBeDefined();
    await act(async () => {
      button!.click();
      await new Promise((resolve) => setTimeout(resolve, 0));
    });
  };
  await act(() => render(h(FlightSheet, { record: saved!, close: () => {} }), root));
  await click('Paste booking');
  const paste = root.querySelector<HTMLTextAreaElement>('#booking-paste')!;
  await act(() => {
    paste.value = 'Flight ZZ456';
    paste.dispatchEvent(new Event('input', { bubbles: true }));
  });
  await click('Read paste');

  const number = root.querySelector<HTMLInputElement>('#flight-number')!;
  expect(root.querySelector('[role="alert"]')?.textContent).toBe(words);
  expect(number.value).toBe('ZZ123');
  expect(number.disabled).toBe(false);
  expect(root.querySelector<HTMLButtonElement>('button[type="submit"]')?.disabled).toBe(false);
});
