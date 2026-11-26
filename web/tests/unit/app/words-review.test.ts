// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { app, start } from '../../../src/app/core';
import * as reads from '../../../src/ai/caseReads';
import { noticePhotoDigitWords, WordsSheet } from '../../../src/screens/S06Words';

const root = document.createElement('main');
const check = 'Check these words against the photo.';
const warning = 'O and 0 often get mixed up. So do capital I, small l and 1.';
const photoText = 'FLIGHT ZX204\n20:15  ZX204,  04:00';
const field = () => root.querySelector('textarea')!;

beforeEach(async () => {
  history.replaceState(null, '', '/?fake=1&device=available&seed=workspace');
  await start();
  app.hybrid.queue.stop();
  vi.stubGlobal('FileReader', class {
    result = 'data:image/png;base64,AA==';
    onload?: () => void;
    readAsDataURL() { this.onload?.(); }
  });
  const record = await app.repo.createCase(app.repo.snap().workspace!.id);
  await act(() => render(h(WordsSheet, { record, showVerdict: vi.fn() }), root));
});

afterEach(async () => {
  await act(() => render(null, root));
  app.hybrid.queue.stop();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

async function photo(text: string | null) {
  const read = vi.spyOn(reads, 'readPhoto').mockResolvedValueOnce(text);
  const calls = read.mock.calls.length;
  const picker = root.querySelector('input[type=file]')!;
  Object.defineProperty(picker, 'files', { configurable: true, value: [new File(['photo'], 'notice.png', { type: 'image/png' })] });
  await act(async () => {
    picker.dispatchEvent(new Event('change', { bubbles: true }));
    await vi.waitFor(() => expect(read).toHaveBeenCalledTimes(calls + 1));
  });
  await vi.waitFor(() => expect(field().disabled).toBe(false));
}

async function edit(value: string, inputType = 'insertText') {
  await act(() => {
    field().value = value;
    field().dispatchEvent(new InputEvent('input', { bubbles: true, inputType }));
  });
}

async function click(label: string) {
  const button = [...root.querySelectorAll('button')].find(node => node.textContent === label)!;
  await act(async () => { button.click(); });
}

it('keeps a right quote inside a digit word and never returns mojibake', () => {
  const words = noticePhotoDigitWords("L\u20198x");
  expect(words).toEqual(["L\u20198x"]);
  expect(words.join('')).not.toMatch(/[\u00e2\u20ac\u2122]/u);
});

it('shows unique digit words in photo order and keeps them while the text is corrected', async () => {
  await photo(photoText);
  expect(field().value).toBe(photoText);
  expect(root.textContent).toContain(check);
  expect(root.textContent).toContain(warning);
  expect(root.textContent).toContain('Words with digits: ZX204, 20:15, 04:00');
  await edit('Flight ZX2O4');
  expect(root.textContent).toContain('Words with digits: ZX204, 20:15, 04:00');
  await edit('');
  await edit('Typed ZX987');
  expect(root.textContent).not.toContain(check);
});

it('keeps money and grouped numbers whole in the photo check', async () => {
  await photo('$1,250.00 1,250 4, 5 Total 12.');
  expect(root.textContent).toContain('Words with digits: $1,250.00, 1,250, 4, 5, 12');
});

it('shows the check without a digit list and clears it when pasted over', async () => {
  await photo('Flight delayed');
  expect(root.textContent).toContain(check);
  expect(root.textContent).not.toContain('Words with digits:');
  await edit('Pasted ZX987', 'insertFromPaste');
  expect(root.textContent).not.toContain(check);
  await photo(photoText);
  vi.spyOn(navigator.clipboard, 'readText').mockResolvedValue('Pasted ZX321');
  await click('Paste');
  expect(field().value).toBe('Pasted ZX321');
  expect(root.textContent).not.toContain(check);
});

it('keeps earlier text and its check when another photo yields nothing', async () => {
  await edit('Typed ZX987');
  await photo(null);
  expect(field().value).toBe('Typed ZX987');
  expect(root.textContent).not.toContain(check);
  await photo(photoText);
  await photo(null);
  expect(field().value).toBe(photoText);
  expect(root.textContent).toContain(check);
});

it('keeps the check on a failed save and clears it on confirmation', async () => {
  await photo(photoText);
  vi.spyOn(reads, 'confirmNotice').mockResolvedValueOnce(false).mockResolvedValueOnce(true);
  await click('Confirm and read');
  expect(root.textContent).toContain(check);
  await click('Confirm and read');
  expect(root.textContent).not.toContain(check);
});
