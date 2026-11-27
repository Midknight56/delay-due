import { expect, test, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';

// Release walk, 25 Nov 2026, with no reader on the device and Cloud help off: the class picked by hand, the letter
// when the Verdict says no amount, and the Case row after Write.
type TestWindow = Window & { __shell: typeof app };
const quote = 'Crew scheduling error';
const choice = "Your choice: outside the airline's control.";
const shots = 'test-results/walk-notes/';

async function start(page: Page, filled = true) {
  await page.goto('/?fake=1&device=unavailable#/home');
  await page.getByRole('button', { name: 'New delay', exact: true }).click();
  await expect(page.locator('[data-screen=S4]')).toBeVisible();
  await expect.poll(() => page.evaluate(() => (window as TestWindow).__shell?.state.account)).toBe('anonymous');
  await page.evaluate(async (filled) => {
    const { repo } = (window as TestWindow).__shell;
    const { cases: [draft], workspace } = repo.snap();
    await repo.putDomainRecord('workspaces/' + workspace!.id + '/cases/' + draft!.id, {
      ...draft, flight_no: 'ZZ123', incident_date: '2026-11-23',
      sched_arrival: '2026-11-23T11:00:00-05:00', actual_arrival: '2026-11-23T17:20:00-05:00',
      carrier_size: 'large', told_days_before: '14_or_less', revision: 2,
      ...(filled ? { booking_ref: 'Q4H7T2', passenger_names: ['Sample Person'] } : {}),
    });
  }, filled);
}

async function open(page: Page, name: string) {
  await page.locator('[data-screen=S4]').getByRole('button', { name, exact: true }).click();
  return page.getByRole('dialog', { name, exact: true });
}

const verdict = (page: Page) => page.getByRole('dialog', { name: 'Verdict', exact: true });
const chosen = (page: Page) => page.evaluate(() => (window as TestWindow).__shell.repo.snap().cases[0]?.chosen_class ?? null);

async function confirm(page: Page, text?: string) {
  const words = await open(page, "Airline's words");
  if (text) await words.getByLabel('Notice text').fill(text);
  await words.getByRole('button', { name: 'Confirm and read' }).click();
  await expect(verdict(page)).toBeVisible();
}

async function pick(page: Page, name: string) {
  await confirm(page, quote);
  await expect(verdict(page).getByText('No model on this device. Pick the class, or turn on Cloud help.')).toBeVisible();
  await verdict(page).getByRole('button', { name, exact: true }).click();
}

test.use({ actionTimeout: 3500 });

test('a second Confirm and read on the same words keeps the class picked by hand', async ({ page }) => {
  await start(page);
  await pick(page, "Outside the airline's control");
  await expect(verdict(page).getByText(choice)).toBeVisible();
  await verdict(page).getByRole('button', { name: 'Close' }).click();
  await confirm(page);
  await expect(verdict(page).getByText(choice)).toBeVisible();
  expect(await chosen(page)).toBe('outside');
});

test('new words still clear the class picked by hand', async ({ page }) => {
  await start(page);
  await pick(page, "Outside the airline's control");
  await expect(verdict(page).getByText(choice)).toBeVisible();
  await verdict(page).getByRole('button', { name: 'Close' }).click();
  await confirm(page, 'Weather at the airport');
  await expect(verdict(page).getByText(choice)).toHaveCount(0);
  expect(await chosen(page)).toBe(null);
});

test('with no amount on the Verdict the Letter asks for none', async ({ page }) => {
  await start(page);
  await pick(page, "Outside the airline's control");
  await expect(verdict(page).getByText('No amount under section 19').first()).toBeVisible();
  await verdict(page).getByRole('button', { name: 'Close' }).click();
  const letter = await open(page, 'Letter');
  await expect(letter.getByText('No amount under section 19')).toBeVisible();
  await expect(letter.getByRole('button', { name: 'Write', exact: true })).toHaveCount(0);
  await expect(letter.getByText('Check the amount on Verdict.')).toHaveCount(0);
  await expect(letter.getByText('{{AMOUNT}}')).toHaveCount(0);
  // No letter, so nothing to mark as sent.
  await expect(letter.getByRole('button', { name: 'Mark as sent' })).toHaveCount(0);
  await expect(letter.getByText('Sent on')).toHaveCount(0);
  await page.screenshot({ path: shots + 'letter-no-amount.png' });
  await letter.getByRole('button', { name: 'Open Verdict' }).click();
  await expect(verdict(page)).toBeVisible();
});

test('after Write the Case row shows the letter', async ({ page }) => {
  await start(page);
  await pick(page, "Within the airline's control");
  await expect(verdict(page).getByText('Under section 19 this pays $700.')).toBeVisible();
  await verdict(page).getByRole('button', { name: 'Close' }).click();
  const letter = await open(page, 'Letter');
  await letter.getByRole('button', { name: 'Write', exact: true }).click();
  await expect(letter.getByRole('status')).toHaveText('The app wrote a short letter for you.');
  await letter.getByRole('button', { name: 'Close' }).click();
  await expect(page.locator('#case-status-letter')).toHaveText('Compensation request for booking Q4H7T2');
  await expect(page.locator('[data-case-section=letter]').locator('xpath=ancestor::li')).toHaveAttribute('data-mark', 'done');
  await page.screenshot({ path: shots + 'case-row-letter-written.png' });
});

test('after Write with a gap the Case row says what to add', async ({ page }) => {
  await start(page, false);
  await pick(page, "Within the airline's control");
  await verdict(page).getByRole('button', { name: 'Close' }).click();
  const letter = await open(page, 'Letter');
  await letter.getByRole('button', { name: 'Write', exact: true }).click();
  await expect(letter.getByRole('status')).toHaveText('The app wrote a short letter for you.');
  await expect(letter.getByLabel('Letter subject')).toHaveValue('Compensation request for booking [Booking code needed]');
  await letter.getByRole('button', { name: 'Close' }).click();
  await expect(page.locator('#case-status-letter')).toHaveText('Add the booking code on Flight.');
  await expect(page.locator('[data-case-section=letter]').locator('xpath=ancestor::li')).toHaveAttribute('data-mark', 'wait');
});
