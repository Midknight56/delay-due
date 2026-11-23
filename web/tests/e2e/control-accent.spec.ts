import { expect, test } from '@playwright/test';

test('native controls use the theme accent', async ({ page }) => {
  await page.goto('/?fake=1#/home');
  const { accent, controls } = await page.evaluate(() => {
    const fixture = document.createElement('div');
    fixture.style.color = 'var(--accent)';
    fixture.innerHTML = `
      <input type="range">
      <label class="check"><input type="checkbox" checked></label>
      <label class="switch"><input type="checkbox" checked></label>
      <input type="radio" checked>
      <progress value="1" max="2"></progress>`;
    document.body.append(fixture);
    return {
      accent: getComputedStyle(fixture).color,
      controls: Object.fromEntries(
        [...fixture.querySelectorAll('input, progress')].map((control) => [
          control.parentElement!.className || control.getAttribute('type') || control.localName,
          getComputedStyle(control).accentColor,
        ]),
      ),
    };
  });
  expect(controls).toEqual({ range: accent, check: accent, switch: accent, radio: accent, progress: accent });
});
