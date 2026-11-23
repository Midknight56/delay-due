import { useEffect, useRef } from 'preact/hooks';
import { useApp } from '../app/core';
import { go, type Route } from '../app/route';
import { Button, Sheet, t } from '../ui/parts';
import { Home } from './S03Home';
import { Evidence, evidenceSummary } from './S08Evidence';
import { Reminders, reminderSummary } from './S10Reminders';

const sections = ['flight', 'words', 'verdict', 'evidence', 'letter', 'reminders'] as const;
type Section = typeof sections[number];

function Case({ id, sheet }: { id: string | undefined; sheet: Section | undefined }) {
  const path = `case/${id}`;
  const opened = useRef<Section | null>(null);
  const { snap } = useApp();
  const record = snap.cases.find((row) => row.id === id);
  useEffect(() => { if (!sheet) opened.current = null; }, [sheet]);

  function close() {
    if (opened.current === sheet) history.back();
    else go(path, true);
  }

  return <section data-screen="S4" class="stack case-detail">
    <header class="case-header">
      <h1 class="title">{t('case.title')}</h1>
      <Button onClick={() => go('home')}>{t('common.back')}</Button>
    </header>
    {record ? sections.map((part) => {
      const status = `case-status-${part}`;
      const summary = part === 'evidence' ? evidenceSummary(snap.evidence.filter((event) => event.case_id === id).length)
        : part === 'reminders' ? reminderSummary(record) : t('case.empty');
      return <div class="case-block card" key={part}>
        <h2><button type="button" data-case-section={part} aria-describedby={status} onClick={() => {
          opened.current = part;
          go(`${path}?sheet=${part}`);
        }}>{t(`case.${part}`)}<span class="case-arrow" aria-hidden="true" /></button></h2>
        <p id={status} class="small flush">{summary}</p>
      </div>;
    }) : <p class="flush">{t('case.missing')}</p>}
    {record && sheet && <Sheet key={sheet} title={t(`case.${sheet}`)} screen={`S${5 + sections.indexOf(sheet)}`}
      onClose={close}>{sheet === 'evidence' ? <Evidence caseId={record.id} />
        : sheet === 'reminders' ? <Reminders record={record} /> : null}</Sheet>}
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
