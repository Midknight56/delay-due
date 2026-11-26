import { plainAnswer } from '@kit';
import { fillLetter, type LetterDraft } from '@shared/logic/letter';
import { checkRead } from '@shared/logic/quote';
import prompt from '@shared/prompts/f6_letter.txt?raw';
import { app, askUp, cloudOpen } from '../app/core';
import { caseVerdict, rulePack, scrubNotice, type CaseRecord } from '../data/cases';
import { letterFeature } from './features';

export function letterFacts(record: CaseRecord) {
  const verdict = caseVerdict(record);
  const read = verdict.read;
  const quote = read && scrubNotice(read.quote, record);
  return {
    flight_no: record.flight_no,
    date: record.incident_date,
    delay_minutes: verdict.minutes,
    class: verdict.reason,
    quote: quote && read && checkRead({ ...read, quote }, scrubNotice(record.notice_text, record)).ok ? quote : null,
    amount: verdict.amount?.amounts.length === 1 ? verdict.amount.amounts[0]! : null,
    sections: verdict.amount ? [verdict.amount.section] : [],
    pack_name: rulePack().name,
  };
}

export function fillCaseLetter(record: CaseRecord, draft: LetterDraft | null) {
  const { amount } = caseVerdict(record);
  const value = amount?.amounts.length === 1 ? amount.amounts[0]! : null;
  return fillLetter(draft, {
    NAME: record.passenger_names?.map((name) => name.trim()).filter(Boolean).join(', '),
    BOOKING: record.booking_ref?.trim(),
    AMOUNT: value == null ? null : '$' + value.toLocaleString('en-CA'),
    SECTION: amount?.section,
  });
}

/** The Verdict says no amount (the class pays nothing), so no letter asks for one. */
export const letterHasNoAmount = (record: CaseRecord) => caseVerdict(record).amount?.amounts.length === 0;

export function noLetterSlots(letter: LetterDraft) {
  return !/[{}]/.test(letter.subject + letter.body);
}

export function letterExportable(letter: LetterDraft) {
  return !!(letter.subject.trim() && letter.body.trim()) && noLetterSlots(letter);
}

/** A fact's own name (pack_name, flight_no) copied into the letter. No real letter has a word with an underscore. */
const factName = /\b[a-z]+_[a-z_]+\b/i;

export type WrittenLetter ={ draft: LetterDraft | null; short: boolean };

export async function writeLetter(record: CaseRecord, signal?: AbortSignal): Promise<WrittenLetter> {
  const { hybrid, store } = app;
  const short = { draft: null, short: true };
  const canSend = () => store === app.store && app.state.online && cloudOpen() && !signal?.aborted;
  if (!canSend() || !hybrid.config.modelList('cloud_models_heavy').length) return short;
  const input = { prompt: prompt.trimEnd().replace('{facts}', () => JSON.stringify(letterFacts(record))) };
  try {
    await hybrid.preview.assertClean?.(input.prompt);
    if (!canSend()) return short;
    const detail = hybrid.router.describe(letterFeature, input, { mode: 'ONLY_IN_CLOUD' });
    if (await askUp({ ...detail, canRemember: false }) !== 'send' || !canSend()) return short;
    const answer = await hybrid.router.run<LetterDraft>('f6_letter', input, {
      mode: 'ONLY_IN_CLOUD', consentGiven: true, stepDown: false, ...(signal ? { signal } : {}),
    });
    if (!canSend() || answer.source !== 'cloud' || !answer.value) return short;
    // The letter is shown and sent as written: a model's markdown marks go, so what is drawn is what is sent.
    const value: LetterDraft = { subject: plainAnswer(answer.value.subject), body: plainAnswer(answer.value.body) };
    const checked = fillLetter(value, { NAME: 'Name', BOOKING: 'Booking', AMOUNT: 'Amount', SECTION: 'Section' });
    const text = checked.subject + '\n' + checked.body;
    if (!checked.canExport || !letterExportable(checked) ||
      /\p{L}\s*[\u2010-\u2015-]\s*\p{L}/u.test(text) || factName.test(text)) return short;
    return { draft: value, short: false };
  } catch {
    return short;
  }
}
