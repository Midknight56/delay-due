import { expect, test } from '@playwright/test';

// The Claim by and Answer due boxes on Reminders keep room inside their border: every line in a box starts at least
// 12 px in from its left and right edges and 8 px below its top, like every other card.
test('Claim by and Answer due keep room inside their boxes', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.clock.setFixedTime(new Date('2026-02-18T15:00:00Z'));
  await page.goto('/?fake=1#/home');
  await page.getByRole('button', { name: 'New delay' }).click();
  await expect(page.locator('[data-screen=S4]')).toBeVisible();
  await expect.poll(() => page.evaluate(() => (window.__shell as unknown as { state: { account: string } }).state.account)).toBe('anonymous');
  await page.evaluate(async () => {
    const { repo } = window.__shell;
    const { workspace, cases } = repo.snap();
    const record = cases[0]!;
    await repo.putDomainRecord(`workspaces/${workspace!.id}/cases/${record.id}`, {
      ...record, flight_no: 'ZZ123', incident_date: '2025-04-15', revision: 2,
      sched_arrival: '2025-04-15T10:00:00Z', actual_arrival: '2025-04-15T13:00:00Z',
    });
  });
  await page.getByRole('button', { name: 'Reminders', exact: true }).click();
  const sheet = page.getByRole('dialog', { name: 'Reminders' });
  await sheet.getByLabel('Sent on').fill('2026-01-20');
  await sheet.getByRole('button', { name: 'Mark as sent' }).click();
  await sheet.getByLabel('Received on').fill('2026-01-31');
  await sheet.getByRole('button', { name: 'Save received date' }).click();
  await expect(sheet.getByText('30 days after they got it')).toBeVisible();
  const boxes = sheet.locator('h3', { hasText: /^(Claim by|Answer due)$/ });
  await expect(boxes).toHaveCount(2);
  const faults = await boxes.evaluateAll((heads) => heads.flatMap((h) => {
    const box = h.parentElement!.getBoundingClientRect();
    return [...h.parentElement!.children].flatMap((line) => {
      const r = line.getBoundingClientRect();
      const out: string[] = [];
      const name = `${h.textContent}: "${line.textContent?.trim().slice(0, 30)}"`;
      if (r.left - box.left < 12) out.push(`${name} starts ${Math.round(r.left - box.left)} px from the left edge`);
      if (box.right - r.right < 12) out.push(`${name} ends ${Math.round(box.right - r.right)} px from the right edge`);
      if (line === h && r.top - box.top < 8) out.push(`${name} is ${Math.round(r.top - box.top)} px below the top edge`);
      return out;
    });
  }));
  expect(faults).toEqual([]);
});
