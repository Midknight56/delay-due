import defaults from '@shared/tables/case_defaults.json';
import personalCodes from '@shared/tables/personal_codes.json';
import capsTable from '@shared/tables/caps_words.json';
import { amountFor, type AmountInput } from '@shared/logic/amount';
import { delayMinutes } from '@shared/logic/delay';
import { compareReads } from '@shared/logic/compare';
import { personalHit } from '@shared/logic/personalScan';
import { checkRead } from '@shared/logic/quote';
import pack from '@shared/rules/ca-appr.json';
import { parseDay } from '@shared/logic/calendarDay';
import { answerDue, claimBy } from '@shared/logic/dates';
import { remindersIcs } from '@shared/logic/ics';
import type { DomainRecord } from './schemas';

export type CaseState = 'draft' | 'verdict' | 'sent' | 'answered';
export const classes = ['control', 'safety', 'outside', 'not_stated'] as const;
export type ReasonClass = typeof classes[number];
export type Reason = { class: ReasonClass; quote: string };
export type CaseRead = Reason & { side: 'device' | 'cloud'; model: string; at: string };

export interface CaseRecord extends DomainRecord {
  id: string;
  flight_no: string | null;
  incident_date: string | null;
  sched_arrival: string | null;
  actual_arrival: string | null;
  incident_type: AmountInput['incidentType'];
  carrier_size: AmountInput['carrierSize'];
  told_days_before: AmountInput['toldDaysBefore'];
  chose_refund: boolean;
  booking_ref?: string | null;
  passenger_names?: string[] | null;
  notice_text: string;
  device_read: CaseRead | null;
  cloud_read: CaseRead | null;
  chosen_class: ReasonClass | null;
  state: CaseState;
  created_at: string;
  sent_on: string | null;
  received_on: string | null;
  answered_on: string | null;
  revision: number;
}

export function draftCase(id: string, stamp: string): CaseRecord {
  return { ...defaults.draft, id, state: 'draft', created_at: stamp, updated_at: stamp } as CaseRecord;
}

const flightFields = ['flight_no', 'incident_date', 'sched_arrival', 'actual_arrival'] as const;

export function missingVerdictFields(record: CaseRecord) {
  return flightFields.filter((field) => record[field] === null &&
    (field !== 'actual_arrival' || record.incident_type !== 'cancellation'));
}

export function caseVerdict(record: CaseRecord) {
  const { sched_arrival: scheduled, actual_arrival: actual, incident_date: date } = record;
  const minutes = scheduled && actual ? delayMinutes(scheduled, actual) : null;
  const deadline = date ? claimBy(date) : null;
  const device = record.device_read;
  const cloud = record.cloud_read;
  const comparison = device ? compareReads(device, cloud).status : null;
  const reason = record.chosen_class ?? (comparison === 'differ' ? null : (device ?? cloud)?.class ?? null);
  const read = [device, cloud].find((candidate) => candidate?.class === reason);
  const ready = missingVerdictFields(record).length === 0 && (minutes !== null || actual === null);
  const amount = reason && ready ? amountFor({
    minutes, carrierSize: record.carrier_size, toldDaysBefore: record.told_days_before,
    choseRefund: record.chose_refund, chosenClass: reason, incidentType: record.incident_type,
  }) : null;
  return { minutes, deadline, comparison, reason, read, amount };
}

export function daysLeft(record: CaseRecord, today: string) {
  const date = record.incident_date;
  const deadline = date && claimBy(date);
  return deadline ? Math.round((Date.parse(deadline.date) - Date.parse(today)) / 86_400_000) : null;
}

const privateLabel = /\b(?:booking|reservation|confirmation)\s*(?:ref(?:erence)?|code|number|id|#)|\b(?:passenger(?:\s+names?)?\s*[:#-]|(?:travell?er|full|given|first|last)\s+name\b|name\s*:|PNR\b)|^\s*(?:dear|hello|hi|greetings|attention|attn)\b/i;
const codeRules = personalCodes.map(({ pattern, allow }) => ({
  // An allow entry must match the whole code, as in the kit's send scan, never a part of it.
  pattern: new RegExp(pattern, 'gu'), allow: allow.map((entry) => new RegExp(`^(?:${entry})$`, 'u')),
}));
// The shared code table matches without case (as the kit does), so it lets every 6 letter word pass. A booking code
// can be 6 capital letters, so here a 6 letter word in capitals counts as a code unless it is a common capital word.
const capsCode = /\b[A-Z]{6}\b/gu;
const capsWords = new Set<string>(capsTable);
const nameLine =/^\p{Lu}[\p{Ll}'â€™-]+(?: +\p{Lu}[\p{Ll}'â€™-]+)+(?:[,.])?$/u;
const normalize = (value: string) => value.normalize('NFKC').replace(/\s+/gu, ' ').trim();

