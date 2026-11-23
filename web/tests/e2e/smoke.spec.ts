import { test, expect, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';
import { completeSetup, homeHeading } from './app-setup';

// Every route opens with a saved workspace, with no script error.
const ROUTES = { home: 'S3', more: 'S19', model: 'S20', up: 'S21', ledger: 'S22', about: 'S23', conflicts: 'Conflicts' };

function watch(page: Page) {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(`pageerror: ${e.message}`));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(`console: ${m.text()}`); });
  return errors;
}

test('first open goes to the tour', async ({ page }) => {
  const errors = watch(page);
  await page.goto('/?fake=1');
  await expect(page.locator('[data-screen="S1"]')).toBeVisible();
  expect(errors).toEqual([]);
});

for (const [r, screen] of Object.entries(ROUTES)) {
  test(`route ${r} opens with no error`, async ({ page }) => {
    const errors = watch(page);
    await page.goto(`/?fake=1&seed=workspace#/${r}`);
    await expect(page.locator('main [data-screen=' + JSON.stringify(screen) + ']')).toBeVisible();
    expect(errors).toEqual([]);
  });
}

test('setup saves a named workspace and a reload goes straight home', async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
  const home = page.locator('[data-screen="S3"]');
  const heading = home.getByRole('heading', { name: homeHeading, exact: true });
  const workspace = () => page.evaluate(() => (window as Window & { __shell: typeof app }).__shell.repo.snap().workspace);
  await expect(heading).toBeVisible();
  const saved = await workspace();
  expect(saved?.name.trim()).toBeTruthy();
  await page.goto('/?fake=1&reload=1#/tour');
  await expect(heading).toBeVisible();
  expect(await workspace()).toEqual(saved);
});
