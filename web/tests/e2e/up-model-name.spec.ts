// What goes up names the model the letter goes to: the app describes the claim letter through the router, which takes
// the first model of its cloud list, so the Model row is never empty.
import { expect, test } from '@playwright/test';

type TestWindow = Window & { __shell: any };

test('What goes up for the claim letter names its model', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto('/?fake=1&seed=workspace&consent=yes#/home');
  await expect.poll(() => page.evaluate(() => {
    const state = (window as TestWindow).__shell?.state;
    return Boolean(state?.freshFetch && state.consent.cloud_help_on);
  })).toBe(true);
  await page.evaluate(() => {
    const { hybrid } = (window as TestWindow).__shell;
    const detail = hybrid.router.describe('f6_letter', { prompt: 'Write a short claim letter.' }, { mode: 'ONLY_IN_CLOUD' });
    void hybrid.preview.confirm({ ...detail, canRemember: false });
  });
  const sheet = page.getByRole('dialog', { name: 'What goes up', exact: true });
  await expect(sheet.locator('[data-payload]')).toBeVisible();
  const model = await sheet.evaluate((el) => [...el.querySelectorAll('.mono')].map((n) => n.textContent?.trim()).filter(Boolean));
  expect(model.join(' '), 'model name').toMatch(/gemini-/);
});
