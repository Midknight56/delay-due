import { useRef, useState } from 'preact/hooks';
import { app, guarded, useApp } from '../app/core';
import { go } from '../app/route';
import { daysLeft, type CaseRecord } from '../data/cases';
import { Button, Empty, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
import '../ui/cases.css';

const day = new Intl.DateTimeFormat('en', { dateStyle: 'medium', timeZone: 'UTC' });

export function filterCases(cases: CaseRecord[], done: boolean) {
  return cases.filter(({ state }) => (state === 'answered') === done);
}

function CaseRow({ record, selected }: { record: CaseRecord; selected: boolean }) {
  const { flight_no: flight, incident_date: date } = record;
  const today = new Intl.DateTimeFormat('sv-SE', { dateStyle: 'short' }).format(new Date());
  const remaining = daysLeft(record, today);
  const answered = record.state === 'answered';
  // A case is a boarding pass: flight and date on top, a tear line with notches, the claim time on the stub.
  return <li>
    <a class="rowlink case-row pass" href={`#/case/${record.id}`} aria-current={selected ? 'page' : undefined}>
      <span class="pass-top">
        <span class="grow stack-s">
          <strong class={flight ? 'mono pass-flight' : undefined}>{flight ?? t('cases.no_flight')}</strong>
          {date ? <time class="mono pass-date" dateTime={date}>{day.format(new Date(date))}</time>
            : <span class="small">{t('cases.no_date')}</span>}
        </span>
        <span class={`chip ${answered ? 'device' : 'plain'}`}>
          {answered && <Icon name="check" />}<span class="chip-label">{t(`cases.state_${record.state}`)}</span>
        </span>
      </span>
      <span class="pass-tear" aria-hidden="true" />
      <span class="pass-stub">
        {remaining !== null ? <span class="small" data-claim-time>{remaining < 0 ? t('cases.claim_passed') : t('cases.days_left', { count: remaining })}</span> : <span />}
        <Icon name="chevron_right" class="row-chevron" />
      </span>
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
    <ScreenHead title={t('cases.title')} />
    <Button kind="main" onClick={() => void add()} disabled={busy || !snap.workspace}><Icon name="add" />{t('cases.new')}</Button>
    <div class="seg" role="group" aria-label={t('cases.filter')}>
      {([['open', t('cases.open')], ['done', t('cases.done')]] as const).map(([v, l]) => (
        <Button key={v} aria-pressed={filter === v ? 'true' : 'false'} onClick={() => setFilter(v)}>{filter === v && <Icon name="check" />}{l}</Button>
      ))}
    </div>
    {rows.length ? <ul class="list">
      {rows.map((record) => <CaseRow key={record.id} record={record} selected={record.id === selected} />)}
    </ul> : <Empty art={<EmptyTicket />} line={t(`cases.empty_${filter}`)} />}
  </section>;
}
