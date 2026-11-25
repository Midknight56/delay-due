import { expect, test } from '@playwright/test';
import { readFile } from 'node:fs/promises';

test.use({ actionTimeout: 4000 });

function tariffPdf() {
  const content = 'BT /F1 12 Tf 20 70 Td (Keep the receipt.) Tj ET';
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] /Resources << /Font << /F1 5 0 R >> >> /Contents 6 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    `<< /Length ${content.length} >>\nstream\n${content}\nendstream`,
  ];
  let body = '%PDF-1.4\n';
  const offsets = objects.map((object, i) => {
    const offset = body.length;
    body += `${i + 1} 0 obj\n${object}\nendobj\n`;
    return `${String(offset).padStart(10, '0')} 00000 n \n`;
  });
  return Buffer.from(body + `xref\n0 7\n0000000000 65535 f \n${offsets.join('')}` +
    `trailer\n<< /Size 7 /Root 1 0 R >>\nstartxref\n${body.length}\n%%EOF\n`);
}

test('evidence is dated, ordered and keeps the photo on this device', async ({ page }) => {
  await page.goto('/?fake=1#/home');
  await page.getByRole('button', { name: 'New delay' }).click();
  await page.getByRole('button', { name: 'Evidence', exact: true }).click();
  const sheet = page.getByRole('dialog', { name: 'Evidence' });
  await sheet.getByLabel('Evidence date').fill('2026-02-12');
  await sheet.getByLabel('Note', { exact: true }).fill('Gate board');
  await sheet.getByLabel('Add photo').setInputFiles({
    name: 'board.png', mimeType: 'image/png',
    buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPQCCgAAAGMAOkz0j/PAAAAAElFTkSuQmCC', 'base64'),
  });
  await sheet.getByRole('button', { name: 'Save photo' }).click();
  await sheet.getByLabel('Evidence date').fill('2026-02-15');
  await sheet.getByLabel('Note', { exact: true }).fill('Boarding announced');
  await sheet.getByRole('button', { name: 'Add note' }).click();
  await expect(sheet.locator('li time')).toHaveText([/Feb 15/, /Feb 12/]);
  await expect(sheet.getByRole('img', { name: 'Evidence photo' })).toBeVisible();
  await page.reload();
  await expect(sheet.getByText('Gate board')).toBeVisible();
  await expect(sheet.getByRole('img', { name: 'Evidence photo' })).toHaveJSProperty('naturalWidth', 1);
  await page.keyboard.press('Escape');
  await expect(page.getByText('2 evidence entries')).toBeVisible();
});

test('receipt moves the deadline across a month end and answering moves the case to Done', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-02-18T15:00:00Z'));
  await page.goto('/?fake=1#/home');
  await page.getByRole('button', { name: 'New delay' }).click();
  await expect(page.locator('[data-screen=S4]')).toBeVisible();
  await expect.poll(() => page.evaluate(() => (window.__shell as unknown as { state: { account: string } } | undefined)?.state.account)).toBe('anonymous');
  const caseId = await page.evaluate(async () => {
    const { repo } = window.__shell;
    const { workspace, cases } = repo.snap();
    const record = cases[0]!;
    await repo.putDomainRecord(`workspaces/${workspace!.id}/cases/${record.id}`, {
      ...record, flight_no: 'ZZ123', incident_date: '2025-04-15', revision: 2,
      sched_arrival: '2025-04-15T10:00:00Z', actual_arrival: '2025-04-15T13:00:00Z',
    });
    return record.id;
  });
  await page.getByRole('button', { name: 'Reminders', exact: true }).click();
  const sheet = page.getByRole('dialog', { name: 'Reminders' });
  await sheet.getByLabel('Sent on').fill('2026-01-20');
  await sheet.getByRole('button', { name: 'Mark as sent' }).click();
  await expect(sheet.getByLabel('Received on')).toHaveValue('2026-01-20');
  await sheet.getByLabel('Received on').fill('2026-01-31');
  await sheet.getByRole('button', { name: 'Save received date' }).click();
  await expect(sheet.getByText('30 days after they got it')).toBeVisible();
  await expect(sheet.getByText('Mar 2, 2026')).toBeVisible();
  await expect(sheet.getByText('Due soon', { exact: true })).toBeVisible();
  const download = page.waitForEvent('download');
  await sheet.getByRole('button', { name: 'Add to calendar' }).click();
  expect(await readFile((await (await download).path())!, 'utf8')).toBe([
    'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Delay Due//Reminders//EN', 'CALSCALE:GREGORIAN',
    'BEGIN:VEVENT', `UID:${caseId}-claim-by@delay-due`, 'DTSTAMP:20260218T150000Z',
    'DTSTART;VALUE=DATE:20260414', 'SUMMARY:Claim by', 'END:VEVENT',
    'BEGIN:VEVENT', `UID:${caseId}-answer-due@delay-due`, 'DTSTAMP:20260218T150000Z',
    'DTSTART;VALUE=DATE:20260302', 'SUMMARY:Answer due', 'END:VEVENT', 'END:VCALENDAR', '',
  ].join('\r\n'));
  await page.clock.setFixedTime(new Date('2026-03-03T15:00:00Z'));
  await page.reload();
  await expect(sheet.getByText('Overdue', { exact: true })).toBeVisible();
  await sheet.getByLabel('Answered on').fill('2026-03-02');
  await sheet.getByRole('button', { name: 'Mark answered' }).click();
  await page.keyboard.press('Escape');
  await page.locator('header.topbar').getByRole('button', { name: 'Back' }).click();
  await page.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(page.getByRole('link', { name: /Answered/ })).toBeVisible();
});

