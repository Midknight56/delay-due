// S21 What goes up: the two questions on a first cloud send, then the exact payload and its size, "Send" or "Not now".
// Read only mode (route "up"): the last 50 payloads with byte totals, and what sync sends.
import { useEffect, useState } from 'preact/hooks';
import type { LedgerEntry } from '@kit';
import { bytesText } from '@shared/logic/bytes';
import { t, Button, Sheet, Seg, Select } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { app, useApp, saveConsent, closedReason, type AskRequest } from '../app/core';
import { go, parse } from '../app/route';
import { time } from '../app/format';
import { CLOSED_WORDS, REGION_CODES } from '../ai/consent';
import { AdaptiveTable } from '../ui/AdaptiveTable';

// Country names come from strings.en.json (country.XX). The open list is cloud-regions.json; the rest close the cloud.
const OTHER = ['GB', 'IE', 'FR', 'DE', 'MX', 'BS', 'BB', 'TT', 'ZZ'] as const;
const countryName = (c: string) => t(`country.${c}`);

function Questions({ onDone }: { onDone: () => void }) {
  const s = useApp();
  const [adult, setAdult] = useState<'yes' | 'no' | null>(s.consent.adult === 'unknown' ? null : s.consent.adult);
  const [country, setCountry] = useState(s.consent.current_country ?? '');
  return (
    <div class="stack" data-questions>
      <div class="field"><span class="label">{t('up.adult')}</span>
        <Seg label={t('up.adult')} options={[['yes', t('common.yes')], ['no', t('common.no')]]} value={adult} onChange={setAdult} />
      </div>
      <div class="field"><label for="up-country">{t('up.country')}</label>
        <Select id="up-country" value={country} onChange={(e) => setCountry(e.currentTarget.value)}>
          <option value="">{t('up.pick_country')}</option>
          {REGION_CODES.map((c) => <option key={c} value={c}>{countryName(c)}</option>)}
          {OTHER.map((c) => <option key={c} value={c}>{countryName(c)}</option>)}
        </Select>
      </div>
      <Button kind="main" disabled={!adult || !country} onClick={async () => { await saveConsent({ adult: adult!, current_country: country, cloud_help_on: true }); onDone(); }}>{t('up.continue')}</Button>
    </div>
  );
}

export function WhatGoesUp({ req }: { req: AskRequest }) {
  const s = useApp();
  const d = req.desc;
  const isText = d.kind === 'text' && d.canRemember !== false;
  const [ticked, setTicked] = useState(false);
  const [dontAsk, setDontAsk] = useState(false);
  const closed = closedReason();
  const why = req.allowOffline && !s.online && closed === 'fetch' &&
    REGION_CODES.includes(s.consent.current_country?.toUpperCase() ?? '') ? null : closed;
  const needQ = why === 'age' && s.consent.adult !== 'no' || why === 'country_missing';
  const blocked = why && !needQ && why !== 'off' ? why : null;
  const kind = d.kind === 'photo' ? 'photo' : d.kind === 'pdf' ? 'pdf' : 'text';
  const answer = async (r: 'send' | 'not_now') => {
    if (d.feature === 'model_test') app.telemetry.log(r === 'send' ? 'preview_send' : 'preview_not_now', { feature: d.feature, kind });
    if (r === 'send' && dontAsk && isText) {
      await saveConsent({ text_features: [...new Set([...s.consent.text_features, d.feature])] });
      await app.hybrid.preview.setDontAsk(d.feature, true);
    }
    req.resolve(r);
  };
  const isOff = why === 'off';
  const footer = !needQ && !blocked && !isOff && (
    <div class="row-btns">
      <Button kind="main" disabled={kind === 'photo' && !ticked} onClick={() => answer('send')}>{t(req.allowOffline && !s.online ? 'pack.send_when_online' : 'up.send')}</Button>
      <Button onClick={() => answer('not_now')}>{t('up.not_now')}</Button>
    </div>
  );
  return (
    <Sheet title={t('up.title')} onClose={() => answer('not_now')} footer={footer}>
      {needQ ? <Questions onDone={() => { /* the sheet re-renders with the gate open or a reason */ }} /> : blocked || isOff ? (
        <div class="stack"><p data-blocked={blocked ?? 'off'}>{t('up.blocked', { why: t(CLOSED_WORDS[blocked ?? 'off']) })}</p>
          {isOff && <Button onClick={() => saveConsent({ cloud_help_on: true })}>{t('more.cloud')}</Button>}
          <Button onClick={() => answer('not_now')}>{t('up.not_now')}</Button></div>
      ) : (
        <div class="stack" data-preview>
          <AdaptiveTable rows={[
            { id: 'feature', cells: [{ value: t('up.feature') }, { value: t(`up.feature_${d.feature}`) }] },
            { id: 'model', cells: [{ value: t('up.model') }, { value: d.modelName ?? '', mono: true }] },
            { id: 'size', cells: [{ value: t('up.size') }, { value: bytesText(d.bytes), mono: true, bytes: d.bytes }] },
          ]} />
          {req.image && <img class="crop-preview" src={req.image.url} alt="" width={req.image.width} height={req.image.height} />}
          {req.image && <span class="small mono">{req.image.width} x {req.image.height}</span>}
          {d.attachments.filter((a) => a.mimeType === 'application/pdf').map((a) => <span key={a.label} class="small">{a.label}, {bytesText(a.bytes)}</span>)}
          <pre class="quote payload" data-payload>{d.text}</pre>
          <p class="small">{t('up.free_line')}</p>
          {kind === 'photo' && <label class="check"><input type="checkbox" checked={ticked} onChange={(e) => setTicked(e.currentTarget.checked)} /> {t('up.image_tick')}</label>}
          {isText && d.canRemember !== false && <label class="check"><input type="checkbox" checked={dontAsk} onChange={(e) => setDontAsk(e.currentTarget.checked)} /> {t('up.dont_ask')}</label>}
        </div>
      )}
    </Sheet>
  );
}

