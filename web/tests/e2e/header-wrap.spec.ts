import { expect, test } from '@playwright/test';

test('the header keeps chips whole and wraps the strip at 360 px', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 640 });
  await page.goto('/?fake=1#/home');
  const signal = page.locator('.topbar [data-chip="signal"]');
  const sync = page.locator('.topbar [data-chip="sync"]');
  await expect(sync).toHaveText('Saved here');
  await signal.evaluate((el) => { (el.querySelector('.chip-label') ?? el).textContent = 'Connection is available on this device'; });

  const layout = await sync.evaluate((el) => {
    const signal = el.closest('.topbar')!.querySelector('[data-chip="signal"]')!;
    const range = document.createRange();
    range.selectNodeContents(el.querySelector('.chip-label') ?? el);
    return {
      syncLines: range.getClientRects().length,
      syncTop: el.getBoundingClientRect().top,
      signalBottom: signal.getBoundingClientRect().bottom,
      pageWidth: document.documentElement.scrollWidth,
    };
  });
  expect(layout.syncLines).toBe(1);
  expect(layout.syncTop).toBeGreaterThanOrEqual(layout.signalBottom);
  expect(layout.pageWidth).toBe(360);
});