const lineKept = (scan: string) => !personalHit(scan, []) && !privateLabel.test(scan) &&
  !nameLine.test(scan) && ![...scan.matchAll(capsCode)].some(([word]) => !capsWords.has(word)) &&
  !codeRules.some(({ pattern, allow }) =>
    [...scan.matchAll(pattern)].some(([value]) => !allow.some((safe) => safe.test(value))));
const escapeRegex = (value: string) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const hasWord = /[\p{L}\p{N}]/u;
// Separators left at the edge of a piece by a cut ("Mira Venn - Crew"); full stops and quote marks stay.
const edgeMarks = /^[\s,;:|/\u2010-\u2015-]+|[\s,;:|/\u2010-\u2015-]+$/gu;

export function scrubNotice(text: string, record: Pick<CaseRecord, 'booking_ref' | 'passenger_names'>): string {
  const code = normalize(record.booking_ref ?? '');
  const names = (record.passenger_names ?? []).map(normalize).filter(Boolean);
  const own = [code, ...names, ...names.flatMap((name) => name.split(' ').filter((word) => word.length >= 2))]
    .filter(Boolean).sort((a, b) => b.length - a.length);
  // The case's own code and name words are cut out at word ends only (a name "Al" leaves "Alpha"), and the line is
  // split at each cut. A photo copy can put the whole notice on one line; before, that line was dropped whole and
  // the reason went with it. A cut is a line break, and both readers' quotes must match the raw text, so a quote
  // cannot join words from both sides of a cut.
  const cut = own.length ? new RegExp(`(?<![\\p{L}\\p{N}])(?:${own.map((v) => escapeRegex(v).replace(/ /g, '\\s+')).join('|')})(?![\\p{L}\\p{N}])`, 'giu') : null;
  return text.split(/\r\n|[\n\r\u0085\u2028\u2029]/u).flatMap((line) => {
    const scan = normalize(line);
    const pieces = cut ? scan.split(cut).map((piece) => piece.replace(edgeMarks, '')).filter((piece) => hasWord.test(piece)) : [scan];
    // The code inside a longer word is never cut: that line is dropped whole, as every line with it was before.
    if (code && pieces.some((piece) => piece.toLowerCase().includes(code.toLowerCase()))) return [];
    if (pieces.length === 1 && pieces[0] === scan) return lineKept(scan) ? [line] : [];
    return pieces.filter(lineKept);
  }).join('\n').trim();
}

/** A reader's answer counts only if its quote is the raw notice words, then passes the shared check. */
export function checkReasonRead(answer: Reason, text: string) {
  return text.includes(answer.quote) ? checkRead(answer, text) : { ok: false as const, reason: 'Quote was not copied exactly.' };
}

/** Restore line breaks only when the same words identify one original span. */
export function restoreNoticeQuote(answer: Reason, text: string, originalNotice: string): Reason {
  if (!answer.quote.trim() || text.includes(answer.quote)) return answer;
  const words = answer.quote.trim().split(/[ \t\r\n]+/);
  const escaped = words.map(word => word.replace(/[.*+?^\${}()|[\]\\]/g, '\\$&'));
  const source = originalNotice.replace(/\r\n|[\r\u0085\u2028\u2029]/g, '\n');
  const matches = [...source.matchAll(new RegExp('(?=(' + escaped.join('[ \\t\\r\\n]+') + '))', 'g'))];
  const quote = matches.length === 1 ? matches[0]?.[1] : undefined;
  return quote && quote.includes('\n') && text.includes(quote) ? { ...answer, quote } : answer;
}

/** Recheck old notices whenever a case is saved or prepared for sync. */
export function cleanCaseNotice(record: CaseRecord): CaseRecord {
  const notice_text = scrubNotice(record.notice_text, record);
  const cleanRead = (read: CaseRead | null) =>
    read && scrubNotice(read.quote, record) === read.quote.trim() && checkRead(read, notice_text).ok ? read : null;
  return { ...record, notice_text, device_read: cleanRead(record.device_read), cloud_read: cleanRead(record.cloud_read),
    chosen_class: notice_text === record.notice_text ? record.chosen_class : null };
}

export const rulePack = () => pack;

export type ReminderEdit = 'sent' | 'received' | 'answered';

function deadlines(record: CaseRecord) {
  const incident = record.incident_date;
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
  if (edit === 'sent') {
    return record.sent_on || missingVerdictFields(record).length
      ? null : { sent_on: date, received_on: date, state: 'sent' };
  }
  if (!record.sent_on || date < record.sent_on) return null;
  return date < (record.received_on ?? record.sent_on) ? null : { answered_on: date, state: 'answered' };
}
