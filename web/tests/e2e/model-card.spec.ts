import { test, expect } from '@playwright/test';

test('the unavailable model shows its reason and status', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen).toContainText('No on device model here.');
  await expect(screen.locator('[data-state="model-missing"]')).toBeInViewport();
});

test('the available model can be checked on this device', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=available#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen.locator('[data-state="model-missing"]')).toHaveCount(0);
  await screen.getByRole('button', { name: 'Try it' }).click();
  await expect(screen).toContainText('On this device');
});
