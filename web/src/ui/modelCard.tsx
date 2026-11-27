// The "model missing" card (3a) and the waiting card for a used up cloud limit.
import { t, Button } from './parts';
import { useApp, cloudOpen, refreshModelGate, type AppGateState } from '../app/core';
import { time } from '../app/format';
import { waitMessageKey } from './waitMessage';

export function gateReason(kind: string): string {
  if (kind === 'no_api') return t('gate.no_api');
  if (kind === 'unavailable') return t('gate.unavailable');
  if (kind === 'downloadable' || kind === 'downloading') return t('gate.downloadable');
  if (kind === 'error') return t('gate.error');
  return '';
}

export function ModelMissing({ onType, onCloud }: { onType?: () => void; onCloud?: () => void }) {
  const s = useApp();
  // Downloading shows the bar under the top bar instead (3a); manual work stays available.
  if (s.gateChecking || s.gate.kind === 'checking' || s.gate.kind === 'available' || s.gate.kind === 'downloading') return null;
  const checkFailed = s.gate.kind === 'error' && s.gate.reason === 'check_failed';
  const cloud = !!onCloud && s.online && cloudOpen();
  return (
    <div class="card" data-state="model-missing">
      <strong>{t(checkFailed ? 'gate.check_failed' : 'gate.missing')}</strong>
      {!checkFailed && <span class="small">{gateReason(s.gate.kind)}</span>}
      {(checkFailed || onType || cloud) && <div class="row-btns">
        {checkFailed && <Button onClick={() => void refreshModelGate()}>{t('gate.check')}</Button>}
        {onType && <Button onClick={onType}>{t('gate.type_it')}</Button>}
        {cloud && <Button onClick={onCloud}>{t('gate.use_cloud')}</Button>}
      </div>}
    </div>
  );
}

export function WaitCard({ next, saved }: { next?: number; saved?: boolean }) {
  const s = useApp();
  const wait = waitMessageKey(s.online, s.account !== 'none');
  if (wait) return <div class="card wait" data-state="no-signal">{t(wait)}</div>;
  const at = time(next ?? Date.now() + 3_600_000);
  return <div class="card wait" data-state="wait-cloud">{saved ? t('wait.cloud_saved', { time: at }) : t('wait.cloud', { time: at })}</div>;
}

export function ReadModelNotice({ gate, checking = false, onGet }: {
  gate: AppGateState;
  checking?: boolean;
  onGet: () => void;
}) {
  if (!checking && gate.kind === 'available') return null;
  const words = checking || gate.kind === 'checking' ? t('gate.checking') : gate.kind === 'downloading'
    ? t('gate.downloading', { pct: Math.round(gate.progress * 100) })
    : gate.kind === 'error' && gate.reason === 'check_failed' ? t('gate.check_failed') : gateReason(gate.kind);
  return <div class="stack-s">
    <p class="small flush" role="status">{words}</p>
    {gate.kind === 'downloadable' && <Button disabled={checking} onClick={onGet}>{t('gate.get')}</Button>}
    {gate.kind === 'error' && <Button disabled={checking} onClick={onGet}>{t('gate.check')}</Button>}
  </div>;
}
