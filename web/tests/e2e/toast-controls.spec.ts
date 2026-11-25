// A message lies on no pinned control, and it leaves with its screen (as Where Watts Go 53dc916).
import { expect, test, type Page } from '@playwright/test';

type Hook = { state: Record<string, unknown>; subs: Set<(s: unknown) => void> };

/** Shows a message as the app does (core.ts toast: set({ toast })). */
const say = (page: Page, text: string) => page.evaluate((text) => {
  const app = (window as unknown as { __shell: Hook }).__shell;
  app.state = { ...app.state, toast: { text } };
  app.subs.forEach((cb) => cb(app.state));
}, text);

const coveredControls = (page: Page) => page.evaluate(() => {
  const box = document.querySelector('.toast')!.getBoundingClientRect();
  return [...document.querySelectorAll<HTMLElement>('.tabbar button, .tabbar a, .addbar button, .bottom-action button')].filter((b) => {
    const r = b.getBoundingClientRect();
    return r.height > 0 && r.left < box.right && r.right > box.left && r.top < box.bottom && r.bottom > box.top;
  }).map((b) => b.innerText.trim());
});

test('on a phone a message sits above the tab bar, never on its tabs', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'The phone layout pins the tabs at the bottom.');
  await page.goto('/?fake=1&seed=workspace#/home');
  await expect(page.locator('.tabbar')).toBeVisible();
  await expect.poll(() => page.evaluate(() => !!(window as unknown as { __shell?: Hook }).__shell?.state)).toBe(true);
  await say(page, 'Saved');
  await expect(page.locator('.toast')).toBeVisible();
  expect(await coveredControls(page)).toEqual([]);
});

test('at 320 px with text at 200% the tab bar is taller, and a message still sits above it', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'The phone layout pins the tabs at the bottom.');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace#/home');
  await expect(page.locator('.tabbar')).toBeVisible();
  await expect.poll(() => page.evaluate(() => !!(window as unknown as { __shell?: Hook }).__shell?.state)).toBe(true);
  await page.addStyleTag({ content: 'html { font-size: 200% !important; }' });
  await page.evaluate(() => {
    const els = [...document.querySelectorAll<HTMLElement>('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
  });
  await say(page, 'Saved');
  await expect(page.locator('.toast')).toBeVisible();
  expect(await coveredControls(page)).toEqual([]);
});

test('on a phone a message sits above a pinned step bar, never on its button', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'The phone layout pins the bar at the bottom.');
  await page.goto('/?fake=1&seed=workspace#/ledger');
  await expect.poll(() => page.evaluate(() => !!(window as unknown as { __shell?: Hook }).__shell?.state)).toBe(true);
  // An app's task screen pins its step at the bottom (parts.tsx BottomAction, class bottom-action): two big buttons.
  await page.evaluate(() => {
    const bar = document.createElement('div');
    bar.className = 'bottom-action';
    bar.style.cssText = 'position: fixed; left: 0; right: 0; bottom: 0; height: 120px; display: grid; gap: 8px; padding: 8px;';
    bar.innerHTML = '<button>Save</button><button>Next step</button>';
    document.body.appendChild(bar);
  });
  await say(page, 'Saved');
  await expect(page.locator('.toast')).toBeVisible();
  expect(await coveredControls(page)).toEqual([]);
});

test('a message leaves with its screen', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'Once is enough.');
  await page.goto('/?fake=1&seed=workspace#/ledger');
  await expect.poll(() => page.evaluate(() => !!(window as unknown as { __shell?: Hook }).__shell?.state)).toBe(true);
  await expect(page.getByRole('button', { name: 'Back', exact: true })).toBeVisible();
  await say(page, 'Saved');
  await expect(page.locator('.toast')).toBeVisible();
  await page.getByRole('button', { name: 'Back', exact: true }).click();
  await expect(page.locator('.toast')).toHaveCount(0, { timeout: 2000 });
});

test('a message moves to the top, at its own height, when a sheet opens without a redraw', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'The phone layout lifts the message over the tabs.');
  await page.goto('/?fake=1&seed=workspace#/home');
  await expect(page.locator('.tabbar')).toBeVisible();
  await expect.poll(() => page.evaluate(() => !!(window as unknown as { __shell?: Hook }).__shell?.state)).toBe(true);
  await say(page, 'Saved');
  await expect(page.locator('.toast')).toBeVisible();
  const before = (await page.locator('.toast').boundingBox())!;
  // A sheet opens (parts.tsx Sheet draws a .scrim) while the message stays, and the message is not drawn again.
  await page.evaluate(() => {
    const scrim = document.createElement('div');
    scrim.className = 'scrim';
    scrim.innerHTML = '<div class="sheet" role="dialog" aria-label="Help">Help</div>';
    document.body.appendChild(scrim);
  });
  await expect(page.getByRole('dialog')).toBeVisible();
  const after = (await page.locator('.toast').boundingBox())!;
  expect(after.height, JSON.stringify({ before, after })).toBeLessThanOrEqual(before.height + 1);
  expect(after.y, JSON.stringify({ before, after })).toBeLessThan(40);
});
