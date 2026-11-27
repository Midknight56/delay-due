import { expect, test } from '@playwright/test';
import { readFile } from 'node:fs/promises';
import { completeSetup } from './app-setup';
import {
  activity, button, chooseTariff, close, code, createCase, day, detail, dialog, enableCloud, enterFlight, field,
  heading, letterAnswer, name, noSync, openCasePart, picture, preview, readableNotice, reason,
  reasonAnswer, saveFlight, script, setOnline, tariff, tariffAnswer, words,
} from './judge-steps';

test('judge opens a case offline, checks it online and closes it after an answer', async ({ page, context }, info) => {
  await page.clock.install({ time: new Date('2026-11-24T15:00:00Z') });
  await page.goto('/?fake=1&device=available');
  await test.step('1. Take the tour', async () => {
    await expect(heading(page, 'Know what the airline owes.')).toBeVisible();
    await button(page, 'Next').click();
    await expect(heading(page, 'Works in airplane mode.')).toBeVisible();
    await button(page, 'Next').click();
    const end = heading(page, 'Claim on time.');
    await expect(end).toBeVisible();
    await picture(page, info, 1, end);
    await button(page, 'Start').click();
  });

  await test.step('2. Set up and get ready to work offline', async () => {
    await completeSetup(page);
    await noSync(page);
    await button(page, 'On device model').click();
    const ready = words(page, 'Ready. Works with no signal.');
    await expect(ready).toBeVisible();
    await setOnline(page, context, false);
    await expect(words(page, 'Offline')).toBeVisible();
    await picture(page, info, 2, ready);
    await button(page, 'Cases').click();
  });

  await test.step('3. Start a case and save the flight', async () => {
    await createCase(page);
    const flight = await enterFlight(page, true, true);
    await picture(page, info, 3, words(flight, 'Read from your paste').first());
    await saveFlight(flight);
    await expect(button(detail(page), 'Flight')).toHaveAccessibleDescription('ZZ123');
  });

  await test.step('4. Read the notice picture and check the verdict', async () => {
    await script(page, 'Copy the visible text in the notice', { text: [name, code, reason].join('\n') });
    await script(page, reason, reasonAnswer, reasonAnswer);
    const notice = await openCasePart(page, "Airline's words");
    const picker = page.waitForEvent('filechooser');
    await button(notice, 'Photo').click();
    await (await picker).setFiles(readableNotice);
    await expect(field(notice, 'Notice text')).toHaveValue([name, code, reason].join('\n'));
    await expect(words(notice, 'Check these words against the photo.')).toBeVisible();
    await expect(words(notice, 'O and 0 often get mixed up. So do capital I, small l and 1.')).toBeVisible();
    await expect(words(notice, `Words with digits: ${code}`)).toBeVisible();
    await button(notice, 'Confirm and read').click();
    const verdict = dialog(page, 'Verdict');
    const amount = words(verdict, 'Under section 19 this pays $700.');
    await expect(amount).toBeVisible();
    await expect(words(verdict, '6 h 20 min late')).toBeVisible();
    await expect(words(verdict, 'Claim by Nov 22, 2027')).toBeVisible();
    await expect(verdict).toContainText(reason);
    await button(verdict, 'Why').click();
    await expect(verdict.getByRole('link', { name: 'Section 19(1)', exact: true })).toBeVisible();
    await picture(page, info, 4, amount);
    expect(await activity(page)).toEqual({ device: 3, cloud: 0, jobs: 0 });
    await close(verdict);
  });

  await test.step('5. Keep dated evidence', async () => {
    const evidence = await openCasePart(page, 'Evidence');
    await field(evidence, 'Evidence date').fill(day);
    await field(evidence, 'Note').fill('Gate board showed the delay.');
    await button(evidence, 'Add note').click();
    await expect(words(evidence, 'Gate board showed the delay.')).toBeVisible();
    await field(evidence, 'Add photo').setInputFiles(readableNotice);
    await button(evidence, 'Save photo').click();
    const photo = evidence.getByRole('img', { name: 'Evidence photo' });
    await expect(photo).toBeVisible();
    await picture(page, info, 5, photo);
    await close(evidence);
    await expect(button(detail(page), 'Evidence')).toHaveAccessibleDescription('2 evidence entries');
    expect(await activity(page)).toEqual({ device: 3, cloud: 0, jobs: 0 });
  });

  await test.step('6. Get back online and turn on Cloud help', async () => {
    await setOnline(page, context, true);
    await enableCloud(page);
    await picture(page, info, 6, page.getByRole('switch', { name: 'Cloud help' }));
    await button(page, 'Cases').click();
    await page.getByRole('link', { name: /ZZ123/ }).click();
  });

  await test.step('7. Ask for a second reading', async () => {
    const verdict = await openCasePart(page, 'Verdict');
    await button(verdict, 'Second reader').click();
    const shown = preview(page).locator('[data-payload]');
    await expect(shown).toContainText(reason);
    await expect(shown).not.toContainText(name);
    await expect(shown).not.toContainText(code);
    await picture(page, info, 7, shown);
    await button(preview(page), 'Send').click();
    await expect(words(verdict, 'Readers agree')).toBeVisible();
    await expect(words(verdict, 'Under section 19 this pays $700.')).toBeVisible();
    await close(verdict);
  });

  await test.step('8. Write and check a claim letter', async () => {
    await script(page, 'Write a short, polite claim letter', letterAnswer);
    const letter = await openCasePart(page, 'Letter');
    await button(letter, 'Write').click();
    const shown = preview(page).locator('[data-payload]');
    await expect(shown).toContainText(reason);
    await expect(shown).toContainText('Claim amount: $700');
    await expect(shown).not.toContainText(/flight_no|delay_minutes|[{][{]/);
    await expect(shown).not.toContainText(name);
    await expect(shown).not.toContainText(code);
    await button(preview(page), 'Send').click();
    await expect(field(letter, 'Letter subject')).toHaveValue(`Claim for ${code}`);
    const body = field(letter, 'Letter body');
    await expect(body).toHaveValue(`I request $700 under section 19(1).\n${name}`);
    await button(letter, 'Edit').click();
    await body.fill(`Please review my claim for $700 under section 19(1).\n${name}`);
    await button(letter, 'Done').click();
    await close(letter);
    await openCasePart(page, 'Letter');
    await expect(body).toHaveValue(`Please review my claim for $700 under section 19(1).\n${name}`);
    await expect(button(letter, 'Copy')).toBeEnabled();
    await expect(button(letter, 'Share')).toBeEnabled();
    const print = page.waitForEvent('popup');
    await button(letter, 'PDF').click();
    const letterPage = await print;
    await expect(letterPage.locator('body')).toContainText('Please review my claim for $700');
    expect((await letterPage.pdf()).subarray(0, 5).toString()).toBe('%PDF-');
    await letterPage.close();
    await picture(page, info, 8, body);
    await close(letter);
  });

  await test.step('9. Load a tariff and open a card', async () => {
    await script(page, tariff, tariffAnswer);
    await button(page, 'More').click();
    await button(page, 'Rule pack').click();
    await expect(heading(page, 'Canada Air Passenger Protection Regulations')).toBeVisible();
    await chooseTariff(page, tariff);
    await expect(preview(page).locator('[data-payload]')).toContainText(tariff);
    await expect(preview(page).locator('[data-payload]')).not.toContainText('practice-terms.txt');
    await button(preview(page), 'Send').click();
    await page.getByRole('link', { name: 'Receipts', exact: true }).click();
    const quote = words(page, tariff);
    await expect(quote).toBeVisible();
    await picture(page, info, 9, quote);
    await button(page, 'Back').click();
    await button(page, 'Back').click();
  });

  await test.step('10. Check what was sent', async () => {
    await button(page, 'Ledger').click();
    const ledger = heading(page, 'Ledger');
    await expect(ledger).toBeVisible();
    const readings = page.locator('[data-ledger] tbody tr');
    for (const feature of ['Paste booking', 'Notice photo', 'Notice reason']) {
      await expect(readings.filter({ has: words(page, feature) }).locator('td')).toHaveText(['1', '0', '0', '0']);
    }
    for (const feature of ['Second reader', 'Claim letter', 'Read tariff']) {
      await expect(readings.filter({ has: words(page, feature) }).locator('td')).toHaveText(['0', '1', '0', '0']);
    }
    const calls = await page.evaluate(() => window.__shell.demo!.calls.filter(call => call.source === 'cloud'));
    expect(calls).toHaveLength(3);
    expect(calls.map(call => call.prompt.split('\n')[0])).toEqual([
      'Answer with a JSON object with class and quote fields.',
      expect.stringContaining('Write a short, polite claim letter'),
      expect.stringContaining('Read this tariff'),
    ]);
    for (const { prompt } of calls) {
      expect(prompt).not.toContain(name);
      expect(prompt).not.toContain(code);
      expect(prompt).not.toContain('Gate board showed the delay.');
    }
    await picture(page, info, 10, ledger);
    await button(page, 'Cases').click();
    await page.getByRole('link', { name: /ZZ123/ }).click();
  });

  await test.step('11. Track the sent date and the date an answer is due', async () => {
    const reminders = await openCasePart(page, 'Reminders');
    await field(reminders, 'Sent on').fill('2026-11-23');
    await button(reminders, 'Mark as sent').click();
    await field(reminders, 'Received on').fill('2026-11-24');
    await button(reminders, 'Save received date').click();
    const due = words(reminders, 'Dec 24, 2026');
    await expect(due).toBeVisible();
    const download = page.waitForEvent('download');
    await button(reminders, 'Add to calendar').click();
    const calendar = await readFile((await (await download).path())!, 'utf8');
    expect(calendar).toContain('DTSTART;VALUE=DATE:20271122');
    expect(calendar).toContain('DTSTART;VALUE=DATE:20261224');
    await picture(page, info, 11, due);
  });

  await test.step('12. Mark the case answered and find it under Done', async () => {
    const reminders = dialog(page, 'Reminders');
    await field(reminders, 'Answered on').fill('2026-11-25');
    await button(reminders, 'Mark answered').click();
    await expect(reminders.locator('time[datetime="2026-11-25"]')).toBeVisible();
    await close(reminders);
    await button(page.locator('header.topbar'), 'Back').click();
    await expect(words(page, 'No open cases yet.')).toBeVisible();
    await button(page, 'Done').click();
    const row = page.getByRole('link', { name: /ZZ123.*Answered/ });
    await expect(row).toBeVisible();
    await picture(page, info, 12, row);
  });
});
