import { plainAnswer } from '@kit';
import { fillLetter, type LetterDraft } from '@shared/logic/letter';
import { checkRead } from '@shared/logic/quote';
import prompt from '@shared/prompts/f6_letter.txt?raw';
import words from '@shared/tables/strings.domain.en.json';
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
    class: verdict.reason === 'control' ? words['letter.class_control']
      : verdict.reason ? words[`verdict.class_${verdict.reason}`] : null,
    quote: quote && read && checkRead({ ...read, quote }, scrubNotice(record.notice_text, record)).ok ? quote : null,
    amount: verdict.amount?.amounts.length === 1 ? verdict.amount.amounts[0]! : null,
    sections: verdict.amount ? [verdict.amount.section] : [],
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

/** A fact's own name (such as flight_no) copied into the letter. */
const factName = /\b[a-z]+_[a-z_]+\b/i;
const classWord = '(?:control|safety|outside)';
const codeStart = String.raw`(?<![\p{L}\p{M}\p{N}_])`;
const codeEnd = String.raw`(?![\p{L}\p{M}\p{N}_])`;
const classCode = new RegExp([
  'not_stated',
  String.raw`${codeStart}${classWord}\s+class${codeEnd}`,
  String.raw`${codeStart}class(?:\s+|\s*:\s*)${classWord}${codeEnd}`,
  String.raw`\(\s*${classWord}\s*\)`,
  String.raw`\[\s*${classWord}\s*\]`,
  String.raw`\{\s*${classWord}\s*\}`,
  String.raw`'\s*${classWord}\s*'`,
  String.raw`"\s*${classWord}\s*"`,
  String.raw`‘\s*${classWord}\s*’`,
  String.raw`“\s*${classWord}\s*”`,
].join('|'), 'iu');
const knownSlot = /\{\{(NAME|BOOKING|AMOUNT|SECTION)\}\}|\{(NAME|BOOKING|AMOUNT|SECTION)\}|\[(NAME|BOOKING|AMOUNT|SECTION)\]/gi;
const bracketedSlot = /\[[A-Z][A-Z0-9_]*\]/;
const tokenEdge = String.raw`(?:[\p{L}\p{M}\p{N}]|\{\{[A-Z]+\}\})`;
const dashChar = String.raw`[\u2010-\u2015-]`;
const space = String.raw`[\p{Z}\s\uFEFF]`;
const spacedDash = new RegExp(`(${tokenEdge})(?:${space}+${dashChar}${space}*|${dashChar}${space}+)(?=${tokenEdge})`, 'gu');
const wordDash = /(\p{L}|\{\{[A-Z]+\}\})\s*([\u2010-\u2015-])\s*(?=\p{L}|\{\{[A-Z]+\}\})/gu;

function cleanLetterText(text: string) {
  return plainAnswer(text)
    .replace(knownSlot, (_, double, single, square) => '{{' + (double ?? single ?? square).toUpperCase() + '}}')
    .replace(spacedDash, '$1, ')
    .replace(wordDash, (_, left, dash) => left + (/[\u2013-\u2015]/u.test(dash) ? ', ' : ' '));
}

function checkedLetter(answer: LetterDraft): LetterDraft | null {
  const draft = { subject: cleanLetterText(answer.subject), body: cleanLetterText(answer.body) };
  const filled = fillLetter(draft, { NAME: 'Name', BOOKING: 'Booking', AMOUNT: 'Amount', SECTION: 'Section' });
  const text = filled.subject + '\n' + filled.body;
  return filled.canExport && letterExportable(filled) && !bracketedSlot.test(text) && !factName.test(text) &&
    !classCode.test(filled.subject) && !classCode.test(filled.body) &&
    !/\p{L}\s*[\u2010-\u2015-]\s*\p{L}/u.test(text) ? draft : null;
}

export type WrittenLetter = { draft: LetterDraft | null; short: boolean; edited?: LetterDraft };

export async function writeLetter(record: CaseRecord, signal?: AbortSignal): Promise<WrittenLetter> {
  const { hybrid, store } = app;
  const short = { draft: null, short: true };
  const canSend = () => store === app.store && app.state.online && cloudOpen() && !signal?.aborted;
  if (!canSend() || !hybrid.config.modelList('cloud_models_heavy').length) return short;
  const input = {
    prompt: prompt.trimEnd()
      .replace('{rulePackName}', () => rulePack().name)
      .replace('{facts}', () => JSON.stringify(letterFacts(record))),
  };
  try {
    await hybrid.preview.assertClean?.(input.prompt);
    if (!canSend()) return short;
    const detail = hybrid.router.describe(letterFeature, input, { mode: 'ONLY_IN_CLOUD' });
    if (await askUp({ ...detail, canRemember: false }) !== 'send' || !canSend()) return short;
    for (let attempt = 0; attempt < 2 && canSend(); attempt++) {
      const answer = await hybrid.router.run<LetterDraft>('f6_letter', input, {
        mode: 'ONLY_IN_CLOUD', consentGiven: true, stepDown: false, ...(signal ? { signal } : {}),
      });
      if (!canSend()) return short;
      const draft = answer.source === 'cloud' && answer.value ? checkedLetter(answer.value) : null;
      if (draft) return { draft, short: false };
    }
  } catch {
    return short;
  }
  return short;
}
