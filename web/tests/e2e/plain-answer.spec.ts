// A phone model answered "1. **Circle**" on the model screen's Try it, and the screen showed the asterisks (Pixel,
// 25 Nov 2026). A model's words are shown as plain text: the marks go, the words stay.
import { expect, test } from '@playwright/test';
import type { app } from '../../src/app/core';

declare global {
  interface Window { __shell: typeof app }
}

test('Try it shows the model answer without markdown marks', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=available#/model');
  await expect(page.getByRole('button', { name: 'Try it' })).toBeVisible();
  await page.evaluate(() => window.__shell.demo!.scripts.push({ match: '', steps: [{ text: '1. **Circle**\n2. *Square*' }] }));
  await page.getByRole('button', { name: 'Try it' }).click();
  const shown = page.locator('[data-try] .pre-line');
  await expect(shown).toBeVisible();
  expect(await shown.textContent()).toBe('1. Circle\n2. Square');
});
