import { useEffect, useRef, useState } from 'preact/hooks';
import { app, useApp } from '../app/core';
import { letterHasNoAmount, type WrittenLetter } from '../ai/letter';
import { go, type Route } from '../app/route';
import { Sheet, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
import { Home } from './S03Home';
import { caseVerdict } from '../data/cases';
import { cannotReadHere, cannotReadKey } from '../ai/caseReads';
import { FlightSheet } from './S05Flight';
import { WordsSheet } from './S06Words';
import { VerdictSheet, verdictAmount, verdictMissingLine } from './S07Verdict';
import { displayDay, Evidence, evidenceSummary } from './S08Evidence';
import { LetterSheet, writtenLetterLine } from './S09Letter';
import { Reminders, reminderMark, reminderSummary } from './S10Reminders';

const sections = ['flight', 'words', 'verdict', 'evidence', 'letter', 'reminders'] as const;
type Section = typeof sections[number];

function Case({ id, sheet }: { id: string | undefined; sheet: Section | undefined }) {
  const path = `case/${id}`;
  const opened = useRef<Section | null>(null);
  const { snap } = useApp();
  const workspaceId = snap.workspace?.id;
  const [draft, setDraft] = useState<{ owner: typeof app.store; workspaceId: string | undefined; written: WrittenLetter }>();
  const written = draft?.owner === app.store && draft.workspaceId === workspaceId ? draft.written : undefined;
  const record = snap.cases.find((item) => item.id === id);
  const verdict = record && caseVerdict(record);
  const letterLine = record && written && !record.sent_on && !letterHasNoAmount(record) ? writtenLetterLine(record, written) : null;
  const statuses = record && verdict ? {
    flight: record.flight_no,
    words: record.notice_text ? t('words.saved') : null,
    verdict: verdictMissingLine(record) ?? verdictAmount(record, verdict) ?? (verdict.comparison === 'differ' ? t('verdict.differ')
      : verdict.reason === 'not_stated' ? t('verdict.no_reason') : verdict.reason ? t('verdict.flight_needed')
      : record.notice_text ? t(cannotReadHere() ? cannotReadKey() : 'verdict.cannot_tell') : null),
    evidence: evidenceSummary(snap.evidence.filter((event) => event.case_id === id).length),
    letter: record.sent_on ? t('reminders.sent_on') + ' ' + displayDay(record.sent_on)
      : letterHasNoAmount(record) ? verdictAmount(record, verdict) : letterLine?.line ?? null,
    reminders: reminderSummary(record),
  } : null;
  useEffect(() => { if (!sheet) opened.current = null; }, [sheet]);

  function close() {
    if (opened.current === sheet) history.back();
    else go(path, true);
  }

  function replaceSheet(next: Section) {
    if (opened.current === sheet) opened.current = next;
    go(`${path}?sheet=${next}`, true);
  }

  // Each step's mark: done (a tick), waiting (the verdict needs a fact first) or not started (an empty ring).
  // The step's own words under its name say the same, so colour is never the only sign.
  const marks = record && verdict ? {
    flight: record.flight_no ? 'done' : 'todo',
    words: record.notice_text ? 'done' : 'todo',
    verdict: verdictMissingLine(record) ? 'wait' : verdictAmount(record, verdict) ? 'done' : 'todo',
    evidence: snap.evidence.some((event) => event.case_id === id) ? 'done' : 'todo',
    letter: record.sent_on || letterLine?.ready ? 'done' : letterLine ? 'wait' : 'todo',
    reminders: reminderMark(record),
  } as Record<Section, 'done' | 'wait' | 'todo'> : null;
  return <section data-screen="S4" class="stack case-detail">
    <ScreenHead title={t('case.title')} back={() => go('home')} />
    {record ? <ol class="case-steps list-card">
      {sections.map((part) => {
        const status = `case-status-${part}`;
        const mark = marks?.[part] ?? 'todo';
        return <li class="case-block list-item" key={part} data-mark={mark}>
          <span class="step-mark" aria-hidden="true">
            {mark === 'done' ? <Icon name="check" /> : mark === 'wait' ? <Icon name="priority_high" /> : null}
          </span>
          <h2><button type="button" data-case-section={part} aria-describedby={status} onClick={() => {
            opened.current = part;
            go(`${path}?sheet=${part}`);
          }}>{t(`case.${part}`)}<Icon name="chevron_right" class="row-chevron" /></button></h2>
          <p id={status} class="small flush">{statuses?.[part] ?? t('case.empty')}</p>
        </li>;
      })}
    </ol> : <p class="flush">{t('case.missing')}</p>}
    {record && sheet && <Sheet key={sheet} title={t(`case.${sheet}`)} screen={`S${5 + sections.indexOf(sheet)}`} onClose={close}>
      {sheet === 'flight' && <FlightSheet record={record} close={close} />}
      {sheet === 'words' && <WordsSheet record={record} showVerdict={() => replaceSheet('verdict')} />}
      {sheet === 'verdict' && <VerdictSheet record={record} />}
      {sheet === 'evidence' && <Evidence caseId={record.id} />}
      {sheet === 'letter' && <LetterSheet key={app.store.ownerKey + '/' + workspaceId}
        record={record} open={replaceSheet} written={written}
        onWritten={(value) => setDraft({ owner: app.store, workspaceId, written: value })} />}
      {sheet === 'reminders' && <Reminders record={record} />}
    </Sheet>}
  </section>;
}

export function CaseWorkspace({ route }: { route: Route }) {
  const detail = route.name === 'case';
  const sheet = sections.find((part) => part === route.q.get('sheet'));
  return <div class={detail ? 'case-workspace has-case' : 'case-workspace'}>
    <Home selected={detail ? route.id : undefined} />
    {detail && <Case key={route.id} id={route.id} sheet={sheet} />}
  </div>;
}
