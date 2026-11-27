import { useState } from 'preact/hooks';
import { quoteLines } from '../data/ruleQuote';
import pack from '@shared/rules/ca-appr.json';
import { apprRule, compensationArticle } from '@shared/logic/appr';
import { cannotReadHere, cannotReadKey, requestSecond, secondReaderEnabled } from '../ai/caseReads';
import { ReadModelNotice } from '../ui/modelCard';
import { app, guarded, refreshModelGate, useApp } from '../app/core';
import { caseVerdict, classes, missingVerdictFields, type CaseRead, type CaseRecord, type ReasonClass } from '../data/cases';
import { Button, t } from '../ui/parts';
import { Icon } from '../ui/frame';

const day = new Intl.DateTimeFormat('en', { dateStyle: 'medium', timeZone: 'UTC' });
const money = (amount: number) => '$' + amount.toLocaleString('en-CA');
const fieldList = new Intl.ListFormat('en');

export function verdictMissingLine(record: CaseRecord): string | null {
  const fields = missingVerdictFields(record);
  return fields.length ? t('verdict.missing', { fields: fieldList.format(fields.map((field) => t(`verdict.missing_${field}`))) }) : null;
}

export function verdictAmount(record: CaseRecord, verdict = caseVerdict(record)): string | null {
  const { amount } = verdict;
  if (!amount) return null;
  if (!amount.amounts.length) return t('verdict.zero', { section: compensationArticle });
  return amount.amounts.length === 1
    ? money(amount.amounts[0]!)
    : t('verdict.both', { large: money(amount.amounts[0]!), small: money(amount.amounts[1]!) });
}

function reasonWords(reason: ReasonClass) {
  return t(`verdict.class_${reason}`);
}

function Read({ read, label }: { read: CaseRead; label?: string }) {
  return <div class="stack-s">
    {label && <strong>{label}</strong>}
    <p class="flush">{read.class === 'not_stated' ? t('verdict.no_reason')
      : t('verdict.says', { quote: read.quote, reason: reasonWords(read.class) })}</p>
  </div>;
}

