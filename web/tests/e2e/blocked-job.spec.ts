import { test, expect } from '@playwright/test';

// Kit ac38d71 (V48): a job still refused by sign in or App Check after one refresh ends blocked. S22 ask the
// person to sign in again, with Try now, which runs it again.
async function blockedTask(page: import('@playwright/test').Page) {
  return page.evaluate(async () => {
    const h = (window as any).__shell.hybrid;
    h.queue.stop();
    const j = await h.queue.enqueue('task', 'task', { prompt: 'Example' }, { private: true, bytes: 1, approved: true });
    await h.jobs.update(j.id, { status: 'blocked', lastError: 'unauthenticated' });
    return j.id as string;
  });
}

test('S22 a blocked job says Sign in again, and Try now runs it again', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace#/ledger');
  await expect(page.locator('[data-screen="S22"]')).toBeVisible();
  const id = await blockedTask(page);
  const card = page.locator('[data-job="blocked"]');
  await expect(card.locator('.chip')).toHaveText('Sign in again');
  await card.getByRole('button', { name: 'Try now', exact: true }).click();
  await expect.poll(async () => page.evaluate(async (x) => (await (window as any).__shell.hybrid.jobs.get(x))?.status, id)).not.toBe('blocked');
});

