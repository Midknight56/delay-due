import { expect, test, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };

async function doubleText(page: Page) {
  await page.evaluate(async () => {
    await document.fonts.ready;
    const elements = [...document.querySelectorAll<HTMLElement | SVGElement>('html, body, body *')];
    const sizes = elements.map((element) => parseFloat(getComputedStyle(element).fontSize));
    elements.forEach((element, index) => {
      element.style.setProperty('font-size', `${sizes[index] * 2}px`, 'important');
    });
    window.dispatchEvent(new Event('resize'));
  });
}

test('picture of What goes up at 320 px and 200% text', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'Capture once in the phone project.');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace&consent=yes#/home');
  await expect.poll(() => page.evaluate(() => {
    const state = (window as TestWindow).__shell?.state;
    if (!state) return false; // the page has not made its test hook yet
    const { consent, freshFetch } = state;
    return freshFetch && consent.cloud_help_on && consent.adult === 'yes' && consent.current_country === 'CA';
  })).toBe(true);

  const prompt = 'Write a short claim letter for a delayed flight.';
  await page.evaluate((prompt) => {
    // As the app does: the router names the model the letter goes to.
    const { hybrid } = (window as TestWindow).__shell;
    void hybrid.preview.confirm({ ...hybrid.router.describe('f6_letter', { prompt }, { mode: 'ONLY_IN_CLOUD' }), canRemember: false });
  }, prompt);

  const sheet = page.getByRole('dialog', { name: 'What goes up', exact: true });
  await expect(sheet.locator('[data-payload]')).toHaveText(prompt);
  await doubleText(page);
  await page.screenshot({
    path: '../docs/receipts/ui-overhaul/shell-port/web-what-goes-up-320-200.png',
    fullPage: true,
  });
});

test('picture of Workspace details at 320 px and 200% text', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'Capture once in the phone project.');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace#/more');
  await page.getByRole('button', { name: 'Workspace details', exact: true }).click();

  const sheet = page.getByRole('dialog', { name: 'Workspace details', exact: true });
  await sheet.getByRole('heading', { name: 'Workspace details', exact: true }).waitFor();
  await doubleText(page);
  await page.screenshot({
    path: '../docs/receipts/ui-overhaul/shell-port/web-long-title-320-200.png',
    fullPage: true,
  });
});