test('the rule pack lists 12 sourced rows, queues offline and drops unmatched quotes', async ({ page, context }) => {
  await page.goto('/?fake=1&consent=yes#/more');
  await expect(page.getByRole('button', { name: 'Rule pack' })).toBeVisible();
  await expect.poll(() => page.evaluate(() => (window.__shell as unknown as { state: { freshFetch: boolean } } | undefined)?.state.freshFetch)).toBe(true);
  await expect.poll(() => page.evaluate(() => (window.__shell as unknown as { state: { account: string } } | undefined)?.state.account)).toBe('anonymous');
  await expect.poll(() => page.evaluate(() => !!navigator.serviceWorker.controller)).toBe(true);
  const photoText = 'private-image-bytes';
  await page.evaluate(async (bytes) => {
    const { repo } = window.__shell;
    const workspace = repo.snap().workspace!;
    const record = await repo.createCase(workspace.id);
    await repo.addEvidence(workspace.id, record.id, '2026-02-12', 'Gate board', new Blob([bytes], { type: 'image/png' }));
  }, photoText);
  const syncedPhoto = () => page.evaluate(() => {
    const { remote } = window.__shell as unknown as { remote: { docs: Map<string, Record<string, unknown>> } };
    return [...remote.docs.values()].find((row) => row.kind === 'photo');
  });
  await expect.poll(syncedPhoto).toMatchObject({ kind: 'photo', text: 'Gate board' });
  expect(Object.keys((await syncedPhoto())!).sort()).toEqual(['at', 'case_id', 'id', 'kind', 'text']);
  await page.evaluate(() => {
    const { demo } = window.__shell as unknown as { demo: { scripts: { match: string; steps: { text: string }[] }[] } };
    demo.scripts.push({ match: 'Keep the receipt.', steps: [{ text: JSON.stringify({ cards: [
      // A model's markdown marks go from the topic it names (the quote stays the tariff's own words).
      { topic: '**Receipts**', quote: 'Keep the receipt.', page: 1 },
      { topic: 'Fees', quote: 'Pay a fee.', page: 2 },
      { topic: 'Heading', quote: '[Page 2]', page: 2 },
      { topic: '', quote: '', page: null },
    ] }) }] });
  });
  await page.getByRole('button', { name: 'Rule pack' }).click();
  const pack = page.locator('[data-screen=S11]');
  await expect(pack.getByRole('heading', { name: /^Section / })).toHaveCount(12);
  await expect(pack.getByRole('link', { name: /justice\.gc\.ca/ })).toHaveCount(12);
  await context.setOffline(true);
  await page.evaluate(() => window.dispatchEvent(new Event('offline')));
  await pack.getByRole('button', { name: "Load your airline's tariff" }).click();
  await pack.getByLabel('Tariff file').setInputFiles({
    name: 'terms.pdf', mimeType: 'application/pdf', buffer: tariffPdf(),
  });
  await pack.getByRole('button', { name: 'Review tariff text' }).click();
  const preview = page.getByRole('dialog', { name: 'What goes up' });
  await expect(preview.locator('[data-payload]')).toHaveText(/Keep the receipt\.$/);
  await expect(preview.locator('[data-payload]')).toContainText('[Page 2]');
  await expect(preview.getByText('terms.pdf', { exact: true })).toHaveCount(0);
  await preview.getByRole('button', { name: 'Send when online' }).click();
  await expect(pack.getByText('Tariff waiting to be read.')).toBeVisible();
  const calls = () => page.evaluate(() => (window.__shell as unknown as {
    demo: { calls: { prompt: string; source: string }[] };
  }).demo.calls);
  expect(await calls()).toHaveLength(0);
  await context.setOffline(false);
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await expect(pack.getByText('3 cards could not be matched to the text')).toBeVisible();
  expect(await calls()).toEqual([{ prompt: expect.stringMatching(/Keep the receipt\.$/), source: 'cloud' }]);
  expect((await calls())[0]?.prompt).not.toContain('terms.pdf');
  expect((await calls())[0]?.prompt).not.toContain('photo_local_id');
  expect((await calls())[0]?.prompt).not.toContain(photoText);
  await expect(pack.getByRole('link', { name: 'Fees' })).toHaveCount(0);
  await pack.getByRole('link', { name: 'Receipts', exact: true }).click();
  const card = page.locator('[data-screen=S12]');
  await expect(card.getByText('Keep the receipt.', { exact: true })).toBeVisible();
  await expect(card.getByText('Page 2', { exact: true })).toBeVisible();
  await page.locator('header.topbar').getByRole('button', { name: 'Back' }).click();
  await expect(pack).toBeVisible();
});
