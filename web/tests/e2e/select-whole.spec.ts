// At 200% text the chosen value of a drop down list reads whole. A native list never wraps: at 320 px "Pick a
// country" ran under the kit's arrow. A list too narrow for its value shows the value in full under it, at the person's
// own text size (the text is not shrunk).
import { expect, test, type Page } from '@playwright/test';

/** Each element's own text size doubled, as Android's largest text does to px sizes (as reach-320). */
async function largest(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll('body *')] as HTMLElement[];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(250);
}

/** Each drop down on screen whose chosen words show whole nowhere: not in its box and not under it. */
const unread = (page: Page) => page.locator('select').evaluateAll((all) => (all as HTMLSelectElement[]).flatMap((el) => {
  if (!el.getClientRects().length) return [];
  const words = el.selectedOptions[0]?.text.trim() ?? '';
  const cs = getComputedStyle(el);
  const ctx = document.createElement('canvas').getContext('2d')!;
  ctx.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
  const room = el.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
  if (ctx.measureText(words).width <= room + 1) return [];
  const under = el.closest('.select-wrap')?.querySelector('[data-select-whole]') as HTMLElement | null;
  if (under && under.textContent === words && under.getClientRects().length && under.scrollWidth <= under.clientWidth + 1
    && under.getBoundingClientRect().right <= document.documentElement.clientWidth + 1) return [];
  return [`"${words}": ${Math.round(ctx.measureText(words).width)} px in ${Math.round(room)}`];
}));

/** The arrow stays inside the list's own box when the line under it shows. */
const arrowInBox = (page: Page) => page.locator('.select-wrap').first().evaluate((wrap) => {
  const box = wrap.querySelector('select')!.getBoundingClientRect();
  const arrow = wrap.querySelector('.icon')!.getBoundingClientRect();
  return arrow.top >= box.top - 1 && arrow.bottom <= box.bottom + 1;
});

for (const width of [320, 390]) {
  test(`the country list reads whole at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/?fake=1&seed=workspace#/up?ask=1');
    const list = page.getByRole('combobox').first();
    await expect(list).toBeVisible();
    await largest(page);
    expect(await unread(page)).toEqual([]);
    expect(await arrowInBox(page)).toBe(true);
    await page.locator('.select-wrap').first().evaluate((el) => el.scrollIntoView({ block: 'center' }));
    await page.locator('.field', { has: page.locator('.select-wrap') }).first()
      .screenshot({ path: `test-results/select-whole/${test.info().project.name}-${width}.png` });
    // A long name too.
    await list.selectOption({ label: 'United Kingdom' });
    await page.waitForTimeout(150);
    expect(await unread(page)).toEqual([]);
    expect(await arrowInBox(page)).toBe(true);
  });
}

test('a list that fits shows its words once', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 700 });
  await page.goto('/?fake=1&seed=workspace#/up?ask=1');
  await expect(page.getByRole('combobox').first()).toBeVisible();
  await expect(page.locator('[data-select-whole]')).toHaveCount(0);
});

// Delay Due's own lists: Rule pack and Currency on Setup, and the three on the Flight sheet, each choice tried.
for (const width of [320, 390]) {
  test(`every list on Setup reads whole at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/?fake=1#/setup');
    await expect(page.locator('[data-screen="S2"] select').first()).toBeVisible();
    await largest(page);
    expect(await unread(page), 'Setup').toEqual([]);
  });

  test(`every list on the Flight sheet reads whole at ${width} px, each choice`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/?fake=1#/home');
    await page.locator('[data-screen="S3"]').getByRole('button', { name: 'New delay', exact: true }).click();
    await page.locator('[data-screen="S4"]').getByRole('button', { name: 'Flight', exact: true }).click();
    const sheet = page.getByRole('dialog', { name: 'Flight', exact: true });
    await expect(sheet.locator('select').first()).toBeVisible();
    await largest(page);
    const out: string[] = [];
    for (const id of ['incident-type', 'carrier-size', 'told-before']) {
      const list = sheet.locator(`#${id}`);
      for (const value of await list.locator('option').evaluateAll((all) => (all as HTMLOptionElement[]).map((o) => o.value))) {
        await list.selectOption(value);
        await page.waitForTimeout(100);
        out.push(...(await unread(page)).map((line) => `${id}: ${line}`));
      }
    }
    expect([...new Set(out)], 'Flight').toEqual([]);
    await sheet.locator('#told-before').evaluate((el) => el.scrollIntoView({ block: 'center' }));
    await page.screenshot({ path: `test-results/select-whole/flight-${test.info().project.name}-${width}.png` });
  });
}
