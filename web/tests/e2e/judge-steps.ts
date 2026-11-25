import { expect, type BrowserContext, type Locator, type Page, type TestInfo } from '@playwright/test';
import { copyFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

export const day = '2026-11-23';
export const name = 'Mira Venn';
export const code = 'Q4H7T2';
export const reason = 'Crew scheduling error';
export const booking = `ZZ123\n${day}\n${day}T11:00:00-05:00\n${code}\n${name}`;
export const bookingAnswer = {
  flight_no: 'ZZ123', date: day, sched_arrival: `${day}T11:00:00-05:00`,
  booking_ref: code, names: [name],
};
export const noticeImage = {
  name: 'practice.png', mimeType: 'image/png',
  buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPQCCgAAAGMAOkz0j/PAAAAAElFTkSuQmCC', 'base64'),
};
export const readableNotice = fileURLToPath(new URL('../../../docs/judge/notice.png', import.meta.url));
export const tariff = 'Keep the receipt.';
export const tariffAnswer = { cards: [{ topic: 'Receipts', quote: tariff, page: null }] };
export const letterAnswer = { subject: 'Claim for {{BOOKING}}', body: 'I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}' };
export const reasonAnswer = { class: 'control', quote: reason };

export const button = (parent: Page | Locator, name: string) => parent.getByRole('button', { name, exact: true });
export const field = (parent: Page | Locator, name: string) => parent.getByLabel(name, { exact: true });
export const words = (parent: Page | Locator, text: string) => parent.getByText(text, { exact: true });
export const heading = (page: Page, name: string) => page.getByRole('heading', { name, exact: true });
export const dialog = (page: Page, name: string) => page.getByRole('dialog', { name, exact: true });
export const preview = (page: Page) => dialog(page, 'What goes up');
export const detail = (page: Page) => page.locator('[data-screen="S4"]');

// Each step picture goes to the git-ignored test-results/judge. It is copied to docs/screens/judge only with
// UPDATE_JUDGE_SHOTS=1, so a normal test run leaves the tree clean.
export async function picture(page: Page, info: TestInfo, step: number, target: Locator) {
  if (info.project.name !== 'phone' || process.env.JUDGE_GUARD_OFF) return;
  await target.scrollIntoViewIfNeeded();
  const name = `${String(step).padStart(2, '0')}.png`;
  const shot = fileURLToPath(new URL(`../../test-results/judge/${name}`, import.meta.url));
  mkdirSync(fileURLToPath(new URL('../../test-results/judge/', import.meta.url)), { recursive: true });
  await page.screenshot({ path: shot, scale: 'device' });
  if (process.env.UPDATE_JUDGE_SHOTS === '1') {
    copyFileSync(shot, fileURLToPath(new URL(`../../../docs/screens/judge/${name}`, import.meta.url)));
  }
}

export async function script(page: Page, match: string, ...answers: unknown[]) {
  await page.evaluate(({ match, steps }) => {
    window.__shell.demo!.scripts.push({ match, steps });
  }, { match, steps: answers.map(answer => ({ text: JSON.stringify(answer) })) });
}

export async function activity(page: Page) {
  return page.evaluate(async () => {
    const { demo, hybrid } = window.__shell;
    return {
      device: demo!.calls.filter(call => call.source === 'device').length,
      cloud: demo!.calls.filter(call => call.source === 'cloud').length,
      jobs: (await hybrid.jobs.list()).filter(job => job.status !== 'removed').length,
    };
  });
}

export async function setOnline(page: Page, context: BrowserContext, online: boolean) {
  await context.setOffline(!online);
  await page.evaluate(on => window.dispatchEvent(new Event(on ? 'online' : 'offline')), online);
  await expect.poll(() => page.evaluate(() => window.__shell?.state.online)).toBe(online);
}

export async function noSync(page: Page) {
  await button(page, 'More').click();
  const sync = page.getByRole('switch', { name: 'Sync my data' });
  await sync.uncheck();
  await expect(sync).not.toBeChecked();
}

export async function enableCloud(page: Page) {
  await button(page, 'More').click();
  const toggle = page.getByRole('switch', { name: 'Cloud help', exact: true });
  await toggle.click();
  await button(page, 'Continue').click();
  await button(page, 'Yes').click();
  await field(page, 'Where do you live?').selectOption('CA');
  await button(page, 'Continue').click();
  await expect(toggle).toBeChecked();
}

export async function createCase(page: Page) {
  await button(page, 'New delay').click();
  await expect(detail(page)).toBeVisible();
}

export async function openCasePart(page: Page, name: string) {
  await button(detail(page), name).click();
  const sheet = dialog(page, name);
  await expect(sheet).toBeVisible();
  return sheet;
}

export async function close(sheet: Locator) {
  await button(sheet, 'Close').click();
  await expect(sheet).toHaveCount(0);
}

export async function enterFlight(page: Page, includeActual = true, usePaste = false) {
  const flight = await openCasePart(page, 'Flight');
  if (usePaste) {
    await script(page, 'Copy only fields present', bookingAnswer);
    await button(flight, 'Paste booking').click();
    await field(flight, 'Booking text').fill(booking);
    await button(flight, 'Read paste').click();
    await expect(field(flight, 'Flight number')).toHaveValue('ZZ123');
    await expect(field(flight, 'Incident date')).toHaveValue(day);
    await expect(field(flight, 'Scheduled arrival')).toHaveValue(new RegExp(`^${day}T11:00`));
    await expect(field(flight, 'Scheduled UTC offset')).toHaveValue('-05:00');
    await expect(field(flight, 'Booking reference')).toHaveValue(code);
    await expect(field(flight, 'Passenger names')).toHaveValue(name);
    await expect(words(flight, 'Read from your paste')).toHaveCount(5);
  } else {
    await field(flight, 'Flight number').fill('ZZ123');
    await field(flight, 'Incident date').fill(day);
    await field(flight, 'Scheduled arrival').fill(`${day}T11:00`);
    await field(flight, 'Scheduled UTC offset').fill('-05:00');
    await field(flight, 'Booking reference').fill(code);
    await field(flight, 'Passenger names').fill(name);
  }
  await expect(field(flight, 'Incident type')).toHaveValue('delay');
  if (includeActual) {
    await field(flight, 'Actual arrival').fill(`${day}T17:20`);
    await field(flight, 'Actual UTC offset').fill('-05:00');
  }
  await field(flight, 'Carrier size').selectOption({ label: 'Large' });
  await field(flight, 'When were you told?').selectOption({ label: '14 days or less before departure' });
  return flight;
}

export async function saveFlight(flight: Locator) {
  await button(flight, 'Save flight').click();
  await expect(flight).toHaveCount(0);
}

export async function confirmNotice(page: Page, text = reason) {
  const sheet = await openCasePart(page, "Airline's words");
  await button(sheet, 'Type').click();
  await field(sheet, 'Notice text').fill(text);
  await button(sheet, 'Confirm and read').click();
  return dialog(page, 'Verdict');
}

export async function chooseTariff(page: Page, text: string) {
  await button(page, "Load your airline's tariff").click();
  await field(page, 'Tariff file').setInputFiles({
    name: 'practice-terms.txt', mimeType: 'text/plain', buffer: Buffer.from(text),
  });
  await button(page, 'Review tariff text').click();
}
