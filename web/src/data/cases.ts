import defaults from '@shared/tables/case_defaults.json';
import pack from '@shared/rules/ca-appr.json';
import { parseDay } from '@shared/logic/calendarDay';
import { answerDue, claimBy } from '@shared/logic/dates';
import { remindersIcs } from '@shared/logic/ics';
import type { DomainRecord } from './schemas';

export type CaseState = 'draft' | 'verdict' | 'sent' | 'answered';

export interface CaseRecord extends DomainRecord {
  id: string;
  flight_no: string;
  incident_date: string;
  state: CaseState;
  created_at: string;
  sent_on: string | null;
  received_on: string | null;
  answered_on: string | null;
  revision: number;
}

export function draftCase(id: string, stamp: string): CaseRecord {
  return { ...defaults.draft, id, state: 'draft', created_at: stamp, updated_at: stamp };
}

export function caseFlight(record: CaseRecord): string | null {
  return record.flight_no === defaults.draft.flight_no ? null : record.flight_no;
}

export function caseDate(record: CaseRecord): string | null {
  return record.incident_date === defaults.draft.incident_date ? null : record.incident_date;
}

export const rulePack = () => pack;

export type ReminderEdit = 'sent' | 'received' | 'answered';

function deadlines(record: CaseRecord) {
  const incident = caseDate(record);
  const claim = incident ? claimBy(incident) : null;
  const received = record.received_on ?? record.sent_on;
  return { claim: claim?.date ?? null, claimLeapAdjusted: claim?.leapDayAdjusted ?? false, answer: received ? answerDue(received) : null };
}

export function caseReminders(record: CaseRecord, today: string) {
  const due = deadlines(record);
  const { claim, answer } = due;
  const pending = [record.sent_on ? null : claim, record.answered_on ? null : answer];
  const start = parseDay(today)?.getTime() ?? NaN;
  const days = Math.min(...pending.flatMap((date) => date
    ? [(parseDay(date)!.getTime() - start) / 86_400_000] : []));
  const state = days < 0 ? 'overdue' : days <= 14 ? 'soon' : 'none';
  return { ...due, state } as const;
}

export function caseCalendar(record: CaseRecord, generatedAt: string) {
  const { claim, answer } = deadlines(record);
  return remindersIcs({ caseId: record.id, claimBy: claim, answerDue: answer, generatedAt });
}

export function reminderChange(record: CaseRecord, edit: ReminderEdit, date: string): Partial<CaseRecord> | null {
  if (!parseDay(date)) return null;
  if (edit === 'received') {
    return record.sent_on && date >= record.sent_on && (!record.answered_on || date <= record.answered_on)
      ? { received_on: date } : null;
  }
  if (record.answered_on || record.state === 'answered') return null;
  if (edit === 'sent') return record.sent_on ? null : { sent_on: date, received_on: date, state: 'sent' };
  if (!record.sent_on || date < record.sent_on) return null;
  return date < (record.received_on ?? record.sent_on) ? null : { answered_on: date, state: 'answered' };
}
