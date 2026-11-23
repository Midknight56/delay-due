import { test, expect } from '@playwright/test';

test('the phone keeps space for the tab bar while an input hides it', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'only the phone has a bottom tab bar');
  await page.goto('/?fake=1&seed=workspace#/more');
  const tabs = page.locator('.tabbar');
  await expect(tabs).toBeVisible();
  const main = page.locator('main');
  const padding = () => main.evaluate((el) => parseFloat(getComputedStyle(el).paddingBottom));
  const normal = await padding();
  expect(normal).toBeGreaterThanOrEqual((await tabs.boundingBox())!.height);
  await page.getByRole('button', { name: 'Delete my data' }).click();
  const dialog = page.getByRole('dialog');
  await dialog.getByRole('button', { name: 'Next' }).click();
  await dialog.getByRole('textbox').focus();
  await expect(tabs).toBeHidden();
  expect(await padding()).toBe(normal);
  await dialog.getByRole('textbox').blur();
  await expect(tabs).toBeVisible();
});
