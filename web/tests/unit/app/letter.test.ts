import { afterAll, beforeAll, expect, it } from 'vitest';
import { draftCase, type CaseRecord } from '../../../src/data/cases';
import { fillCaseLetter, letterFacts, writeLetter } from '../../../src/ai/letter';
import { withWorkspaceFields } from '../../../../shared/fixtures/workspace-fields';
import { replay } from '../../../src/data/journal';
import strings from '../../../../shared/tables/strings.domain.en.json';
import { answerAsks, boot, openGate, stop } from './boot';

const quote = 'Crew scheduling error';
const draft = {
  subject: 'Claim for {{BOOKING}}',
  body: 'I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n$900 and section 19(1)',
};
const flight: Partial<CaseRecord> = {
  flight_no: 'ZZ123', incident_date: '2026-11-23', sched_arrival: '2026-11-23T11:00:00Z',
  actual_arrival: '2026-11-23T17:20:00Z', carrier_size: 'large', told_days_before: '14_or_less',
  booking_ref: 'QXBRTM', passenger_names: ['Ada Renter'],
  notice_text: quote + '\nBoarding started later.',
  device_read: { class: 'control', quote, side: 'device', model: 'example', at: '2026-11-23T18:00:00.000Z' },
};
const record = { ...draftCase('sample', '2026-11-23T18:00:00Z'), ...flight };
const facts = {
  flight_no: 'ZZ123', date: '2026-11-23', delay_minutes: 380, class: "within the airline's control and not required for safety", quote, amount: 700,
  sections: ['19(1)'],
};
let core: Awaited<ReturnType<typeof boot>>;

beforeAll(async () => {
  core = await boot();
  await core.saveConsent({ sync_on: false });
  await openGate(core);
});
afterAll(async () => { if (core) await stop(core); });

it('sends only the listed facts and fills the claim on this device', async () => {
  const { app } = core;
  expect(app.hybrid.router.feature('f6_letter')).toMatchObject({
    mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_heavy',
  });
  const asks = answerAsks(core, 'send');
  app.demo!.scripts.push({ match: 'Write a short, polite claim letter', steps: [{ text: JSON.stringify(draft) }] });
  try {
    const written = await writeLetter(record);
    expect(written.short).toBe(false);
    expect(asks.seen).toEqual(['f6_letter']);
    const sent = app.hybrid.preview.log().find((entry) => entry.feature === 'f6_letter')!;
    expect(sent.text).toContain(JSON.stringify(facts));
    expect(sent.text).toContain('The rules are the Canada Air Passenger Protection Regulations.');
    expect(sent.text).toContain('Do not use dashes between words or numbers in the subject or body.');
    expect(sent.text).not.toContain('pack_name');
    expect(sent.text).not.toMatch(/Ada Renter|QXBRTM|Boarding started later/);
    expect(letterFacts(record)).toEqual(facts);
    const letter = fillCaseLetter(record, written.draft);
    expect(letter).toMatchObject({ canExport: true, subject: 'Claim for QXBRTM' });
    expect(letter.body).toContain('I request $700 under section 19(1).\nAda Renter');
    expect(letter.body.match(/19\(1\)/g)).toHaveLength(1);
    expect(letter.body).not.toContain('$900');
  } finally {
    asks.stop();
  }
});

it('drops the markdown marks from the letter it drafts', async () => {
  const { app } = core;
  const asks = answerAsks(core, 'send');
  app.demo!.scripts.push({ match: 'Write a short, polite claim letter', steps: [{ text: JSON.stringify({
    subject: '**Claim** for {{BOOKING}}',
    body: '**I request** {{AMOUNT}} under section {{SECTION}}.\n* Delay: *long*\n{{NAME}}',
  }) }] });
  try {
    const written = await writeLetter(record);
    expect(written.short).toBe(false);
    const letter = fillCaseLetter(record, written.draft);
    expect(letter.subject).toBe('Claim for QXBRTM');
    expect(letter.body).toContain('I request $700 under section 19(1).\n• Delay: long\nAda Renter');
    expect(letter.subject + letter.body).not.toContain('*');
  } finally {
    asks.stop();
  }
});

