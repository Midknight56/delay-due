import { expect, test } from '@playwright/test';

test('each choice says what it does to this device\'s workspace, with counts and dates, at 320 px', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 720 });
  await page.goto('/?fake=1&seed=workspace&link=collision#/more');
  const more = page.locator('[data-screen="S19"]');
  await expect(more).toBeVisible();
  await more.getByRole('button', { name: 'Account', exact: true }).click();
  await page.getByRole('button', { name: 'Link Google' }).click();
  const card = page.locator('[data-collision]');
  await expect(card).toBeVisible();
  await expect(card.getByText('Account in use', { exact: true })).toBeVisible();
  await expect(card.locator('[data-side="device"]')).toContainText('Example workspace');
  await expect(card.locator('[data-side="account"]')).toContainText('Account workspace');
  await expect(card.getByText('This device\'s workspace is saved in Older workspaces. Then the account workspace opens.')).toBeVisible();
  await expect(card.getByText('Nothing changes. This device keeps its own workspace.')).toBeVisible();
  // Both rows give a count and a last saved date.
  await expect(card.locator('[data-side="device"]')).toContainText(/\d+ records?, saved /);
  await expect(card.locator('[data-side="account"]')).toContainText('1 record, saved ');
  const fit = await card.evaluate((el) => ({ sw: el.scrollWidth, cw: el.clientWidth, right: el.getBoundingClientRect().right }));
  expect(fit.sw, 'nothing in the card runs wider than the card').toBeLessThanOrEqual(fit.cw);
  expect(fit.right, 'the card stays inside the 320 px screen').toBeLessThanOrEqual(320);
});
