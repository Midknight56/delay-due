// S22 Ledger: per feature counts (device, cloud, waiting, rejected), then the jobs with Try now, Cancel and Retry.
import { jobNote } from '../ai/jobNote';
import { useEffect, useState } from 'preact/hooks';
import type { LedgerCounts, Job } from '@kit';
import { t, Button } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { app, useApp, refreshWaiting } from '../app/core';
import { act } from '../app/act';
import { go } from '../app/route';
import { matches } from '../ui/theme';
import { time } from '../app/format';
import { features, modelTest } from '../ai/features';
import { AdaptiveTable } from '../ui/AdaptiveTable';
import { waitMessageKey } from '../ui/waitMessage';
import { featureWords } from '../app/strings';

const FEATURES = [modelTest, ...features].map((feature) => feature.id);
const STATE: Record<Job['status'], string> = { waiting: 'ledger.waiting', running: 'common.reading', waiting_quota: 'ledger.waiting', done: 'common.done', failed: 'ledger.failed', removed: 'ledger.cancelled', blocked: 'ledger.blocked', superseded: 'common.done' };

function jobError(j: Job, online: boolean, hasUser: boolean) {
  if (!j.lastError) return '';
  if (j.lastError === 'rate_limited') {
    return j.nextTryAt ? t('wait.cloud', { time: time(j.nextTryAt) }) : t('wait.cloud_pending');
  }
  const key = waitMessageKey(online, hasUser, j.lastError);
  return t(j.lastError === 'offline' && key ? key : 'err.cloud_refused');
}

export function ledgerText(counts: Record<string, LedgerCounts>, jobs: Job[], online: boolean, hasUser: boolean): string {
  const lines = [`${t('up.feature')}\t${t('ledger.device')}\t${t('ledger.cloud')}\t${t('ledger.waiting')}\t${t('ledger.rejected')}`];
  for (const f of FEATURES) { const c = counts[f] ?? { device: 0, cloud: 0, waiting: 0, rejected: 0, app: 0 }; lines.push(`${featureWords(f)}\t${c.device}\t${c.cloud}\t${c.waiting}\t${c.rejected}`); }
  lines.push('', t('ledger.jobs'));
  for (const j of jobs) lines.push(`${featureWords(j.feature)}\t${t(STATE[j.status])}\t${j.attempts}\t${j.nextTryAt ? time(j.nextTryAt) : ''}\t${jobError(j, online, hasUser)}`);
  return lines.join('\n');
}

export function Ledger() {
  const s = useApp();
  const auth = app.fb?.kit.auth;
  const [hasCloudUser, setHasCloudUser] = useState(() => Boolean(auth?.currentUser));
  useEffect(() => auth?.onAuthStateChanged((user) => setHasCloudUser(Boolean(user))), [auth]);
  const hasUser = auth ? hasCloudUser : s.account !== 'none';
  const [{ counts, hasUnsourcedAnswer }, setSummary] = useState({ counts: {} as Record<string, LedgerCounts>, hasUnsourcedAnswer: false });
  const [copied, setCopied] = useState(false);
  const jobs = [...s.jobs].sort((a, b) => b.createdAt - a.createdAt);
  useEffect(() => {
    let current = true;
    void app.hybrid.ledger.summary(s.jobs).then((summary) => { if (current) setSummary(summary); });
    return () => { current = false; };
  }, [s.jobs, s.waiting]);
  const desk = matches('wide');
  const fixtureLabel = import.meta.env.MODE === 'e2e' && s.fake ? new URLSearchParams(location.search).get('ledgerLabel') : null;
  const columns = [{ label: t('up.feature') }, ...['device', 'cloud', 'waiting', 'rejected'].map((key) => ({ label: t(`ledger.${key}`), numeric: true }))];
  return (
    <section data-screen="S22" class="stack">
      <ScreenHead title={t('ledger.title')} back={() => go('more')} />
      {/* A record the account refused stays on this device and waits; it holds no other record (journal replay). */}
      {s.conflicts.filter((c) => c.change.state === 'rejected').map((c) => {
        const after = c.change.after as Record<string, unknown> | null;
        const name = (after?.name as string) || (c.change.path.split('/').length === 2 ? t('setup.title') : t('ledger.waiting'));
        return <p key={c.key} class="small" data-refused={c.change.path}><strong>{name}</strong>: {t('err.cloud_refused')}</p>;
      })}
      {hasUnsourcedAnswer && <p class="small">{t('chip.unknown')}. {t('ledger.unreported')}</p>}
      <AdaptiveTable data-ledger columns={columns} rows={FEATURES.map((f) => {
        const c = counts[f];
        return { id: f, cells: [
          { value: (f === modelTest.id && fixtureLabel) || featureWords(f) },
          ...[c?.device, c?.cloud, c?.waiting, c?.rejected].map((value) => ({ value: value ?? 0, mono: true })),
        ] };
      })} />
      <h2 class="title">{t('ledger.jobs')}</h2>
      {jobs.length === 0 ? <p class="small">{t('ledger.none')}</p> : (
        <div class="list" role="list">
          {jobs.map((j) => {
            const here = j.deviceId === s.prefs.device_id;
            const early = j.nextTryAt != null && j.nextTryAt > Date.now();
            const error = jobError(j, s.online, hasUser);
            return (
              <div key={j.id} role="listitem" class="card" data-job={j.status}>
                <div class="row-line"><strong class="grow">{featureWords(j.feature)}</strong><span class="chip plain">{t(STATE[j.status])}</span></div>
                {j.nextTryAt && j.status !== 'done' && <span class="small">{t('ledger.next_try', { time: time(j.nextTryAt) })}</span>}
                {error && <span class="small err">{error}</span>}
                {jobNote(j) && <span class="small" data-job-uncertain>{jobNote(j)}</span>}
                {!here && j.status !== 'done' && <span class="small">{t('ledger.on_phone')}</span>}
                {here && (
                  <div class="row-btns">
                    {(((j.status === 'waiting' || j.status === 'waiting_quota') && !early) || j.status === 'blocked') && s.online && <Button small onClick={async () => { await act('job_action', { action: 'retry', kind: j.kind }, () => app.hybrid.queue.runNow(j.id)); await refreshWaiting(); }}>{t('ledger.try_now')}</Button>}
                    {(j.status === 'waiting' || j.status === 'waiting_quota') && <Button small onClick={async () => { await act('job_action', { action: 'cancel', kind: j.kind }, () => app.hybrid.queue.remove(j.id)); await refreshWaiting(); }}>{t('common.cancel')}</Button>}
                    {j.status === 'failed' && <Button small onClick={() => act('job_action', { action: 'retry', kind: j.kind }, async () => { await app.hybrid.queue.runNow(j.id); await refreshWaiting(); })}>{t('ledger.retry')}</Button>}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      )}
      {desk && <Button onClick={async () => { await navigator.clipboard?.writeText(ledgerText(counts, jobs, s.online, hasUser)); setCopied(true); }}>{copied ? t('ledger.copied') : t('ledger.copy')}</Button>}
    </section>
  );
}
