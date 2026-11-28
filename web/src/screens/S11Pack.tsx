import { useRef, useState } from 'preact/hooks';
import { tariffFeature } from '../ai/features';
import { queueTariff } from '../ai/tariff';
import { guarded, useApp } from '../app/core';
import { go } from '../app/route';
import { rulePack } from '../data/cases';
import { readTariffFile } from '../data/tariffFile';
import { Button, Field, t } from '../ui/parts';
import { displayDay } from './S08Evidence';
import { ScreenHead } from '../ui/frame';

export function RulePack() {
  const { jobs, snap } = useApp();
  const [opened, setOpened] = useState(false);
  const [file, setFile] = useState<File>();
  const fileInput = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const pack = rulePack();
  const job = jobs.filter((row) => row.feature === tariffFeature && row.status !== 'removed').at(-1);
  const result = job?.status === 'done' ? job.result as { kept: number; dropped: number } | null : null;

  async function review() {
    if (busy || !file) return;
    setBusy(true);
    setError('');
    try {
      const doc = await readTariffFile(file).catch(() => null);
      if (!doc) setError(t('pack.bad_file'));
      else {
        const queued = await guarded(() => queueTariff(doc));
        if (queued === true) { setFile(undefined); setOpened(false); }
        else if (queued === 'personal') setError(t('up.personal'));
        else if (queued === undefined) setError(t('pack.failed'));
      }
    } finally { setBusy(false); }
  }

  return <section class="stack" data-screen="S11">
    <ScreenHead title={t('pack.title')} back={() => go('more')} />
    <div class="card stack-s">
      <h2>{pack.name}</h2>
      <p class="flush">{t('pack.version', { version: pack.version })}</p>
    </div>
    <Button disabled={busy} aria-expanded={opened} onClick={() => setOpened(!opened)}>{t('pack.load')}</Button>
    {opened && <div class="stack">
      <Field id="tariff-file" label={t('pack.file')}>
        <input ref={fileInput} class="sr-only" tabIndex={-1} aria-hidden="true" id="tariff-file"
          type="file" accept="text/plain,application/pdf,.txt,.pdf"
          disabled={busy} onChange={(e) => { setFile(e.currentTarget.files?.[0]); setError(''); e.currentTarget.value = ''; }} />
        <Button disabled={busy} onClick={() => fileInput.current?.click()}>{t('pack.choose_file')}</Button>
      </Field>
      {file && <span class="small" role="status">{t('pack.file_ready')}</span>}
      <Button disabled={!file || busy} onClick={() => void review()}>{t('pack.review')}</Button>
    </div>}
    {error && <p role="alert">{error}</p>}
    {job && ['waiting', 'waiting_quota', 'running', 'paused'].includes(job.status) && <p role="status">{t('pack.queued')}</p>}
    {job && ['blocked', 'failed'].includes(job.status) && <p role="status">{t('pack.failed')}</p>}
    {result && <div role="status">
      {result.dropped > 0 && <p>{t(result.dropped === 1 ? 'pack.dropped_one' : 'pack.dropped_many', { n: result.dropped })}</p>}
      {result.kept === 0 && <p>{t('pack.no_cards')}</p>}
    </div>}
    {!!snap.cards.length && <div class="stack-s">
      <h2>{t('pack.cards')}</h2>
      <ul class="list">{snap.cards.map((card) => <li key={card.id}>
        <a class="btn" href={`#/tariff-card/${card.id}`}>{card.topic}</a>
      </li>)}</ul>
    </div>}
    {pack.rules.map((row) => <article class="card stack-s rule-source" key={row.id}>
      <h2>{t('pack.section', { section: row.section })}</h2>
      {[row.quote].flat().map((quote) => <blockquote class="flush" key={quote}>{quote}</blockquote>)}
      <a class="btn rule-link" href={row.source}>{new URL(row.source).hostname}</a>
      <p class="small flush">{t('pack.read_date', { date: displayDay(row.read_date) })}</p>
    </article>)}
  </section>;
}
