// Pictures for kit rows 15 to 19 at 320 and 390 px, 200% text, light and dark: Setup and Flight lists (15), More model
// names (16) and model words with markdown marks (19: Try it and the claim letter). PICTURES_OUT names the folder, so the
// same steps can be run on the code before the change.
import { expect, test, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };
const OUT = process.env.PICTURES_OUT ?? '../docs/receipts/ui-overhaul/kit-rows-15-19/after';

async function largest(page: Page) {
  await page.evaluate(async () => {
    await document.fonts.ready;
    const els = [...document.querySelectorAll('body *')] as HTMLElement[];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(300);
}

const shot = (page: Page, name: string, width: number, scheme: string) =>
  page.screenshot({ path: `${OUT}/${name}-${width}-${scheme}.png`, fullPage: true });

for (const width of [320, 390]) {
  for (const scheme of ['light', 'dark'] as const) {
    test.describe(`${width} px ${scheme}`, () => {
      test.beforeEach(async ({ page }, info) => {
        test.skip(info.project.name !== 'phone', 'Pictures once, in the phone project.');
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize({ width, height: 700 });
      });

      test('row 15 Setup lists', async ({ page }) => {
        await page.goto('/?fake=1#/setup');
        await expect(page.locator('[data-screen="S2"] select').first()).toBeVisible();
        await largest(page);
        await shot(page, 'r15-setup', width, scheme);
      });

      test('row 15 Flight sheet lists', async ({ page }) => {
        await page.goto('/?fake=1#/home');
        await page.locator('[data-screen="S3"]').getByRole('button', { name: 'New delay', exact: true }).click();
        await page.locator('[data-screen="S4"]').getByRole('button', { name: 'Flight', exact: true }).click();
        const sheet = page.getByRole('dialog', { name: 'Flight', exact: true });
        await sheet.locator('#told-before').selectOption('14_or_less');
        await sheet.locator('#carrier-size').selectOption('large');
        await largest(page);
        await sheet.locator('#told-before').evaluate((el) => el.closest('.field')?.scrollIntoView({ block: 'start' }));
        await page.screenshot({ path: `${OUT}/r15-flight-${width}-${scheme}.png` });
      });

      test('row 16 More model names', async ({ page }) => {
        await page.goto('/?fake=1&seed=workspace#/more');
        const list = page.locator('.model-list, [data-models]').first();
        await expect(page.locator('[data-screen="S19"]')).toBeVisible();
        await largest(page);
        if (await list.count()) await list.evaluate((el) => el.scrollIntoView({ block: 'center' }));
        await page.screenshot({ path: `${OUT}/r16-more-${width}-${scheme}.png` });
      });

      test('row 19 Try it', async ({ page }) => {
        await page.goto('/?fake=1&seed=workspace&device=available#/model');
        await expect(page.getByRole('button', { name: 'Try it' })).toBeVisible();
        await page.evaluate(() => (window as TestWindow).__shell.demo!.scripts.push({ match: '', steps: [{ text: '1. **Circle**\n2. *Square*' }] }));
        await page.getByRole('button', { name: 'Try it' }).click();
        await expect(page.locator('[data-try] .pre-line')).toBeVisible();
        await largest(page);
        await page.locator('[data-try]').evaluate((el) => el.scrollIntoView({ block: 'center' }));
        await page.screenshot({ path: `${OUT}/r19-try-${width}-${scheme}.png` });
      });

      test('row 19 claim letter', async ({ page }) => {
        await page.clock.setFixedTime(new Date('2026-11-24T15:00:00Z'));
        await page.goto('/?fake=1&device=available&consent=yes#/home');
        await page.getByRole('button', { name: 'New delay', exact: true }).click();
        const open = async (name: string) => {
          await page.locator('[data-screen=S4]').getByRole('button', { name, exact: true }).click();
          return page.getByRole('dialog', { name, exact: true });
        };
        const flight = await open('Flight');
        await flight.getByLabel('Flight number').fill('ZZ123');
        await flight.getByLabel('Incident date').fill('2026-11-23');
        await flight.getByLabel('Scheduled arrival').fill('2026-11-23T11:00:00');
        await flight.getByLabel('Actual arrival').fill('2026-11-23T17:20:00');
        await flight.getByLabel('Scheduled UTC offset').fill('-05:00');
        await flight.getByLabel('Actual UTC offset').fill('-05:00');
        await flight.getByLabel('Carrier size').selectOption('large');
        await flight.getByLabel('When were you told?').selectOption('14_or_less');
        await flight.getByLabel('Booking reference').fill('Q4H7T2');
        await flight.getByLabel('Passenger names').fill('Sample Person');
        await flight.getByRole('button', { name: 'Save flight' }).click();
        const quote = 'Crew scheduling error';
        await page.evaluate((quote) => (window as TestWindow).__shell.demo!.scripts.push({
          match: quote, steps: [{ text: JSON.stringify({ class: 'control', quote }) }],
        }), quote);
        const words = await open("Airline's words");
        await words.getByLabel('Notice text').fill(quote);
        await words.getByRole('button', { name: 'Confirm and read' }).click();
        const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
        await expect(verdict.getByText('Under section 19 this pays $700.')).toBeVisible();
        await page.evaluate(() => (window as TestWindow).__shell.demo!.scripts.push({ match: 'Write a short, polite claim letter', steps: [{
          text: JSON.stringify({ subject: '**Claim** for {{BOOKING}}', body: '**I request** {{AMOUNT}} under section {{SECTION}}.\n* Delay: *long*\n{{NAME}}' }),
        }] }));
        await verdict.getByRole('button', { name: 'Close' }).click();
        const letter = await open('Letter');
        await letter.getByRole('button', { name: 'Write', exact: true }).click();
        await page.getByRole('dialog', { name: 'What goes up' }).getByRole('button', { name: 'Send', exact: true }).click();
        await expect(letter.getByLabel('Letter body')).toHaveValue(/under section 19\(1\)\./);
        await largest(page);
        await letter.getByLabel('Letter body').evaluate((el) => el.scrollIntoView({ block: 'center' }));
        await page.screenshot({ path: `${OUT}/r19-letter-${width}-${scheme}.png` });
      });
    });
  }
}