it('blocks a missing booking code and uses the short letter after a refusal or bad answer', async () => {
  expect(fillCaseLetter({ ...record, booking_ref: null }, null)).toMatchObject({
    canExport: false, unfilledSlots: ['BOOKING'],
  });
  const refused = answerAsks(core, 'not_now');
  try {
    expect(await writeLetter(record)).toEqual({ draft: null, short: true });
  } finally {
    refused.stop();
  }
  const accepted = answerAsks(core, 'send');
  core.app.demo!.scripts.push({ match: 'Write a short, polite claim letter', steps: [
    { text: JSON.stringify({ ...draft, extra: 'Extra field' }) },
    { text: JSON.stringify({ ...draft, body: '{{NAME}}' }) },
  ] });
  try {
    expect(await writeLetter(record)).toEqual({ draft: null, short: true });
    expect(await writeLetter(record)).toEqual({ draft: null, short: true });
  } finally {
    accepted.stop();
  }
});

it('syncs the sent date without any of the filled letter', async () => {
  const { repo, store, remote } = core.app;
  const workspace = await repo.createWorkspace(withWorkspaceFields({ name: 'Example workspace' }));
  const saved = await repo.createCase(workspace.id);
  const path = `workspaces/${workspace.id}/cases/${saved.id}`;
  await repo.putDomainRecord(path, { ...saved, ...flight, revision: 2 });
  const letter = fillCaseLetter({ ...saved, ...flight }, draft);
  expect(letter.canExport).toBe(true);
  await repo.saveReminder(workspace.id, saved.id, 'sent', '2026-11-24');
  await replay(store, remote, { canSync: () => true });
  const synced = await remote.read(path);
  expect(synced).toMatchObject({ sent_on: '2026-11-24', state: 'sent' });
  expect(JSON.stringify(synced)).not.toMatch(/Ada Renter|QXBRTM|I request|Claim for/);
});

it.each([
  ['a clean draft', 'Under the Canada Air Passenger Protection Regulations I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}', false],
  ['a fact name', 'According to the pack_name Canada Air Passenger Protection Regulations I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}', true],
])('letter check with %s', async (_name, body, short) => {
  // Seen in the 25 Nov film: "According to the pack_name Canada Air Passenger Protection Regulations".
  const asks = answerAsks(core, 'send');
  core.app.demo!.scripts.push({ match: 'Write a short, polite claim letter', steps: [{ text: JSON.stringify({
    subject: 'Claim for {{BOOKING}}', body,
  }) }] });
  try {
    expect((await writeLetter(record)).short).toBe(short);
  } finally {
    asks.stop();
  }
});

const modelLetter = (opening: string, section = '{{SECTION}}') => ({
  subject: 'Claim for booking {{BOOKING}}',
  body: `Hello,\n\n${opening} I request {{AMOUNT}} under section ${section}.\n\nThank you,\n{{NAME}}`,
});

it.each(['-', '\u2010', '\u2011', '\u2012', '\u2013', '\u2014', '\u2015'])('cleans a spaced %s in the subject and body', async (dash) => {
  const demo = core.app.demo!;
  const before = demo.calls.length;
  const asks = answerAsks(core, 'send');
  const opening = `The flight was on 2026-11-23 ${dash}Booking {{BOOKING}}${dash} with code Q4H7T2. Gate 12 ${dash} 14.`;
  const answer = { ...modelLetter(opening), subject: `Compensation Claim for Flight ZZ123 on 2026-11-23 ${dash} Booking Reference {{BOOKING}}` };
  demo.scripts.push({ match: 'Write a short, polite claim letter', steps: [{ text: JSON.stringify(answer) }] });
  try {
    const written = await writeLetter(record);
    expect(written).toEqual({
      short: false,
      draft: {
        ...modelLetter('The flight was on 2026-11-23, Booking {{BOOKING}}, with code Q4H7T2. Gate 12, 14.'),
        subject: 'Compensation Claim for Flight ZZ123 on 2026-11-23, Booking Reference {{BOOKING}}',
      },
    });
    expect(demo.calls.slice(before)).toHaveLength(1);
  } finally {
    asks.stop();
  }
});

it.each([
  ['control', "within the airline's control and not required for safety"],
  ['safety', "within the airline's control but required for safety"],
  ['outside', "outside the airline's control"],
  ['not_stated', 'no reason stated'],
  [null, null],
] as const)('sends plain words for the %s class', (reason, words) => {
  expect(letterFacts({ ...record, device_read: null, chosen_class: reason }).class).toBe(words);
});

