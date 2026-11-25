import { test, expect } from '@playwright/test';
import { readFileSync } from 'node:fs';

// The exact text shown in What goes up must fit even when it contains a long booking link.
test('the text to be sent wraps a long booking link at 320 px and 200% text', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  const css = readFileSync(new URL('../../src/ui/tokens.css', import.meta.url), 'utf8');
  const link = 'https://example.test/booking/' + 'q4h7t2'.repeat(20);
  await page.setContent(`<style>${css} html { font-size: 200%; }</style><main><pre class="quote payload" data-payload>Booking link: ${link}</pre></main>`);
  const box = page.locator('[data-payload]');
  const sizes = await box.evaluate((el) => ({ scroll: el.scrollWidth, client: el.clientWidth }));
  expect(sizes.scroll, `${sizes.scroll - sizes.client} px hidden sideways`).toBeLessThanOrEqual(sizes.client);
});