export function UpLog() {
  const s = useApp();
  const q = parse(location.hash).q;
  const [tab, setTab] = useState<'model' | 'sync'>(q.get('tab') === 'sync' ? 'sync' : 'model');
  const [rows, setRows] = useState<LedgerEntry[]>([]);
  const [sent, setSent] = useState(0);
  const previews = app.hybrid.preview.log();
  useEffect(() => { app.hybrid.ledger.list(50).then((r) => setRows(r.filter((x) => x.source === 'cloud'))); app.hybrid.ledger.bytesUp().then(setSent); }, [s.waiting]);
  return (
    <section data-screen="S21" class="stack">
      <ScreenHead title={t('up.title')} back={() => go('more')} />
      {q.get('ask') === '1' && <div class="card"><Questions onDone={() => go('more')} /></div>}
      <div class="seg" role="group" aria-label={t('up.title')}>
        <Button aria-pressed={tab === 'model' ? 'true' : 'false'} onClick={() => setTab('model')}>{t('up.tab_model')}</Button>
        <Button aria-pressed={tab === 'sync' ? 'true' : 'false'} onClick={() => setTab('sync')}>{t('up.tab_sync')}</Button>
      </div>
      {tab === 'model' ? (
        <div class="stack">
          <div class="card"><strong class="mono">{t('up.sent_total', { n: bytesText(sent) })}</strong><span class="mono">{t('up.kept_total', { n: bytesText(app.hybrid.preview.totals().keptBytes) })}</span><span class="small">{t('up.content_size')}</span></div>
          {rows.length === 0 ? <p>{t('up.nothing')}</p> : <AdaptiveTable data-up-log
            columns={[{ label: t('up.time') }, { label: t('up.feature') }, { label: t('up.model') }, { label: t('up.size'), numeric: true }]}
            rows={rows.map((r) => ({ id: r.id, cells: [
              { value: time(r.at) }, { value: t(`up.feature_${r.feature}`) },
              { value: r.modelName ?? '', mono: true }, { value: bytesText(r.bytesUp), mono: true },
            ] }))} />}
          {previews.length > 0 && <div class="stack">
            <h2 class="title">{t('up.last_sends', { n: previews.length })}</h2>
            {previews.map((entry, i) => <details class="card" key={i}>
              <summary>{t(`up.feature_${entry.feature}`)} {bytesText(entry.bytes)}</summary>
              {entry.modelName && <span class="mono">{entry.modelName}</span>}
              <span>{t('up.text_exact')}</span>
              <pre class="quote payload">{entry.text}</pre>
            </details>)}
          </div>}
        </div>
      ) : (
        <div class="stack">
          <p>{t('up.sync_line')}</p>
          <p>{t(s.consent.sync_on ? 'up.sync_on' : 'up.sync_off')}</p>
        </div>
      )}
    </section>
  );
}