it.each([
  ['a hyphen', 'This is a follow-up about my on-time arrival.', '{{SECTION}}', 'This is a follow up about my on time arrival.'],
  ['an em dash', 'My flight arrived late—please review my claim.', '{{SECTION}}', 'My flight arrived late, please review my claim.'],
  ['an en dash', 'My flight arrived late – please review my claim.', '{{SECTION}}', 'My flight arrived late, please review my claim.'],
  ['mixed case', 'My flight arrived late.', '{{Section}}', 'My flight arrived late.'],
  ['single braces', 'My flight arrived late.', '{SECTION}', 'My flight arrived late.'],
  ['square brackets', 'My flight arrived late.', '[SECTION]', 'My flight arrived late.'],
  ['plain control and safety wording', "The delay was within the airline's control and not required for safety.", '{{SECTION}}', "The delay was within the airline's control and not required for safety."],
  ['plain outside wording', "The delay was outside the airline's control.", '{{SECTION}}', "The delay was outside the airline's control."],
])('keeps a letter with %s after cleaning it', async (_name, opening, section, cleaned) => {
  const demo = core.app.demo!;
  const before = demo.calls.length;
  const asks = answerAsks(core, 'send');
  demo.scripts.push({ match: 'Write a short, polite claim letter', steps: [{ text: JSON.stringify(modelLetter(opening, section)) }] });
  try {
    const written = await writeLetter(record);
    expect(written.short).toBe(false);
    expect(fillCaseLetter(record, written.draft).body).toContain(`${cleaned} I request $700 under section 19(1).`);
    expect(demo.calls.slice(before)).toHaveLength(1);
  } finally {
    asks.stop();
  }
});

it.each([
  ['an unknown slot', modelLetter('My flight arrived late.', '{{RULE}}')],
  ['a missing slot', modelLetter('My flight arrived late.', 'the regulations')],
  ['a bare amount in place of its slot', { ...modelLetter('My flight arrived late.'), body: modelLetter('My flight arrived late.').body.replace('{{AMOUNT}}', '700') }],
  ['a stray brace', modelLetter('My flight arrived late}.')],
  ['a blank subject', { ...modelLetter('My flight arrived late. {{BOOKING}}'), subject: '   ' }],
  ['a control code in the body', modelLetter('My delay of 380 minutes was in the control class.')],
  ['a safety code in the subject', { ...modelLetter('My flight arrived late.'), subject: 'SAFETY class for {{BOOKING}}' }],
  ['an outside code in the body', modelLetter('My delay was in the outside class.')],
  ['a not_stated code in the subject', { ...modelLetter('My flight arrived late.'), subject: 'Reason not_stated for {{BOOKING}}' }],
  ['a code after class', modelLetter('The delay was class control.')],
  ['a code after class with a colon', modelLetter('The report said class: control.')],
  ['a code in parentheses', modelLetter('My flight arrived late (control).')],
  ['a code in square brackets', modelLetter('My flight arrived late [control].')],
  ['a code in single quotes', modelLetter("The report said 'safety'.")],
  ['a code in double quotes', modelLetter('The report said "outside".')],
  ['a code in curly quotes', modelLetter('The report said “outside”.')],
])('retries %s with the same request and consent', async (_name, rejected) => {
  const demo = core.app.demo!;
  const before = demo.calls.length;
  const asks = answerAsks(core, 'send');
  const accepted = modelLetter('Please review the delay on my flight.');
  demo.scripts.push({ match: 'Write a short, polite claim letter', steps: [rejected, accepted].map((value) => ({ text: JSON.stringify(value) })) });
  try {
    expect(await writeLetter(record)).toEqual({ draft: accepted, short: false });
    const calls = demo.calls.slice(before);
    expect(calls.map((call) => call.prompt)).toEqual([calls[0]?.prompt, calls[0]?.prompt]);
    expect(asks.seen).toEqual(['f6_letter']);
  } finally {
    asks.stop();
    demo.scripts.splice(0);
  }
});

it.each([
  [modelLetter('Please reply to my first request.', '{RULE}'), modelLetter('Please reply to my second request.', '[RULE]')],
  [modelLetter('My delay was in the control class.'), modelLetter('My delay was in the safety class.')],
])('uses only the built in letter when both drafts fail (%#)', async (first, second) => {
  const demo = core.app.demo!;
  const before = demo.calls.length;
  const asks = answerAsks(core, 'send');
  const steps = [first, second, modelLetter('Please review my claim.')];
  demo.scripts.push({ match: 'Write a short, polite claim letter', steps: steps.map((value) => ({ text: JSON.stringify(value) })) });
  try {
    expect(await writeLetter(record)).toEqual({ draft: null, short: true });
    expect(demo.calls.slice(before)).toHaveLength(2);
    expect(asks.seen).toEqual(['f6_letter']);
  } finally {
    asks.stop();
    demo.scripts.splice(0);
  }
});

it('uses plain words for the short letter notice', () => {
  expect(strings['letter.short']).toBe('The app wrote a short letter for you.');
});
