import { useEffect, useRef, useState } from 'preact/hooks';
import type { LetterDraft } from '@shared/logic/letter';
import { fillCaseLetter, letterExportable, letterHasNoAmount, noLetterSlots, writeLetter, type WrittenLetter } from '../ai/letter';
import { app, guarded, useApp } from '../app/core';
import { todayIso } from '../app/format';
import type { CaseRecord } from '../data/cases';
import { BottomAction, Button, Field, Reading, t } from '../ui/parts';
import { Icon } from '../ui/frame';
import { verdictAmount, verdictMissingLine } from './S07Verdict';
import { displayDay } from './S08Evidence';
import { DateAction } from './S10Reminders';

const missingSlots = {
  NAME: ['letter.missing_name', 'flight'],
  BOOKING: ['letter.missing_booking', 'flight'],
  AMOUNT: ['letter.missing_amount', 'verdict'],
  SECTION: ['letter.missing_section', 'verdict'],
} as const;
const slotLabels = {
  NAME: 'letter.slot_name',
  BOOKING: 'letter.slot_booking',
  AMOUNT: 'letter.slot_amount',
  SECTION: 'letter.slot_section',
} as const;
const showSlots = (text: string) => text.replace(/\{\{([^{}\r\n]*)\}\}/g,
  (_, slot: string) => '[' + t(slotLabels[slot as keyof typeof slotLabels] ?? 'letter.slot_other') + ']');
type FixSheet = 'flight' | 'verdict';

/** The Case row line for Letter after Write: the first thing to add, else the letter's subject. */
export function writtenLetterLine(record: CaseRecord, written: WrittenLetter) {
  const filled = fillCaseLetter(record, written.draft);
  const slot = filled.unfilledSlots[0];
  if (slot !== undefined) return { line: t(missingSlots[slot as keyof typeof missingSlots]?.[0] ?? 'letter.missing_other'), ready: false };
  const letter = written.edited ?? filled;
  return { line: letter.subject, ready: filled.canExport && letterExportable(letter) };
}

function printLetter(letter: LetterDraft) {
  const page = window.open('', '_blank');
  if (!page) return false;
  page.opener = null;
  const doc = page.document;
  doc.documentElement.lang = 'en';
  doc.title = t('case.letter');
  const style = doc.createElement('style');
  style.textContent = 'body{font-family:system-ui,sans-serif}h1,p{white-space:pre-wrap;overflow-wrap:anywhere}';
  doc.head.append(style);
  const subject = doc.createElement('h1');
  subject.textContent = letter.subject;
  const body = doc.createElement('p');
  body.textContent = letter.body;
  doc.body.replaceChildren(subject, body);
  page.print();
  return true;
}

