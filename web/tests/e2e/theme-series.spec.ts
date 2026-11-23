import { copyFileSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { expect, test } from '@playwright/test';
import { build } from 'vite';
import { copper, darkCopper, darkSeries, series, theme } from '../theme-fixture';

test('computed series colours follow the active mode', async ({ page, baseURL }) => {
  const fixture = mkdtempSync(join(realpathSync(tmpdir()), 'theme-series-'));
  try {
    mkdirSync(join(fixture, 'shared/tables'), { recursive: true });
    mkdirSync(join(fixture, 'tools'));
    copyFileSync(new URL('../../../tools/theme.mjs', import.meta.url), join(fixture, 'tools/theme.mjs'));
    writeFileSync(join(fixture, 'shared/tables/theme.json'), JSON.stringify(theme(copper, darkCopper, series, darkSeries)));
    writeFileSync(join(fixture, 'index.html'), '<!doctype html><script type="module" src="/main.js"></script>');
    writeFileSync(join(fixture, 'main.js'), 'import "virtual:app-theme.css";');
    const { themePlugin } = await import(pathToFileURL(join(fixture, 'tools/theme.mjs')).href);
    await build({ configFile: false, root: fixture, base: './', plugins: [themePlugin()], logLevel: 'error' });

    const url = new URL('/series-fixture/', baseURL).href;
    await page.route(`${url}**`, route => {
      const asset = route.request().url().slice(url.length) || 'index.html';
      return route.fulfill({ path: join(fixture, 'dist', asset) });
    });
    await page.emulateMedia({ colorScheme: 'light' });
    await page.goto(url);
    expect(await page.locator('html').evaluate(root => getComputedStyle(root).getPropertyValue('--surface').trim()))
      .toMatch(/^#(?:fff|ffffff)$/i);
    const read = () => page.evaluate(() => {
      const css = getComputedStyle(document.documentElement);
      return ['--series-1', '--series-2', '--series-3', '--series-count']
        .map(property => css.getPropertyValue(property).trim().toLowerCase());
    });
    expect.soft(await read(), 'light mode').toEqual([...series.map(color => color.toLowerCase()), '3']);

    await page.emulateMedia({ colorScheme: 'dark' });
    expect(await read(), 'dark mode').toEqual([...darkSeries.map(color => color.toLowerCase()), '', '2']);
  } finally {
    rmSync(fixture, { recursive: true, force: true });
  }
});