export function VerdictSheet({ record }: { record: CaseRecord }) {
  const [changing, setChanging] = useState(false);
  const [why, setWhy] = useState(false);
  const [busy, setBusy] = useState(false);
  const { jobs, gate, gateChecking } = useApp();
  const whyButton = <Button aria-expanded={why} onClick={() => setWhy(!why)}>{t('verdict.why')}</Button>;
  // The section that pays this case's amount is boxed and ticked; the others stay quiet.
  const paid = (() => { const a = verdictMissingLine(record) ? null : caseVerdict(record).amount; return a?.amounts.length === 1 ? a.amounts[0] : null; })();
  const rules = why && <dl class="stack-s rules-rows">
    {pack.rules.map((row) => {
      const applies = paid !== null && (row.value as { amount?: number } | null)?.amount === paid;
      return <div key={row.id} class={applies ? 'rule-applies' : undefined} data-applies={applies ? 'true' : undefined}>
        <dt><a class="btn small-btn rule-chip" href={row.source} target="_blank" rel="noreferrer">
          {applies && <Icon name="check_circle" />}{t('verdict.rule', { section: row.section })}</a></dt>
        <dd>{quoteLines(row.quote).map((line) => <p class="flush" key={line}>{line}</p>)}</dd>
      </div>;
    })}
  </dl>;
  const missing = verdictMissingLine(record);
  if (missing) return <div class="stack">
    <div class="card"><p class="flush">{missing}</p></div>
    <div class="row-btns">{whyButton}</div>
    {rules}
  </div>;
  const verdict = caseVerdict(record);
  const review = jobs.filter((job) => job.feature === 'second_reader' && job.sourceVersion === record.id && job.status !== 'removed').at(-1);
  const waiting = review && ['waiting', 'waiting_quota', 'running', 'blocked'].includes(review.status);
  const { amount, comparison, deadline, minutes, reason, read } = verdict;
  const pick = changing || (comparison === 'differ' && !record.chosen_class) || (!!record.notice_text && !reason && comparison !== 'differ');
  const picks = comparison === 'differ' && !changing
    ? [...new Set([record.device_read!.class, record.cloud_read!.class])] : classes;
  const classSection = reason && reason !== 'not_stated' ? pack.classes[reason].section : null;
  const sections = [...new Set([classSection, amount?.section, deadline && apprRule('claim_limit').section].filter(Boolean))];

  async function choose(value: ReasonClass) {
    const repo = app.repo;
    await guarded(() => repo.updateCase(record.id, (latest) => latest.notice_text === record.notice_text
      ? { ...latest, chosen_class: value } : null));
    setChanging(false);
  }

  // "Claim by {date}": the words before the date become the pass's field label, the date its value (same words).
  const [claimLabel = '', claimAfter = ''] = t('verdict.claim', { date: '\u0001' }).split('\u0001');
  return <div class="stack">
    <div class="pass verdict-ticket">
      <div class="stack-s ticket-details">
        {minutes !== null && <strong class="mono pass-late">{minutes >= 0
          ? t('verdict.late', { hours: Math.floor(minutes / 60), minutes: minutes % 60 })
          : t('verdict.early', { minutes: -minutes })}</strong>}
        {amount?.amounts.length === 1 && <p class="flush">{t('verdict.pays', { section: compensationArticle, amount: money(amount.amounts[0]!) })}</p>}
        {amount?.amounts.length && record.told_days_before === 'unsure'
          ? <p class="flush">{amount.reason.split('\n').at(-1)}</p> : null}
        {deadline && <p class="flush pass-field"><span class="pass-label">{claimLabel.trim()}</span>{' '}
          <span class="mono pass-value">{day.format(new Date(deadline.date))}{claimAfter}</span></p>}
        {deadline?.leapDayAdjusted && <p class="small flush">{t('verdict.leap')}</p>}
        {!!sections.length && <p class="small flush">{t('verdict.sections', { sections: sections.join(', ') })}</p>}
      </div>
      <span class="pass-tear" aria-hidden="true" />
      <div class="ticket-stub">
        <span class="pass-label">{t('verdict.compensation')}</span>
        <strong class="ticket-money mono">{verdictAmount(record, verdict) ?? t('verdict.pending')}</strong>
      </div>
    </div>
    {comparison === 'agree' && <span class="chip device">{t('verdict.agree')}</span>}
    {comparison === 'differ' ? <div class="stack">
      <strong>{t('verdict.differ')}</strong>
      <Read read={record.device_read!} label={t('verdict.device')} />
      <Read read={record.cloud_read!} label={t('verdict.cloud')} />
      {record.chosen_class && <p class="flush">{t('verdict.your_choice', { reason: reasonWords(record.chosen_class) })}</p>}
    </div> : read ? <Read read={read} /> : !reason && record.notice_text && (gateChecking || gate.kind === 'checking' || gate.kind === 'error' && gate.reason === 'check_failed') ? null : <p class="flush">{reason
      ? reason === 'not_stated' ? t('verdict.no_reason') : t('verdict.your_choice', { reason: reasonWords(reason) })
      : record.notice_text ? t(cannotReadHere() ? cannotReadKey() : 'verdict.cannot_tell') : t('verdict.no_reason')}</p>}
    {!read && !reason && record.notice_text && (gateChecking || gate.kind === 'checking' || gate.kind === 'downloadable' || gate.kind === 'error') &&
      <ReadModelNotice gate={gate} checking={gateChecking} onGet={() => {
        if (gate.kind === 'error') void refreshModelGate();
        else void app.hybrid.gate.get();
      }} />}
    {pick && <div class="stack-s" role="group" aria-label={t('verdict.choose')}>
      <strong>{t('verdict.choose')}</strong>
      {picks.map((value) => <Button key={value} onClick={() => void choose(value)}>{t(`verdict.pick_${value}`)}</Button>)}
    </div>}
    <div class="row-btns">
      {whyButton}
      {!pick && <Button onClick={() => setChanging(true)}>{t('verdict.change')}</Button>}
      {record.notice_text && !record.cloud_read && secondReaderEnabled() && <Button disabled={busy || !!waiting}
        onClick={async () => { setBusy(true); try { await requestSecond(record); } finally { setBusy(false); } }}>
        {(busy || !!waiting) && <Icon name="cloud_off" />}{t('verdict.second')}
      </Button>}
    </div>
    {waiting && <p class="small flush" role="status">{t('verdict.waiting')}</p>}
    {review?.status === 'failed' && !record.cloud_read && <p class="small flush" role="status">{t('verdict.second_failed')}</p>}
    {rules}
  </div>;
}
