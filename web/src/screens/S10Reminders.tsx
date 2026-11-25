import { useState } from 'preact/hooks';
import { parseDay } from '@shared/logic/calendarDay';
import { app, guarded, useApp } from '../app/core';
import { todayIso } from '../app/format';
import { caseCalendar, caseReminders, type CaseRecord, type ReminderEdit } from '../data/cases';
import { Button, Field, t } from '../ui/parts';
import { displayDay } from './S08Evidence';
import { verdictMissingLine } from './S07Verdict';

export function reminderSummary(record: CaseRecord) {
  if (record.state === 'answered') return t('cases.state_answered');
  const { state, claim, answer } = caseReminders(record, todayIso());
  if (state !== 'none') return t(`reminders.${state}`);
  const date = answer ?? claim;
  const label = answer ? 'reminders.answer_due' : 'reminders.claim_by';
  return date ? `${t(label)} ${displayDay(date)}` : t('reminders.none');
}

/** The Reminders step's mark: ticked once the case has a reminder or an answer, an empty ring while there is none. */
export function reminderMark(record: CaseRecord): 'done' | 'todo' {
  return reminderSummary(record) === t('reminders.none') ? 'todo' : 'done';
}

function Deadline({ label, day, hint }: { label: string; day: string; hint?: string }) {
  // A plain card: its 16 px padding keeps the words off the border (the case row style has none at the sides).
  return <div class="card deadline">
    <h3>{label}</h3>
    <time dateTime={day}>{displayDay(day)}</time>
    {hint && <p class="small flush">{hint}</p>}
  </div>;
}

export function DateAction({ id, label, action, initial, busy, save }: {
  id: string; label: string; action: string; initial: string; busy: boolean; save: (day: string) => void;
}) {
  const [day, setDay] = useState(initial);
  return <form class="stack date-action" onSubmit={(e) => { e.preventDefault(); save(day); }}>
    <Field id={id} label={label}>
      <input class="input" id={id} type="date" value={day} onInput={(e) => setDay(e.currentTarget.value)} />
    </Field>
    <Button type="submit" disabled={busy || !parseDay(day)}>{action}</Button>
  </form>;
}

export function Reminders({ record }: { record: CaseRecord }) {
  const { snap } = useApp();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(false);
  const today = todayIso();
  const { claim, claimLeapAdjusted, answer, state } = caseReminders(record, today);
  const received = record.received_on ?? record.sent_on;
  const missing = verdictMissingLine(record);

  async function save(edit: ReminderEdit, day: string) {
    if (busy || !snap.workspace) return;
    setBusy(true);
    try {
      const saved = await guarded(() => app.repo.saveReminder(snap.workspace!.id, record.id, edit, day));
      setError(!saved);
    } finally { setBusy(false); }
  }

  function download() {
    const ics = caseCalendar(record, new Date().toISOString());
    if (!ics) return;
    const url = URL.createObjectURL(new Blob([ics], { type: 'text/calendar;charset=utf-8' }));
    const link = document.createElement('a');
    link.href = url;
    link.download = 'delay-due-reminders.ics';
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  return <div class="stack">
    <p class="flush" role="status">{t(`reminders.${state}`)}</p>
    {claim && <Deadline label={t('reminders.claim_by')} day={claim} hint={claimLeapAdjusted ? t('reminders.leap_day') : undefined} />}
    {answer && <Deadline label={t('reminders.answer_due')} day={answer} hint={t('reminders.after_receipt')} />}
    {(claim || answer) && <Button onClick={download}>{t('reminders.calendar')}</Button>}
    {record.sent_on && <p class="small flush">{t('reminders.sent_on')} <time dateTime={record.sent_on}>{displayDay(record.sent_on)}</time></p>}
    {record.answered_on && <p class="small flush">{t('reminders.answered_on')} <time dateTime={record.answered_on}>{displayDay(record.answered_on)}</time></p>}
    {received && record.sent_on && <DateAction key={received} id="received-on" label={t('reminders.received_on')}
      action={t('reminders.save_received')} initial={received} busy={busy} save={(day) => void save('received', day)} />}
    {record.state !== 'answered' && (record.sent_on
      ? <DateAction id="answered-on" label={t('reminders.answered_on')} action={t('reminders.mark_answered')} initial={today} busy={busy}
          save={(day) => void save('answered', day)} />
      : missing ? <p class="small flush">{missing}</p>
      : <DateAction id="sent-on" label={t('reminders.sent_on')} action={t('reminders.mark_sent')} initial={today} busy={busy}
          save={(day) => void save('sent', day)} />)}
    {error && <p role="alert">{t('reminders.save_failed')}</p>}
  </div>;
}
