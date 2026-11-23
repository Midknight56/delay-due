import { expect, it } from 'vitest';
import pack from '../../../shared/rules/ca-appr.json';
import { remindersIcs } from '../../../shared/logic/ics';
import * as quotes from '../../../shared/logic/quote';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { replay } from '../../src/data/journal';
import { createMemoryRemote } from '../../src/data/syncRemote';
import * as cases from '../../src/data/cases';
import { readTariffFile } from '../../src/data/tariffFile';

const stamp = '2026-02-12T15:00:00.000Z';

async function openCase() {
  const store = createMemoryOwnerStore('local/evidence');
  const repo = createRepo({ store, now: () => stamp });
  const workspace = await repo.createWorkspace({ name: 'My delays' });
  const record = await repo.createCase(workspace.id);
  return { repo, record, workspace, store };
}

it('saves dated evidence and sends only the event fields to a second device', async () => {
  const { repo, record, workspace, store } = await openCase();
  const photo = new Blob(['private-image-bytes'], { type: 'image/png' });
  await repo.addEvidence(workspace.id, record.id, '2026-02-12', 'Gate board', photo);
  await repo.addEvidence(workspace.id, record.id, '2026-02-15', 'Boarding announced');
  const events = repo.snap().evidence;
  expect(events.map(({ text }) => text)).toEqual(['Boarding announced', 'Gate board']);
  expect(await repo.evidencePhoto(events[1]!)).toBeInstanceOf(Blob);
  const remote = createMemoryRemote();
  expect((await replay(store, remote, { canSync: () => true })).denied).toBe(0);
  const rows = [...remote.docs].filter(([path]) => path.includes('/events/'))
    .map(([path, value]) => ({ path, value }));
  expect(rows).toHaveLength(2);
  expect(rows.find(({ value }) => value.kind === 'photo')?.value).toEqual({
    id: events[1]!.id, case_id: record.id, kind: 'photo', at: events[1]!.at, text: 'Gate board',
  });
  const second = createRepo({ store: createMemoryOwnerStore('local/second') });
  await second.pullTree({ workspace, children: rows });
  expect(second.snap().evidence.map(({ text }) => text)).toEqual(['Boarding announced', 'Gate board']);
  expect(await second.evidencePhoto(second.snap().evidence[1]!)).toBeUndefined();
});

it('uses receipt across a month end, shows due states, and exports the logic output', () => {
  const record = { ...cases.draftCase('case-a', stamp), incident_date: '2025-03-30', sent_on: '2026-01-20', received_on: '2026-01-31' };
  const soon = cases.caseReminders(record, '2026-02-16');
  expect(soon).toMatchObject({ claim: '2026-03-29', answer: '2026-03-02', state: 'soon' });
  expect(cases.caseReminders(record, '2026-03-03').state).toBe('overdue');
  expect(cases.caseReminders({ ...record, received_on: null }, '2026-01-20').answer).toBe('2026-02-19');
  expect(cases.caseReminders(cases.draftCase('case-a', stamp), '2026-02-16').state).toBe('none');
  expect(cases.caseReminders({ ...record, incident_date: '2028-02-29' }, '2028-03-01')).toMatchObject({
    claim: '2029-02-27', claimLeapAdjusted: true,
  });
  expect(cases.caseCalendar(record, stamp)).toBe(remindersIcs({
    caseId: record.id, claimBy: soon.claim!, answerDue: soon.answer, generatedAt: stamp,
  }));
});

it('marks sent and answered in order, keeping the original receipt default editable', async () => {
  const { repo, record, workspace } = await openCase();
  expect(await repo.saveReminder(workspace.id, record.id, 'sent', '2026-01-20')).toBe(false);
  await repo.putDomainRecord(`workspaces/${workspace.id}/cases/${record.id}`, {
    ...record, flight_no: 'ZZ123', incident_date: '2025-04-15',
    sched_arrival: '2025-04-15T10:00:00Z', actual_arrival: '2025-04-15T13:00:00Z',
  });
  await repo.saveReminder(workspace.id, record.id, 'sent', '2026-01-20');
  expect(repo.snap().cases[0]).toMatchObject({ state: 'sent', sent_on: '2026-01-20', received_on: '2026-01-20', revision: 2 });
  await repo.saveReminder(workspace.id, record.id, 'received', '2026-01-31');
  await repo.saveReminder(workspace.id, record.id, 'answered', '2026-02-04');
  expect(repo.snap().cases[0]).toMatchObject({ state: 'answered', received_on: '2026-01-31', answered_on: '2026-02-04', revision: 4 });
  expect(await repo.saveReminder(workspace.id, record.id, 'received', '2026-02-05')).toBe(false);
  expect(await repo.saveReminder(workspace.id, record.id, 'received', '2026-01-29')).toBe(true);
  expect(repo.snap().cases[0]).toMatchObject({ state: 'answered', received_on: '2026-01-29', revision: 5 });
});

it('lists all source rows and drops and counts words missing from a tariff', () => {
  expect(cases.rulePack().rules).toEqual(pack.rules);
  expect(cases.rulePack().rules).toHaveLength(12);
  expect(quotes.checkTariffCards('Keep the receipt. Bring your ticket.', [
    { topic: 'Receipts', quote: 'Keep the receipt.', page: 1 },
    { topic: 'Fees', quote: 'Pay a fee.', page: 2 },
    { topic: 'Tickets', quote: 'bring your ticket.', page: 3 },
    { topic: '', quote: '', page: null },
  ])).toEqual({ cards: [{ topic: 'Receipts', quote: 'Keep the receipt.', page: 1 }], dropped: 3 });
  expect(quotes.checkTariffCards('\fKeep the receipt.', [
    { topic: 'Receipts', quote: 'Keep the receipt.', page: 1 },
    { topic: 'Heading', quote: '[Page 2]', page: 2 },
  ], true)).toEqual({ cards: [{ topic: 'Receipts', quote: 'Keep the receipt.', page: 2 }], dropped: 1 });
});

it('reads only the text from a plain text tariff file', async () => {
  const file = new File(['Keep the receipt.'], 'terms.txt', { type: 'text/plain' });
  expect(await readTariffFile(file)).toEqual({ text: 'Keep the receipt.', sourceName: 'terms.txt', paged: false });
});
