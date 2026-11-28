import { test, expect } from '@playwright/test';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };

test('the Claim letter preview does not offer Do not ask again', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&consent=yes#/home');
  await expect(page.getByRole('heading', { name: 'Cases', exact: true })).toBeVisible();
  await expect.poll(() => page.evaluate(() => {
    const state = (window as TestWindow).__shell?.state;
    if (!state) return false; // the page has not made its test hook yet
    const { consent, freshFetch } = state;
    return freshFetch && consent.cloud_help_on && consent.adult === 'yes' && consent.current_country === 'CA';
  })).toBe(true);

  const prompt = 'Write a short, polite claim letter. Use only these facts: {"flight_no":"ZZ123"}. Keep the slots {{BOOKING}}.';
  await page.evaluate((prompt) => {
    const { preview } = (window as TestWindow).__shell.hybrid;
    void preview.confirm(preview.describe('f6_letter', 'text', { prompt }, null));
  }, prompt);

  const sheet = page.getByRole('dialog', { name: 'What goes up', exact: true });
  await expect(sheet.locator('[data-preview]')).toBeVisible();
  await expect(sheet.getByText('Claim letter', { exact: true })).toBeVisible();
  await expect(sheet.locator('[data-payload]')).toContainText('Flight number: ZZ123');
  await expect(sheet.getByRole('checkbox', { name: 'Do not ask again for this kind of text', exact: true })).toHaveCount(0);
  await sheet.getByRole('button', { name: 'Not now', exact: true }).click();
  await expect(sheet).toBeHidden();
});
