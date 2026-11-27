import { expect, test, type Page } from '@playwright/test';
import { completeSetup } from './app-setup';
import { button, createCase, heading, openCasePart, words } from './judge-steps';

test.use({ channel: 'chrome', actionTimeout: 5000 });

const checking = 'Checking this device.';
const checkFailed = 'Could not check the model. Try again.';

async function stallModel(page: Page, firstAvailable = false) {
  await page.addInitScript((firstAvailable) => {
    let checks = 0;
    Object.defineProperty(globalThis, 'LanguageModel', {
      configurable: true,
      value: {
        availability: () => firstAvailable && checks++ === 0
          ? Promise.resolve('available')
          : new Promise(() => {}),
        create: () => new Promise(() => {}),
      },
    });
  }, firstAvailable);
}

async function finishTour(page: Page) {
  await expect(heading(page, 'Know what the airline owes.')).toBeVisible({ timeout: 7000 });
  await button(page, 'Skip').click();
  await completeSetup(page);
}

test('the first tour card appears within 1500 ms while the model check stalls', async ({ page }) => {
  await stallModel(page);
  const start = performance.now();
  await page.goto('/', { waitUntil: 'commit' });
  await heading(page, 'Know what the airline owes.').waitFor({ timeout: 6000 });
  const elapsed = Math.round(performance.now() - start);
  console.log(`First tour card visible after ${elapsed} ms.`);
  expect(elapsed).toBeLessThanOrEqual(1500);
});

test('Check again shows progress at once and stays disabled until the check ends', async ({ page }) => {
  await stallModel(page);
  await page.goto('/');
  await finishTour(page);
  await button(page, 'More').click();
  await button(page, 'On device model').click();
  await expect(words(page, checkFailed)).toBeVisible();
  const retry = button(page, 'Check again');
  await retry.click();
  await expect(page.getByRole('status').filter({ hasText: checking })).toBeInViewport({ timeout: 1500 });
  await expect(retry).toBeDisabled();
  await expect(words(page, checkFailed)).toBeVisible({ timeout: 6000 });
  await expect(retry).toBeEnabled();
});

test('Paste booking shows progress while it checks the device', async ({ page }) => {
  await stallModel(page, true);
  await page.goto('/');
  await finishTour(page);
  await createCase(page);
  const flight = await openCasePart(page, 'Flight');
  const paste = button(flight, 'Paste booking');
  await paste.click();
  await expect(words(flight, checking)).toBeVisible({ timeout: 1500 });
  await expect(paste).toBeDisabled();
  await expect(words(flight, checkFailed)).toBeVisible({ timeout: 6000 });
  await expect(paste).toBeEnabled();
});

test('the photo reader retry shows progress until the device check ends', async ({ page }) => {
  await stallModel(page);
  await page.goto('/');
  await finishTour(page);
  await createCase(page);
  const notice = await openCasePart(page, "Airline's words");
  await button(notice, 'Photo').click();
  await expect(words(notice, checkFailed)).toBeVisible();
  const retry = button(notice, 'Check again');
  await retry.click();
  await expect(words(notice, checking)).toBeVisible({ timeout: 1500 });
  await expect(retry).toBeDisabled();
  await expect(words(notice, checkFailed)).toBeVisible({ timeout: 6000 });
  await expect(retry).toBeEnabled();
});
