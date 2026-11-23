import { expect, it } from 'vitest';
import * as cases from '../../src/data/cases';
import * as features from '../../src/ai/features';
import { fillLetter } from '../../../shared/logic/letter';
import { remindersIcs } from '../../../shared/logic/ics';

const quote = 'Crew scheduling error';
const draft = cases.draftCase('sample', '2026-11-23T12:00:00.000Z');
const flight = {
  ...draft, flight_no: 'ZZ123', incident_date: '2026-11-23',
  sched_arrival: '2026-11-23T11:00:00-05:00', actual_arrival: '2026-11-23T17:20:00-05:00',
  carrier_size: 'large', told_days_before: '14_or_less', notice_text: quote,
  device_read: { class: 'control', quote, side: 'device', model: 'device', at: draft.created_at },
} as cases.CaseRecord;

it('keeps blank draft fields out of arrival math and the claim date', () => {
  expect(cases.caseVerdict(draft)).toMatchObject({ minutes: null, deadline: null });
});

it('does not calculate compensation when the flight number or incident date is missing', () => {
  expect(cases.caseVerdict({ ...flight, flight_no: null }).amount).toBeNull();
  expect(cases.caseVerdict({ ...flight, incident_date: null }).amount).toBeNull();
});

it('uses the saved times and reason for compensation and the deadline', () => {
  const result = cases.caseVerdict(flight);
  expect(result).toMatchObject({
    minutes: 380, amount: { amounts: [700] }, deadline: { date: '2027-11-22' },
  });
  const letter = fillLetter(null, {
    NAME: 'Sample Person', BOOKING: 'Q4H7T2',
    AMOUNT: '$' + result.amount!.amounts[0], SECTION: result.amount!.section,
  });
  expect(letter.canExport && letter.body.includes('$700')).toBe(true);
  expect(remindersIcs({ caseId: flight.id, claimBy: result.deadline!.date, generatedAt: draft.created_at }))
    .toContain('DTSTART;VALUE=DATE:20271122');
});

it('requires a choice if readers differ and shows one reading when they agree', () => {
  const cloud = { ...flight.device_read!, side: 'cloud' as const };
  expect(cases.caseVerdict({ ...flight, cloud_read: cloud })).toMatchObject({ comparison: 'agree' });
  const differ = { ...flight, cloud_read: { ...cloud, class: 'safety' as const } };
  expect(cases.caseVerdict(differ)).toMatchObject({ comparison: 'differ', amount: null });
  expect(cases.caseVerdict({ ...differ, chosen_class: 'control' })).toMatchObject({ amount: { amounts: [700] } });
});

it('removes personal lines before building the input to either reader', () => {
  const record = { ...flight, booking_ref: 'Q4H7T2', passenger_names: ['Sample Person'] };
  const clean = cases.scrubNotice('Sample Person\nQ4H7T2\nBooking code ABCDEF\n' + quote, record);
  expect(clean).toBe(quote);
});

it('sets both readers up to reject answers outside the reason schema', () => {
  expect(features.features.filter((entry) => entry.schemaId === 'ai/f1b_reason.schema.json')
    .map((entry) => entry.mode)).toEqual(['PREFER_ON_DEVICE', 'ONLY_IN_CLOUD']);
});
