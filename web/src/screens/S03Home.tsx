import { useRef, useState } from 'preact/hooks';
import { app, guarded, useApp } from '../app/core';
import { go } from '../app/route';
import { caseDate, caseFlight, daysLeft, type CaseRecord } from '../data/cases';
import { Button, Empty, Seg, t } from '../ui/parts';
import '../ui/cases.css';

const day = new Intl.DateTimeFormat('en', { dateStyle: 'medium', timeZone: 'UTC' });

export function filterCases(cases: CaseRecord[], done: boolean) {
  return cases.filter(({ state }) => (state === 'answered') === done);
}

function CaseRow({ record, selected }: { record: CaseRecord; selected: boolean }) {
  const flight = caseFlight(record);
  const date = caseDate(record);
  const today = new Intl.DateTimeFormat('sv-SE', { dateStyle: 'short' }).format(new Date());
  const remaining = daysLeft(record, today);
  return <li>
    <a class="rowlink case-row" href={`#/case/${record.id}`} aria-current={selected ? 'page' : undefined}>
      <span class="grow stack-s">
        <strong class={flight ? 'mono' : undefined}>{flight ?? t('cases.no_flight')}</strong>
        {date ? <time class="small mono" dateTime={date}>{day.format(new Date(date))}</time>
          : <span class="small">{t('cases.no_date')}</span>}
      </span>
      <span class={`chip ${record.state === 'answered' ? 'device' : 'plain'}`}>
        {t(`cases.state_${record.state}`)}
      </span>
      {remaining !== null && <span class="small" data-claim-time>{remaining < 0 ? t('cases.claim_passed') : t('cases.days_left', { count: remaining })}</span>}
    </a>
  </li>;
}

function EmptyTicket() {
  return <div class="empty-ticket" data-empty-art aria-hidden="true">
    <span class="empty-ticket-clock" />
    <span class="empty-ticket-stub" />
  </div>;
}

export function Home({ selected }: { selected?: string | undefined }) {
  const { snap } = useApp();
  const [filter, setFilter] = useState<'open' | 'done'>('open');
  const [busy, setBusy] = useState(false);
  const saving = useRef(false);
  const rows = filterCases(snap.cases, filter === 'done');

  async function add() {
    const workspaceId = snap.workspace?.id;
    if (saving.current || !workspaceId) return;
    const repo = app.repo;
    saving.current = true;
    setBusy(true);
    try {
      const record = await guarded(() => repo.createCase(workspaceId));
      if (record && repo === app.repo && repo.snap().workspace?.id === workspaceId) {
        setFilter('open');
        go(`case/${record.id}`);
      }
    } finally {
      saving.current = false;
      setBusy(false);
    }
  }

  return <section data-screen="S3" class="stack cases-list">
    <h1 class="title">{t('cases.title')}</h1>
    <Button kind="main" onClick={() => void add()} disabled={busy || !snap.workspace}>{t('cases.new')}</Button>
    <Seg label={t('cases.filter')} options={[[ 'open', t('cases.open') ], [ 'done', t('cases.done') ]]}
      value={filter} onChange={setFilter} />
    {rows.length ? <ul class="list">
      {rows.map((record) => <CaseRow key={record.id} record={record} selected={record.id === selected} />)}
    </ul> : <Empty art={<EmptyTicket />} line={t(`cases.empty_${filter}`)} />}
  </section>;
}
