import { expect, test, type Page } from '@playwright/test';
import { readFile } from 'node:fs/promises';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };
const quote = 'Crew scheduling error';
const person = 'Sample Person';
const booking = 'Q4H7T2';

async function start(page: Page, device = 'available', cloud = false) {
  await page.goto('/?fake=1&device=' + device + (cloud ? '&consent=yes' : '') + '#/home');
  await page.getByRole('button', { name: 'New delay', exact: true }).click();
  await expect(page.locator('[data-screen=S4]')).toBeVisible();
  await expect.poll(() => page.evaluate(() => (window as TestWindow).__shell?.state.account)).toBe('anonymous');
}

async function open(page: Page, name: string) {
  await page.locator('[data-screen=S4]').getByRole('button', { name, exact: true }).click();
  return page.getByRole('dialog', { name, exact: true });
}

async function seedFlight(page: Page) {
  await page.evaluate(async ({ booking, person }) => {
    const { repo } = (window as TestWindow).__shell;
    const { cases: [draft], workspace } = repo.snap();
    await repo.putDomainRecord('workspaces/' + workspace!.id + '/cases/' + draft!.id, {
      ...draft, flight_no: 'ZZ123', incident_date: '2026-11-23',
      sched_arrival: '2026-11-23T11:00:00-05:00', actual_arrival: '2026-11-23T17:20:00-05:00',
      carrier_size: 'large', told_days_before: '14_or_less', revision: 2,
      booking_ref: booking, passenger_names: [person],
    });
  }, { booking, person });
}

async function notice(page: Page, text: string, answers: string[]) {
  await page.evaluate(({ quote, answers }) => {
    const { demo } = (window as TestWindow).__shell;
    demo!.scripts.push({ match: quote, steps: answers.map((answer) => ({ text: answer })) });
  }, { quote, answers });
  const words = await open(page, "Airline's words");
  await words.getByLabel('Notice text').fill(text);
  await words.getByRole('button', { name: 'Confirm and read' }).click();
}

const answer = (reason: string, exact = quote) => JSON.stringify({ class: reason, quote: exact });

async function secondReader(page: Page) {
  await page.getByRole('dialog', { name: 'Verdict' }).getByRole('button', { name: 'Second reader', exact: true }).click();
  const preview = page.getByRole('dialog', { name: 'What goes up' });
  await preview.getByRole('button', { name: 'Cloud help', exact: true }).click();
  await preview.getByRole('button', { name: 'Yes', exact: true }).click();
  await preview.getByLabel('Where do you live?').selectOption('CA');
  await preview.getByRole('button', { name: 'Continue', exact: true }).click();
  return preview;
}

test.use({ actionTimeout: 3500 });

