import { expect, test, type Locator, type Page } from '@playwright/test';

// A 320 x 568 phone with all text at 200% and the keyboard open (260 px: 308 px left). On each form with text fields,
// each field with focus shows whole with nothing on top of it, and the form's main button can be brought into view,
// whole and uncovered. Not here, as none opens the keyboard: Setup (drop-down lists), Reminders (date pickers) and
// the Rule pack (a file picker).
const KEYBOARD = 260;

const bigText = (page: Page) => page.evaluate(() => {
  const els = [...document.querySelectorAll<HTMLElement>('body *')];
  const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
  els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
});

/** Where an element is, and what covers it: a point near its top, middle and bottom must give the element itself. */
const seen = (el: Locator) => el.evaluate((node) => {
  const r = node.getBoundingClientRect();
  const x = Math.min(innerWidth - 2, Math.max(1, r.left + r.width / 2));
  const covered = [r.top + 4, r.top + r.height / 2, r.bottom - 4].flatMap((y) => {
    const hit = document.elementFromPoint(x, y);
    return hit && (node === hit || node.contains(hit)) ? [] : [`${Math.round(y)}: ${hit ? hit.className || hit.tagName : 'off the screen'}`];
  });
  return { top: Math.round(r.top), bottom: Math.round(r.bottom), screen: innerHeight, covered };
});

const newCase = async (page: Page) => {
  await page.goto('/?fake=1&seed=workspace#/home');
  await page.getByRole('button', { name: 'New delay', exact: true }).click();
  await page.locator('[data-screen=S4]').waitFor();
};
const sheet = (name: string) => async (page: Page) => {
  await newCase(page);
  await page.locator('[data-screen=S4]').getByRole('button', { name, exact: true }).click();
};

const forms: { name: string; open: (page: Page) => Promise<void>; within: string; button: string }[] = [
  { name: 'Flight', open: sheet('Flight'), within: '[role="dialog"]', button: 'Save flight' },
  { name: "Airline's words", open: sheet("Airline's words"), within: '[role="dialog"]', button: 'Confirm and read' },
  { name: 'Evidence', open: sheet('Evidence'), within: '[role="dialog"]', button: 'Add note' },
  { name: 'Workspace details', open: async (page) => {
    await page.goto('/?fake=1&seed=workspace#/more');
    await page.getByRole('button', { name: 'Workspace details', exact: true }).click();
  }, within: '[role="dialog"]', button: 'Save' },
];

for (const form of forms) {
  test(`keyboard open at 320 x 568, 200% text: ${form.name}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'phone');
    await page.setViewportSize({ width: 320, height: 568 });
    await form.open(page);
    const box = page.locator(form.within).last();
    await box.waitFor();
    await page.waitForTimeout(500);
    await bigText(page);
    await page.waitForTimeout(300);
    const fields = box.locator(':is(textarea, input:not([type=checkbox], [type=radio], [type=file], [type=hidden], [type=date])):visible');
    const count = await fields.count();
    expect(count, 'text fields').toBeGreaterThan(0);
    const faults: string[] = [];
    const shot = (s: string) => `${process.env.SHOT_DIR ?? 'test-results/keyboard'}/${form.name.replace(/\W+/g, '-')}${s}.png`;
    for (let i = 0; i < count; i++) {
      const field = fields.nth(i);
      await page.setViewportSize({ width: 320, height: 568 });
      await field.focus();
      await page.setViewportSize({ width: 320, height: 568 - KEYBOARD });
      await page.waitForTimeout(250);
      await field.evaluate((el) => el.scrollIntoView({ block: 'nearest' }));
      await page.waitForTimeout(250);
      const label = await field.evaluate((el) => (el as HTMLInputElement).labels?.[0]?.textContent?.trim() || el.id || el.tagName);
      const f = await seen(field);
      if (f.covered.length) faults.push(`field "${label}" ${f.top} to ${f.bottom} of ${f.screen}, covered at ${f.covered.join(', ')}`);
      if (i === 0) await page.screenshot({ path: shot('') });
    }
    const button = box.getByRole('button', { name: form.button, exact: true });
    await button.evaluate((el) => el.scrollIntoView({ block: 'nearest' }));
    await page.waitForTimeout(250);
    const b = await seen(button);
    if (b.covered.length) faults.push(`${form.button} ${b.top} to ${b.bottom} of ${b.screen}, covered at ${b.covered.join(', ')}`);
    await page.screenshot({ path: shot('-button') });
    expect(faults).toEqual([]);
  });
}
