import { expect, test } from '@playwright/test';

test('the wrapped Workspace details header keeps 12 px between rows at 320 px and 200% text', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto('/?fake=1&seed=workspace#/more');
  await page.getByRole('button', { name: 'Workspace details', exact: true }).click();

  const sheet = page.getByRole('dialog', { name: 'Workspace details', exact: true });
  const close = sheet.getByRole('button', { name: 'Close', exact: true });
  await expect(close).toBeVisible();
  await expect(sheet.locator('[data-chip="signal"]')).toHaveText('Online');

  const rows = await close.evaluate(async (button) => {
    await document.fonts.ready;
    const headerRow = button.closest('.sheet-row')!;
    const elements = [...headerRow.querySelectorAll<HTMLElement | SVGElement>('*')];
    const sizes = elements.map((el) => parseFloat(getComputedStyle(el).fontSize));
    elements.forEach((el, i) => { el.style.setProperty('font-size', `${sizes[i] * 2}px`, 'important'); });

    const status = headerRow.querySelector('.strip')!.getBoundingClientRect();
    return { gap: status.top - button.getBoundingClientRect().bottom };
  });

  expect(rows.gap, `wrapped row gap was ${rows.gap}px`).toBeGreaterThanOrEqual(12);
});