for (const [width, height] of [[1583, 1008], [320, 568]] as const) {
  test(`a long claim letter fits its sheet at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    await start(page, 'available', true);
    await seedFlight(page);
    await notice(page, quote, [answer('control')]);
    const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
    await expect(verdict.getByText('Under section 19 this pays $700.')).toBeVisible();
    await verdict.getByRole('button', { name: 'Close' }).click();
    const paragraph = 'I am writing about the delay on my flight and would appreciate a reply. ';
    await page.evaluate((paragraph) => {
      (window as TestWindow).__shell.demo!.scripts.push({
        match: 'Write a short, polite claim letter',
        steps: [{ text: JSON.stringify({
          subject: 'Claim for {{BOOKING}}',
          body: paragraph.repeat(10) + 'I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}',
        }) }],
      });
    }, paragraph);
    const letter = await open(page, 'Letter');
    await letter.getByRole('button', { name: 'Write', exact: true }).click();
    await page.getByRole('dialog', { name: 'What goes up' }).getByRole('button', { name: 'Send', exact: true }).click();
    await expect(letter.getByLabel('Letter body')).toHaveValue(paragraph.repeat(10) + 'I request $700 under section 19(1).\n' + person);
    for (const box of [letter, letter.locator('.sheet-body')]) {
      const { client, scroll, name, wide } = await box.evaluate((el) => {
        const edge = el.getBoundingClientRect();
        return {
          client: el.clientWidth,
          scroll: el.scrollWidth,
          name: el.className,
          wide: [...el.querySelectorAll('*')].filter((child) => {
            const bounds = child.getBoundingClientRect();
            return bounds.right > edge.left + el.clientWidth + 1 || bounds.left < edge.left - 1;
          }).map((child) => child.tagName + '.' + child.getAttribute('class')),
        };
      });
      expect.soft(scroll, `${name} at ${width} px. Outside its bounds: ${wide.join(', ')}`).toBeLessThanOrEqual(client);
    }
  });
}

test('a draft syncs blank flight fields and shows what is missing', async ({ page }) => {
  await start(page);
  const flight = await open(page, 'Flight');
  await expect(flight.getByLabel('Flight number')).toHaveValue('');
  await expect(flight.getByLabel('Incident date')).toHaveValue('');
  await expect(flight.getByLabel('Scheduled arrival')).toHaveValue('');
  await expect(flight.getByLabel('Actual arrival')).toHaveValue('');
  await flight.getByRole('button', { name: 'Close' }).click();
  const verdict = await open(page, 'Verdict');
  await expect.soft(verdict.getByText('Add the flight number, incident date, scheduled arrival, and actual arrival first.')).toBeVisible();
  await expect.poll(() => page.evaluate(async () => {
    const { repo, remote } = (window as TestWindow).__shell;
    const { cases: [record], workspace } = repo.snap();
    const sent = await remote.read('workspaces/' + workspace!.id + '/cases/' + record!.id);
    return sent && [sent.flight_no, sent.incident_date, sent.sched_arrival, sent.actual_arrival];
  }), { timeout: 4000 }).toEqual([null, null, null, null]);
});

for (const [type, state, calls] of [['delay', 'draft', 0], ['cancellation', 'verdict', 1]] as const) {
  test(`a ${type} without actual arrival stays in ${state} after confirming the notice`, async ({ page }) => {
    await start(page);
    const flight = await open(page, 'Flight');
    await flight.getByLabel('Flight number').fill('ZZ123');
    await flight.getByLabel('Incident date').fill('2026-11-23');
    await flight.getByLabel('Scheduled arrival').fill('2026-11-23T11:00:00');
    await flight.getByLabel('Scheduled UTC offset').fill('-05:00');
    await flight.getByLabel('Incident type').selectOption(type);
    await flight.getByRole('button', { name: 'Save flight' }).click();
    await expect(flight).toHaveCount(0);
    await notice(page, quote, [answer('control')]);
    const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
    await expect(verdict).toBeVisible();
    if (type === 'delay') {
      await expect.soft(verdict.getByText('Add the actual arrival first.')).toBeVisible();
      await expect.soft(verdict.getByRole('button', { name: 'Second reader', exact: true })).toHaveCount(0);
    }
    expect(await page.evaluate(() => {
      const { demo, repo } = (window as TestWindow).__shell;
      return [repo.snap().cases[0]?.state, demo!.calls.length];
    })).toEqual([state, calls]);
  });
}

test('flight and confirmed notice give a $700 verdict and a claim date', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-11-24T15:00:00Z'));
  await start(page, 'available', true);
  const flight = await open(page, 'Flight');
  await flight.getByLabel('Flight number').fill('ZZ123');
  await flight.getByLabel('Incident date').fill('2026-11-23');
  await flight.getByLabel('Scheduled arrival').fill('2026-11-23T11:00:00');
  await flight.getByLabel('Actual arrival').fill('2026-11-23T17:20:00');
  await flight.getByLabel('Scheduled UTC offset').fill('-05:00');
  await flight.getByLabel('Actual UTC offset').fill('-05:00');
  await flight.getByLabel('Carrier size').selectOption('large');
  await flight.getByLabel('When were you told?').selectOption('14_or_less');
  await flight.getByLabel('Booking reference').fill(booking);
  await flight.getByLabel('Passenger names').fill(person);
  await flight.getByRole('button', { name: 'Save flight' }).click();
  await notice(page, quote, [answer('control')]);
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  await expect(verdict.getByText('Under section 19 this pays $700.')).toBeVisible();
  await expect(verdict).toContainText('6 h 20 min late');
  await expect(verdict).toContainText('Nov 22, 2027');
  await expect.poll(() => page.evaluate(async () => {
    const { repo, remote } = (window as TestWindow).__shell;
    const { cases: [record], workspace } = repo.snap();
    const sent = await remote.read('workspaces/' + workspace!.id + '/cases/' + record!.id);
    return sent?.revision === record!.revision && !('booking_ref' in sent) && !('passenger_names' in sent) &&
      ['amount', 'delay_minutes', 'claim_by', 'answer_due'].every((key) => sent[key] == null);
  })).toBe(true);
  await page.evaluate(() => {
    (window as TestWindow).__shell.demo!.scripts.push({ match: 'Write a short, polite claim letter', steps: [{
      text: JSON.stringify({ subject: 'Claim for {{BOOKING}}', body: 'I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n$900 and section 19(1)' }),
    }] });
  });
  await verdict.getByRole('button', { name: 'Close' }).click();
  const letter = await open(page, 'Letter');
  await letter.getByRole('button', { name: 'Write', exact: true }).click();
  const preview = page.getByRole('dialog', { name: 'What goes up' });
  await expect(preview).toContainText('Claim letter');
  await expect(preview.locator('[data-payload]')).toContainText(quote);
  await expect(preview.locator('[data-payload]')).not.toContainText(person);
  await expect(preview.locator('[data-payload]')).not.toContainText(booking);
  await preview.getByRole('button', { name: 'Send', exact: true }).click();
  await expect(letter.getByLabel('Letter body')).toHaveValue(/\$700 under section 19\(1\)\./);
  const body = await letter.getByLabel('Letter body').inputValue();
  expect(body.match(/19\(1\)/g)).toHaveLength(1);
  expect(body).not.toContain('$900');
  await expect(letter.getByLabel('Sent on')).toHaveValue('2026-11-24');
  await letter.getByRole('button', { name: 'Edit', exact: true }).click();
  await letter.getByLabel('Letter body').fill('Edited claim for $700 under section 19.');
  await letter.getByRole('button', { name: 'Done', exact: true }).click();
  const exports: Array<string | ShareData> = [];
  await page.exposeFunction('checkLetterExport', (data: string | ShareData) => { exports.push(data); });
  await page.evaluate(() => {
    const send = (window as Window & {
      checkLetterExport: (value: string | ShareData) => Promise<void>;
    }).checkLetterExport;
    Object.defineProperty(navigator, 'clipboard', { value: { writeText: send }, configurable: true });
    Object.defineProperty(navigator, 'share', { value: send, configurable: true });
  });
  await letter.getByRole('button', { name: 'Copy', exact: true }).click();
  await expect(letter.getByRole('status')).toHaveText('Letter copied.');
  await letter.getByRole('button', { name: 'Share', exact: true }).click();
  await expect.poll(() => exports).toEqual([
    `Claim for ${booking}\n\nEdited claim for $700 under section 19.`,
    { title: `Claim for ${booking}`, text: 'Edited claim for $700 under section 19.' },
  ]);
  const popup = page.waitForEvent('popup');
  await letter.getByRole('button', { name: 'PDF', exact: true }).click();
  const print = await popup;
  await expect(print.locator('body > *')).toHaveText([
    `Claim for ${booking}`, 'Edited claim for $700 under section 19.',
  ]);
  expect((await print.pdf()).subarray(0, 5).toString()).toBe('%PDF-');
  await print.close();
  await letter.getByLabel('Sent on').fill('2026-11-23');
  await letter.getByRole('button', { name: 'Mark as sent' }).click();
  await expect(letter.locator('time')).toHaveAttribute('datetime', '2026-11-23');
  await expect.poll(() => page.evaluate(async () => {
    const { repo, remote } = (window as TestWindow).__shell;
    const { workspace, cases: [record] } = repo.snap();
    const sent = await remote.read('workspaces/' + workspace!.id + '/cases/' + record!.id);
    return sent?.sent_on === '2026-11-23' && sent.state === 'sent' &&
      !JSON.stringify(sent).includes('Edited claim');
  })).toBe(true);
  await letter.getByRole('button', { name: 'Close' }).click();
  const reminders = await open(page, 'Reminders');
  const download = page.waitForEvent('download');
  await reminders.getByRole('button', { name: 'Add to calendar' }).click();
  expect(await readFile((await (await download).path())!, 'utf8')).toContain('DTSTART;VALUE=DATE:20271122');
});

test('offline without a device reader or a quote uses the short letter and blocks export', async ({ page, context }) => {
  await start(page, 'unavailable', true);
  await seedFlight(page);
  await context.setOffline(true);
  const words = await open(page, "Airline's words");
  await words.getByRole('button', { name: 'Photo', exact: true }).click();
  await expect(words.getByRole('status')).toHaveText('Type or paste the words');
  await words.getByLabel('Notice text').fill('The flight arrived late.');
  await words.getByRole('button', { name: 'Confirm and read' }).click();
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  await expect(verdict.getByText('Cannot tell. Pick the class yourself.')).toBeVisible();
  await verdict.getByRole('button', { name: 'Close' }).click();
  const letter = await open(page, 'Letter');
  await letter.getByRole('button', { name: 'Write', exact: true }).click();
  await expect(letter.getByRole('status')).toHaveText('The app wrote a short letter for you.');
  for (const name of ['Copy', 'Share', 'PDF']) {
    await expect(letter.getByRole('button', { name, exact: true })).toBeDisabled();
  }
  await expect(letter.getByText('Check the amount on Verdict.')).toBeVisible();
  await letter.getByRole('button', { name: 'Open Verdict' }).click();
  await expect(verdict).toBeVisible();
  expect(await page.evaluate(() => (window as TestWindow).__shell.demo!.calls.length)).toBe(0);
});

test('the preview and sent body are scrubbed, and different answers require a pick', async ({ page }) => {
  await start(page);
  await seedFlight(page);
  await notice(page, person + '\n' + booking + '\n' + quote, [answer('control'), answer('safety')]);
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  const preview = await secondReader(page);
  await expect(preview).toContainText(quote);
  const shown = await preview.locator('[data-payload]').innerText();
  expect(shown).not.toContain('not_stated');
  expect(shown.includes(person) || shown.includes(booking)).toBe(false);
  await preview.getByRole('button', { name: 'Send', exact: true }).click();
  await expect(verdict.getByText('Readers differ')).toBeVisible();
  expect(await page.evaluate(({ booking, person }) => {
    const { demo } = (window as TestWindow).__shell;
    const sent = demo!.calls.find((call) => call.source === 'cloud')?.prompt ?? '';
    return sent.includes('Crew scheduling error') && !sent.includes(booking) && !sent.includes(person);
  }, { booking, person })).toBe(true);
  await expect(verdict.getByText('Under section 19 this pays $700.')).toHaveCount(0);
  await verdict.getByRole('button', { name: "Within the airline's control", exact: true }).click();
  await expect(verdict.getByText('Under section 19 this pays $700.')).toBeVisible();
  expect(await page.evaluate(() => (window as TestWindow).__shell.repo.snap().cases[0]?.chosen_class)).toBe('control');
});

test('a refusal is retried once and leaves a manual choice when both answers fail', async ({ page }) => {
  await start(page);
  await seedFlight(page);
  await notice(page, quote, [answer('unknown'), answer('control', 'Different words')]);
  await expect(page.getByRole('dialog', { name: 'Verdict' }).getByText('Cannot tell. Pick the class yourself.')).toBeVisible();
  expect(await page.evaluate(() => (window as TestWindow).__shell.demo!.calls.length)).toBe(2);
});

test('a quota response keeps the device verdict and schedules another try', async ({ page }) => {
  await start(page);
  await seedFlight(page);
  await notice(page, quote, [answer('control')]);
  await page.evaluate(() => {
    const { demo } = (window as TestWindow).__shell;
    const build = demo!.model.bind(demo);
    demo!.model = (options) => {
      const model = build(options);
      if (options.mode === 'ONLY_IN_CLOUD') {
        model.generate = async () => { throw Object.assign(new Error('Too many requests'), { customErrorData: { status: 429 } }); };
      }
      return model;
    };
  });
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  await (await secondReader(page)).getByRole('button', { name: 'Send', exact: true }).click();
  await expect(verdict.getByText('Under section 19 this pays $700.')).toBeVisible();
  await expect.poll(() => page.evaluate(async () => (await (window as TestWindow).__shell.hybrid.jobs.list())
    .some((job) => job.lastError === 'rate_limited'))).toBe(true);
});

test('an offline review waits to show the preview and send', async ({ page }) => {
  await start(page);
  await seedFlight(page);
  await notice(page, quote, [answer('control'), answer('control')]);
  await page.context().setOffline(true);
  const verdict = page.getByRole('dialog', { name: 'Verdict' });
  await verdict.getByRole('button', { name: 'Second reader', exact: true }).click();
  await expect(verdict.getByText('Second reader waiting')).toBeVisible();
  expect(await page.evaluate(() => (window as TestWindow).__shell.demo!.calls.some((call) => call.source === 'cloud'))).toBe(false);
  await page.context().setOffline(false);
  const preview = page.getByRole('dialog', { name: 'What goes up' });
  await preview.getByRole('button', { name: 'Cloud help', exact: true }).click();
  await preview.getByRole('button', { name: 'Yes', exact: true }).click();
  await preview.getByLabel('Where do you live?').selectOption('CA');
  await preview.getByRole('button', { name: 'Continue', exact: true }).click();
  await preview.getByRole('button', { name: 'Send', exact: true }).click();
  await expect(verdict.getByText('Readers agree')).toBeVisible();
});

// Pixel walk, 24 Nov 2026: with no on device model, Confirm and read made no model call. Most judges' phones and every
// browser have none, so with Cloud help on the cloud reader starts by itself; What goes up still asks first.
test('with no device model and Cloud help on, Confirm and read asks What goes up and the cloud reads the reason', async ({ page }) => {
  await start(page, 'unavailable', true);
  await seedFlight(page);
  await notice(page, person + '\n' + booking + '\n' + quote, [answer('control')]);
  const preview = page.getByRole('dialog', { name: 'What goes up' });
  await expect(preview).toContainText(quote);
  const shown = await preview.locator('[data-payload]').innerText();
  expect(shown.includes(person) || shown.includes(booking)).toBe(false);
  await preview.getByRole('button', { name: 'Send', exact: true }).click();
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  await expect(verdict).toContainText('Under section 19 this pays $700.');
  await expect(verdict.getByText('Cannot tell. Pick the class yourself.')).toHaveCount(0);
  expect(await page.evaluate(() => (window as TestWindow).__shell.demo!.calls.map((call) => call.source))).toEqual(['cloud']);
});

// Release walk, 25 Nov 2026: Cloud help on but the cloud closed (no settings check yet, as on a first open in airplane
// mode) said "turn on Cloud help", which was already on.
test('with no device model and Cloud help on but closed, the Verdict says it cannot run yet and nothing is sent', async ({ page }) => {
  await start(page, 'unavailable', true);
  await page.evaluate(() => { (window as TestWindow).__shell.state.freshFetch = false; });
  await seedFlight(page);
  await notice(page, quote, [answer('control')]);
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  await expect(verdict.getByText('No model on this device, and Cloud help cannot run yet. Pick the class, or see why on More.')).toBeVisible();
  await expect(page.getByText('turn on Cloud help')).toHaveCount(0);
  await expect(page.getByRole('dialog', { name: 'What goes up' })).toHaveCount(0);
  expect(await page.evaluate(() => (window as TestWindow).__shell.demo!.calls.length)).toBe(0);
});

test('with no device model and Cloud help off, the Verdict says why and nothing is sent', async ({ page }) => {
  await start(page, 'unavailable', false);
  await seedFlight(page);
  await notice(page, quote, [answer('control')]);
  const verdict = page.getByRole('dialog', { name: 'Verdict', exact: true });
  await expect(verdict.getByText('No model on this device. Pick the class, or turn on Cloud help.')).toBeVisible();
  await expect(page.getByRole('dialog', { name: 'What goes up' })).toHaveCount(0);
  expect(await page.evaluate(() => (window as TestWindow).__shell.demo!.calls.length)).toBe(0);
});
