import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';
import {
  activity, button, chooseTariff, close, code, confirmNotice, createCase, enableCloud, enterFlight, field,
  noSync, noticeImage, openCasePart, picture, preview, readableNotice, reason, reasonAnswer, saveFlight, script, setOnline, tariff, words,
} from './judge-steps';

test.use({ actionTimeout: 5000 });

test.beforeEach(async ({ page }) => {
  await page.goto('/?fake=1&device=available#/setup');
  await completeSetup(page);
  await noSync(page);
  await button(page, 'Cases').click();
  await createCase(page);
});

test('missing arrival keeps the verdict pending without reading the notice', async ({ page }, info) => {
  await saveFlight(await enterFlight(page, false));
  await script(page, reason, reasonAnswer);
  const verdict = await confirmNotice(page);
  const missing = words(verdict, 'Add the actual arrival first.');
  await expect(missing).toBeVisible();
  await expect(button(verdict, 'Second reader')).toHaveCount(0);
  expect(await activity(page)).toEqual({ device: 0, cloud: 0, jobs: 0 });
  await picture(page, info, 13, missing);
});

test('blank photo skips the reader and preserves the typed text', async ({ page }, info) => {
  const sheet = await openCasePart(page, "Airline's words");
  await field(sheet, 'Notice text').fill(reason);
  await script(page, 'Copy the visible text in the notice', { text: 'Airport departures' });
  const picker = page.waitForEvent('filechooser');
  await button(sheet, 'Photo').click();
  await (await picker).setFiles(noticeImage);
  await expect(button(sheet, 'Confirm and read')).toBeEnabled();
  await expect(field(sheet, 'Notice text')).toHaveValue(reason);
  const help = words(sheet, 'Type or paste the words');
  await expect(help).toBeVisible();
  expect(await activity(page)).toEqual({ device: 0, cloud: 0, jobs: 0 });
  await picture(page, info, 14, help);
});

test('readable photo offers its words before replacing typed text', async ({ page }) => {
  const sheet = await openCasePart(page, "Airline's words");
  await field(sheet, 'Notice text').fill(reason);
  await script(page, 'Copy the visible text in the notice', { text: 'Flight ZX204' });
  const picker = page.waitForEvent('filechooser');
  await button(sheet, 'Photo').click();
  await (await picker).setFiles(readableNotice);
  const use = button(sheet, 'Use photo words');
  await expect(use).toBeEnabled();
  await expect(field(sheet, 'Notice text')).toHaveValue(reason);
  await use.click();
  await expect(field(sheet, 'Notice text')).toHaveValue('Flight ZX204');
});

test('no signal holds the second reading until approval online', async ({ page, context }, info) => {
  await saveFlight(await enterFlight(page));
  await script(page, reason, reasonAnswer);
  await close(await confirmNotice(page));
  await enableCloud(page);
  await button(page, 'Cases').click();
  await page.getByRole('link', { name: /ZZ123/ }).click();
  const verdict = await openCasePart(page, 'Verdict');
  await setOnline(page, context, false);
  await button(verdict, 'Second reader').click();
  const waiting = words(verdict, 'Second reader waiting');
  await expect.poll(async () => {
    if (await preview(page).isVisible()) return 'asked offline';
    if (await waiting.isVisible()) return 'waiting';
    return 'starting';
  }).toBe('waiting');
  expect(await activity(page)).toEqual({ device: 1, cloud: 0, jobs: 1 });
  await picture(page, info, 15, waiting);
  await setOnline(page, context, true);
  await button(preview(page), 'Not now').click();
  await expect(words(verdict, 'Under section 19 this pays $700.')).toBeVisible();
  await expect.poll(() => activity(page)).toEqual({ device: 1, cloud: 0, jobs: 0 });
});

test('cloud help off keeps the letter short without a send request', async ({ page }, info) => {
  await saveFlight(await enterFlight(page));
  await script(page, reason, reasonAnswer);
  await close(await confirmNotice(page));
  await enableCloud(page);
  const cloud = page.getByRole('switch', { name: 'Cloud help', exact: true });
  await cloud.uncheck();
  await expect(cloud).not.toBeChecked();
  await button(page, 'Cases').click();
  await page.getByRole('link', { name: /ZZ123/ }).click();
  const letter = await openCasePart(page, 'Letter');
  await button(letter, 'Write').click();
  const short = words(letter, 'The app wrote a short letter for you.');
  await expect.poll(async () => {
    if (await preview(page).isVisible()) return 'asked to send';
    return short.isVisible();
  }).toBe(true);
  await expect(field(letter, 'Letter body')).toHaveValue(/\$700/);
  expect(await activity(page)).toEqual({ device: 1, cloud: 0, jobs: 0 });
  await picture(page, info, 16, short);
});

test('send check holds a tariff containing the saved booking code', async ({ page }, info) => {
  await saveFlight(await enterFlight(page));
  await enableCloud(page);
  await button(page, 'Rule pack').click();
  await chooseTariff(page, `${tariff}\nReference ${code.toLowerCase()}.`);
  const held = words(page, 'Remove personal details before sending.');
  await expect.poll(async () => {
    if (await preview(page).isVisible()) return 'offered to send';
    return held.isVisible();
  }).toBe(true);
  expect(await activity(page)).toEqual({ device: 0, cloud: 0, jobs: 0 });
  await picture(page, info, 17, held);
});