export function LetterSheet({ record, open, written, onWritten }: {
  record: CaseRecord; open: (sheet: FixSheet) => void; written?: WrittenLetter; onWritten: (value: WrittenLetter) => void;
}) {
  const { snap } = useApp();
  const owner = app.store;
  const [edited, setEdited] = useState<LetterDraft>();
  const [editing, setEditing] = useState(false);
  const [writing, setWriting] = useState(false);
  const [saving, setSaving] = useState(false);
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const request = useRef<AbortController | null>(null);
  useEffect(() => () => request.current?.abort(), []);

  const filled = written && fillCaseLetter(record, written.draft);
  const letter = edited ?? written?.edited ?? filled;
  const ready = !writing && filled?.canExport && letter && letterExportable(letter);
  const fixes = new Set<FixSheet>();
  const missing = filled?.unfilledSlots.map((slot) => {
    const problem = missingSlots[slot as keyof typeof missingSlots];
    if (!problem) return 'letter.missing_other';
    fixes.add(problem[1]);
    return problem[0];
  }) ?? [];
  const flightMissing = verdictMissingLine(record);
  const noAmount = letterHasNoAmount(record);

  async function write() {
    if (writing) return;
    const controller = new AbortController();
    request.current = controller;
    setWriting(true);
    setError('');
    setStatus('');
    try {
      const value = await writeLetter(record, controller.signal);
      if (owner !== app.store || controller.signal.aborted) return;
      onWritten(value);
      setEdited(undefined);
      setEditing(false);
    } finally {
      if (!controller.signal.aborted) setWriting(false);
    }
  }

  async function exportLetter(action: 'copy' | 'share' | 'print') {
    if (!ready || !letter || owner !== app.store) return;
    setStatus('');
    setError('');
    try {
      if (action === 'copy') {
        await navigator.clipboard.writeText(letter.subject + '\n\n' + letter.body);
        setStatus('letter.copied');
      } else if (action === 'share') {
        if (!navigator.share) {
          setError('letter.share_unavailable');
          return;
        }
        await navigator.share({ title: letter.subject, text: letter.body });
      } else if (!printLetter(letter)) {
        setError('letter.print_failed');
      }
    } catch (error) {
      if (!(action === 'share' && error instanceof DOMException && error.name === 'AbortError')) {
        setError(`letter.${action}_failed`);
      }
    }
  }

  async function markSent(day: string) {
    if (saving || !snap.workspace || owner !== app.store) return;
    setSaving(true);
    try {
      const saved = await guarded(() => app.repo.saveReminder(snap.workspace!.id, record.id, 'sent', day));
      setError(saved ? '' : 'reminders.save_failed');
    } finally {
      setSaving(false);
    }
  }

  return <div class="stack letter-form">
    {/* With no amount on the Verdict, no claim letter: say so, with the way to the Verdict. */}
    {noAmount && <>
      <p class="flush">{verdictAmount(record)}</p>
      <div class="row-btns"><Button onClick={() => open('verdict')}>{t('letter.open_verdict')}</Button></div>
    </>}
    {!noAmount && <div class="letter-write">
      <Button disabled={writing} onClick={() => void write()}><Icon name="edit_note" />{t('letter.write')}</Button>
      {written?.short && !writing && <p role="status" class="small flush">{t('letter.short')}</p>}
    </div>}
    {writing && <Reading word="letter.writing" />}
    {letter && !noAmount && <>
      <Field id="letter-subject" label={t('letter.subject')}>
        <input id="letter-subject" class="input" value={filled?.canExport ? letter.subject : showSlots(letter.subject)} readOnly={!editing || writing}
          onInput={(event) => setEdited({ ...letter, subject: event.currentTarget.value })} />
      </Field>
      <Field id="letter-body" label={t('letter.body')}>
        <textarea id="letter-body" class="input" rows={9} value={filled?.canExport ? letter.body : showSlots(letter.body)} readOnly={!editing || writing}
          onInput={(event) => setEdited({ ...letter, body: event.currentTarget.value })} />
      </Field>
      {[...new Set(missing)].map((key) => <p class="small flush" key={key}>{t(key)}</p>)}
      {filled?.canExport && !noLetterSlots(letter) && <p class="small flush">{t('letter.missing_other')}</p>}
      <div class="row-btns letter-actions">
        {[...fixes].map((sheet) => <Button key={sheet} onClick={() => open(sheet)}>{t(`letter.open_${sheet}`)}</Button>)}
        <Button disabled={!filled?.canExport || writing} onClick={() => {
          if (editing && written && edited && owner === app.store) {
            onWritten({ ...written, edited });
            setEdited(undefined);
          }
          setEditing(!editing);
        }}>
          <Icon name={editing ? 'check' : 'edit'} />{t(editing ? 'common.done' : 'letter.edit')}
        </Button>
        <Button disabled={!ready} onClick={() => void exportLetter('copy')}><Icon name="content_copy" />{t('letter.copy')}</Button>
        <Button disabled={!ready} onClick={() => void exportLetter('print')}><Icon name="picture_as_pdf" />{t('letter.pdf')}</Button>
      </div>
    </>}
    {record.sent_on
      ? <p class="small flush">{t('reminders.sent_on')} <time dateTime={record.sent_on}>{displayDay(record.sent_on)}</time></p>
      : !flightMissing && !noAmount && record.state !== 'answered' && <DateAction id="letter-sent-on" label={t('reminders.sent_on')}
          action={t('reminders.mark_sent')} initial={todayIso()} busy={saving} save={(day) => void markSent(day)} />}
    {status && <p role="status" class="small flush">{t(status)}</p>}
    {error && <p role="alert">{t(error)}</p>}
    {/* The one orange button of this sheet, pinned at the bottom. */}
    {letter && !noAmount && <BottomAction>
      <Button kind="main" wide disabled={!ready} onClick={() => void exportLetter('share')}><Icon name="ios_share" />{t('letter.share')}</Button>
    </BottomAction>}
  </div>;
}
