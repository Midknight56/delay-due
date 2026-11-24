// Board sizes that must hold at 320 px with text at 200%: icons are 11 + 11 x the text size (22, then 33),
// icons in chips 80% of that; chips that wrap under the app name start at the content edge.
import { expect, test, type Page } from '@playwright/test';
import { completeSetup } from './app-setup';

test.beforeEach(async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
});

/** Doubles each element's own text size, as Android's largest text does to px sizes. */
async function bigText(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll('body *')] as HTMLElement[];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i] * 2}px`, 'important'); });
  });
}

const width = async (page: Page, sel: string) => (await page.locator(sel).first().boundingBox())!.width;

test('icons are 22 at normal text and 33 at 200%; chip icons are 80% of that', async ({ page, isMobile }) => {
  test.skip(!isMobile, 'phone tab bar');
  expect(await width(page, '.tabbar .tab .icon')).toBeCloseTo(22, 0);
  expect(await width(page, '.chip .icon')).toBeCloseTo(17.6, 0);
  await bigText(page);
  expect(await width(page, '.tabbar .tab .icon')).toBeCloseTo(33, 0);
  expect(await width(page, '.chip .icon')).toBeCloseTo(26.4, 0);
});

test('chips that wrap under the app name start at the content edge', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await bigText(page);
  const mark = (await page.locator('header.topbar .mark').boundingBox())!;
  const first = (await page.locator('header.topbar .strip > *').first().boundingBox())!;
  expect(first.y).toBeGreaterThanOrEqual(mark.y + mark.height - 1);
  expect(first.x).toBeCloseTo(mark.x, 0);
});

test('a screen title never breaks inside a word: it gets smaller until its longest word fits', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await bigText(page);
  const title = page.locator('[data-head-title]');
  await title.evaluate((el) => { el.textContent = 'Reimbursements'; });
  await page.evaluate(() => window.dispatchEvent(new Event('resize')));
  const lines = await title.evaluate((el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size;
  });
  expect(lines).toBe(1);
});

test('a title drawn in capitals with letter spacing is measured as drawn, so its longest word stays whole', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await bigText(page);
  const title = page.locator('[data-head-title]');
  await title.evaluate((el) => { el.style.textTransform = 'uppercase'; el.style.letterSpacing = '0.04em'; el.textContent = 'Reimbursements'; });
  await page.evaluate(() => window.dispatchEvent(new Event('resize')));
  const lines = await title.evaluate((el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size;
  });
  expect(lines).toBe(1);
});
