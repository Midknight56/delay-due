import { expect, test, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';

declare global {
  interface Window { __shell: typeof app }
}

const blocks = ['Flight', "Airline's words", 'Verdict', 'Evidence', 'Letter', 'Reminders'];

test.use({ actionTimeout: 3500 });
test.describe.configure({ timeout: 25_000 });

function cases(page: Page) {
  return page.locator('[data-screen="S3"]');
}

async function createCase(page: Page) {
  await page.goto('/?fake=1#/home');
  await cases(page).getByRole('button', { name: 'New delay', exact: true }).click();
  await expect(page.locator('[data-screen="S4"]')).toBeVisible();
  await expect.poll(() => page.evaluate(() => window.__shell?.state.account)).toBe('anonymous');
}

test('Setup saves once and opens the Cases empty state', async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  const setup = page.locator('[data-screen="S2"]');
  await expect(setup.getByLabel('Rule pack')).toHaveValue('ca-appr');
  await expect(setup.getByText('Air Passenger Protection Regulations')).toBeVisible();
  await expect(setup.getByLabel('Currency')).toHaveValue('CAD');
  await setup.getByRole('button', { name: 'Start', exact: true }).click();
  await expect(cases(page).getByRole('heading', { name: 'Cases', exact: true })).toBeVisible();
  await expect(cases(page).getByText('No open cases yet.')).toBeVisible();
  await expect(cases(page).locator('[data-empty-art]')).toBeVisible();
  const savedId = await page.evaluate(() => window.__shell.repo.snap().workspace?.id);
  await page.goto('/?fake=1#/setup');
  await expect(cases(page)).toBeVisible();
  expect(await page.evaluate(() => window.__shell.repo.snap().workspace?.id)).toBe(savedId);
});

test('New delay opens six blocks in order, each with a sheet', async ({ page }) => {
  await createCase(page);
  const detail = page.locator('[data-screen="S4"]');
  await expect(detail.getByRole('heading', { level: 2 })).toHaveText(blocks);
  await expect(detail.getByRole('button', { name: 'Flight', exact: true })).toHaveAccessibleDescription('Not filled yet');
  await expect(detail.getByText('Not filled yet', { exact: true })).toHaveCount(3);
  await expect(detail.getByRole('button', { name: 'Verdict', exact: true }))
    .toHaveAccessibleDescription('Add the flight number, incident date, scheduled arrival, and actual arrival first.');
  await expect(detail.getByText('No evidence yet', { exact: true })).toBeVisible();
  await expect(detail.getByText('No reminders due', { exact: true })).toBeVisible();
  for (const title of blocks) {
    const opener = detail.getByRole('button', { name: title, exact: true });
    await opener.click();
    const sheet = page.getByRole('dialog', { name: title });
    await expect(sheet).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(sheet).toHaveCount(0);
    await expect(opener).toBeFocused();
  }
  await page.reload();
  await expect(detail).toBeVisible();
  await page.locator('header.topbar').getByRole('button', { name: 'Back', exact: true }).click();
  const row = cases(page).getByRole('link', { name: /Flight number pending.*Date pending.*Draft/ });
  await row.click();
  await expect(detail).toBeVisible();
});

test('an answered case appears in Done with the flight and date', async ({ page }) => {
  await createCase(page);
  await page.evaluate(async () => {
    const { repo } = window.__shell;
    const { workspace, cases } = repo.snap();
    const draft = cases[0]!;
    await repo.putDomainRecord(`workspaces/${workspace!.id}/cases/${draft.id}`, {
      ...draft, state: 'answered', revision: 2, flight_no: 'ZZ123', incident_date: '2026-11-02',
      sched_arrival: '2026-11-02T11:00:00Z', actual_arrival: '2026-11-02T17:20:00Z',
    });
  });
  await page.locator('header.topbar').getByRole('button', { name: 'Back', exact: true }).click();
  await expect(cases(page).getByText('No open cases yet.')).toBeVisible();
  await cases(page).getByRole('button', { name: 'Done', exact: true }).click();
  const row = cases(page).getByRole('link', { name: /ZZ123.*Answered/ });
  await expect(row).toBeVisible();
  await expect(row.locator('time')).toHaveAttribute('datetime', '2026-11-02');
  await row.click();
  await expect(page.locator('[data-screen="S4"]')).toBeVisible();
});

test('Cases and Case sit side by side starting at 900 pixels', async ({ page }) => {
  await page.setViewportSize({ width: 900, height: 800 });
  await createCase(page);
  const list = cases(page);
  const detail = page.locator('[data-screen="S4"]');
  await expect(list).toBeVisible();
  const left = (await list.boundingBox())!;
  const right = (await detail.boundingBox())!;
  expect(left.x + left.width).toBeLessThan(right.x);
  expect(left.y).toBe(right.y);
  await page.setViewportSize({ width: 899, height: 800 });
  await expect(list).toBeHidden();
  await expect(detail).toBeVisible();
});

// Booking paste is read only on this device, so with no on device model the button says why instead of doing nothing.
test('Paste booking with no on device model says why and leaves the fields to type', async ({ page }) => {
  await page.goto('/?fake=1&device=unavailable#/home');
  await cases(page).getByRole('button', { name: 'New delay', exact: true }).click();
  const caseScreen = page.locator('[data-screen="S4"]');
  await caseScreen.getByRole('button', { name: 'Flight' }).click();
  await page.getByRole('button', { name: 'Paste booking', exact: true }).click();
  await expect(page.getByText('Reading a paste needs an on device model. Type the fields below.')).toBeVisible();
  await expect(page.locator('#booking-paste')).toHaveCount(0);
  await expect(page.getByLabel('Flight number')).toBeEditable();
});

// Each case part is a task screen, as on the board: its one next step sits in the pinned bar at the sheet's bottom.
test('a case part pins its next step at the bottom of its sheet', async ({ page }) => {
  await createCase(page);
  const detail = page.locator('[data-screen="S4"]');
  const pinned: Record<string, string> = { Flight: 'Save flight', "Airline's words": 'Confirm and read' };
  for (const title of blocks) {
    await detail.getByRole('button', { name: title, exact: true }).click();
    const sheet = page.getByRole('dialog', { name: title });
    await expect(sheet).toBeVisible();
    const bar = sheet.locator('[data-bottom-action]');
    if (pinned[title]) await expect(bar.getByRole('button', { name: pinned[title], exact: true })).toBeVisible();
    else await expect(bar).toHaveCount(0);
    await page.keyboard.press('Escape');
    await expect(sheet).toHaveCount(0);
  }
});
