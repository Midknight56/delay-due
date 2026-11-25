// Faults seen on an app's live site with text at 200% (25 Nov 2026): on a 390 px phone the counts in a two column grid
// lay on their words and column labels ran into each other; on a 320 px phone the cloud model names on More were cut off
// to the side. Each model name has its own line at the size the person set, and breaks only right after a hyphen inside
// it (a smaller type steps under the 200% they chose); a two column grid goes to one column when its words need the room.
import { expect, test, type Page } from '@playwright/test';

async function bigText(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll<HTMLElement>('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(300);
}

/** Cells of a two column grid whose words run past the cell, or lie on another part of it. */
const crowded = (page: Page) => page.evaluate(() => {
  const out: string[] = [];
  for (const cell of document.querySelectorAll<HTMLElement>('main .two > *')) {
    const box = cell.getBoundingClientRect();
    const words: Array<{ text: string; rect: DOMRect; node: Node }> = [];
    const walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode() as Text | null; node; node = walker.nextNode() as Text | null) {
      for (const m of node.data.matchAll(/\S+/gu)) {
        const range = document.createRange();
        range.setStart(node, m.index!); range.setEnd(node, m.index! + m[0].length);
        for (const rect of range.getClientRects()) words.push({ text: m[0], rect, node });
      }
    }
    for (const w of words) if (w.rect.right > box.right + 0.5) out.push(`"${w.text}" runs past its cell`);
    for (const a of words) for (const b of words) if (a.node !== b.node && a.text < b.text
      && a.rect.left < b.rect.right - 1 && b.rect.left < a.rect.right - 1 && a.rect.top < b.rect.bottom - 4 && b.rect.top < a.rect.bottom - 4) out.push(`"${a.text}" lies on "${b.text}"`);
  }
  return [...new Set(out)];
});

test.beforeEach(({}, info) => test.skip(info.project.name !== 'phone', 'Phone sizes are set here.'));

for (const width of [320, 390]) {
  test(`at ${width} px with large text each cloud model name has its own line, at full size, broken only after a hyphen`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/?fake=1&seed=workspace#/more');
    const models = page.locator('.model-list');
    await expect(models).toBeVisible();
    const normal = await models.evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
    await bigText(page);
    // A name's own span has no size of its own in the styles, so it follows the list, as with a phone's large text.
    await models.evaluate((el) => {
      el.querySelectorAll<HTMLElement>(':scope > *').forEach((w) => w.style.removeProperty('font-size'));
      window.dispatchEvent(new Event('resize'));
    });
    await page.waitForTimeout(200);
    const hidden = await models.evaluate((el) => {
      const range = document.createRange();
      range.selectNodeContents(el);
      const card = el.closest('.card')!.getBoundingClientRect();
      return Math.max(el.scrollWidth - el.clientWidth, Math.round(range.getBoundingClientRect().right - card.right));
    });
    expect(hidden, 'px of the model names out of sight').toBeLessThanOrEqual(1);
    const names = await models.evaluate((el) => [...el.querySelectorAll<HTMLElement>(':scope > *')].map((w) => {
      // The lines of the letters, not of the name's box: a name in a box of its own can break inside it.
      const text = w.textContent ?? '';
      const node = [...w.childNodes].find((n) => n.nodeType === Node.TEXT_NODE) as Text | undefined;
      const tops: number[] = [];
      const breaks: string[] = [];
      if (node) for (let i = 0; i < node.data.length; i++) {
        const range = document.createRange();
        range.setStart(node, i); range.setEnd(node, i + 1);
        const r = [...range.getClientRects()].find((rect) => rect.width > 0);
        if (!r) continue;
        if (tops.length && Math.abs(r.top - tops.at(-1)!) > 1) breaks.push(node.data[i - 1] ?? '');
        tops.push(r.top);
      }
      return { text, size: parseFloat(getComputedStyle(w).fontSize), first: tops[0] ?? 0, last: tops.at(-1) ?? 0, breaks };
    }));
    expect(names.length, 'model names shown').toBeGreaterThan(0);
    // 200% text is 200%: a name drawn smaller than the text set for it is not large text (WCAG 1.4.4).
    expect(names.filter((n) => n.size < normal * 2 - 0.5).map((n) => `${n.text} at ${n.size} px`), `names under ${normal * 2} px`).toEqual([]);
    expect(names.filter((n) => n.breaks.some((c) => c !== '-')).map((n) => n.text), 'names broken other than after a hyphen').toEqual([]);
    expect(names.filter((n, i) => i > 0 && n.first <= names[i - 1]!.last + 1).map((n) => n.text), 'names sharing a line with the one before').toEqual([]);
    await models.evaluate((el) => el.scrollIntoView({ block: 'center' }));
    await models.locator('xpath=ancestor::*[contains(@class, "card")][1]').screenshot({ path: `test-results/large-text-fit/models-${width}.png` });
  });
}

// The shell draws no two column grid of its own; an app's Home counts and Import labels do. This plants one the way
// they are built (a count over its label in each cell) on a shell page.
test('at 390 px with large text a two column grid keeps its words apart', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/?fake=1&seed=workspace#/home');
  await expect(page.locator('main')).toBeVisible();
  await page.evaluate(() => {
    const grid = document.createElement('div');
    grid.className = 'two';
    for (const [count, label] of [['128', 'Reimbursements'], ['3', 'Unknowns']]) {
      const cell = document.createElement('div');
      cell.className = 'card';
      cell.innerHTML = `<strong>${count}</strong><div>${label}</div>`;
      grid.append(cell);
    }
    document.querySelector('main')!.prepend(grid);
  });
  await bigText(page);
  expect(await crowded(page)).toEqual([]);
  await page.locator('main .two').screenshot({ path: 'test-results/large-text-fit/two-390.png' });
});
