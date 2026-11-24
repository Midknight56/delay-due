// Walk the shell at desktop or phone size and check that visible controls can be pressed.
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { chromium } from '@playwright/test';
import { kitGateFolder } from '../../../tools/find-kit.mjs';
import { PHONE, measure, covered, noBuiltInModel } from './phone-layout.mjs';

const gates = kitGateFolder(resolve(import.meta.dirname, '..', '..', '..'));
const { holdIfGameUp } = await import(pathToFileURL(join(gates, '_common.mjs')).href);
holdIfGameUp('judge-walk');
// BASE is the preview server's address (npm run preview:e2e prints it; vite's own default port is 4173).
const base = process.env.BASE ?? 'http://127.0.0.1:4173';
const out = process.env.OUT ?? mkdtempSync(join(tmpdir(), 'judge-walk-'));
const mobile = process.env.PHONE === '1';
const browser = await chromium.launch({ headless: true, args: ['--mute-audio'] });
const rows = [];
try {
  const context = await browser.newContext(mobile ? PHONE : { viewport: { width: 1280, height: 900 } });
  if (mobile) await noBuiltInModel(context);
  const page = await context.newPage();
  const button = (name) => page.getByRole('button', { name, exact: true });
  async function step(name, run) {
    await run();
    const faults = [...await covered(page), ...(mobile ? await measure(page) : [])];
    await page.screenshot({ path: join(out, name + '.png'), fullPage: true });
    rows.push({ name, faults });
    if (faults.length) process.exitCode = 1;
  }
  await step('tour', async () => {
    await page.goto(base + '/?fake=1');
    await button('Next').click();
    await button('Next').click();
    await button('Start').click();
  });
  await step('setup', async () => {
    await page.getByLabel('Rule pack').selectOption('ca-appr');
    await page.getByLabel('Currency').selectOption('CAD');
    await button('Start').click();
    await page.locator('[data-screen="S3"]').waitFor();
  });
  for (const [route, screen] of [['more', 'S19'], ['model', 'S20'], ['up', 'S21'], ['ledger', 'S22'], ['about', 'S23'], ['conflicts', 'Conflicts']]) {
    await step(route, async () => {
      await page.goto(base + '/?fake=1#/' + route);
      await page.locator('[data-screen="' + screen + '"]').waitFor();
    });
  }
} finally {
  writeFileSync(join(out, 'walk.json'), JSON.stringify(rows, null, 2));
  await browser.close();
}
