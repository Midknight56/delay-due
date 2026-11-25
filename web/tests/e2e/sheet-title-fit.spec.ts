import { expect, test } from '@playwright/test';

test('the Workspace details sheet title keeps each word whole at 320 px and 200% text', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace#/more');
  await page.getByRole('button', { name: 'Workspace details', exact: true }).click();

  const sheet = page.getByRole('dialog', { name: 'Workspace details', exact: true });
  const title = sheet.getByRole('heading', { name: 'Workspace details', exact: true });
  await expect(title).toBeVisible();
  await title.evaluate(async (el) => {
    await document.fonts.ready;
    const size = parseFloat(getComputedStyle(el).fontSize);
    el.style.setProperty('font-size', `${size * 2}px`, 'important');
    window.dispatchEvent(new Event('resize'));
  });

  // The fit runs when the box resizes, a frame after the text grows: ask again until it has run.
  await expect.poll(() => title.evaluate((el) => {
    const node = el.firstChild!;
    const text = node.textContent ?? '';
    const split: string[] = [];
    for (const match of text.matchAll(/\S+/gu)) {
      const range = document.createRange();
      range.setStart(node, match.index!);
      range.setEnd(node, match.index! + match[0].length);
      if (new Set([...range.getClientRects()].map((rect) => Math.round(rect.top))).size > 1) split.push(match[0]);
    }
    return split;
  })).toEqual([]);
});
