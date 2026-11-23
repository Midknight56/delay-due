import { useEffect, useRef, useState } from 'preact/hooks';
import { parseDay } from '@shared/logic/calendarDay';
import { app, guarded, useApp } from '../app/core';
import { todayIso } from '../app/format';
import type { EvidenceRecord } from '../data/repo';
import { Button, Field, t } from '../ui/parts';

const dayFormat = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeZone: 'UTC' });
export const displayDay = (day: string) => dayFormat.format(parseDay(day)!);
export const evidenceSummary = (n: number) => t(n === 0 ? 'evidence.empty' : n === 1 ? 'evidence.one' : 'evidence.many', { n });

function EvidenceEntry({ event }: { event: EvidenceRecord }) {
  const [photo, setPhoto] = useState<string | null>();
  const repo = app.repo;
  useEffect(() => {
    if (event.kind !== 'photo') return;
    let active = true;
    let url: string | undefined;
    setPhoto(undefined);
    void repo.evidencePhoto(event).then((blob) => {
      if (!active) return;
      if (blob) url = URL.createObjectURL(blob);
      setPhoto(url ?? null);
    }).catch(() => { if (active) setPhoto(null); });
    return () => { active = false; if (url) URL.revokeObjectURL(url); };
  }, [repo, event.kind, event.photo_local_id]);
  const day = event.at.slice(0, 10);
  return <li class="card stack-s">
    <time dateTime={event.at}>{displayDay(day)}</time>
    {event.text && <p class="flush">{event.text}</p>}
    {photo && <img class="evidence-photo" src={photo} alt={t('evidence.photo')} />}
    {photo === null && <p class="small flush">{t('evidence.other_device')}</p>}
  </li>;
}

export function Evidence({ caseId }: { caseId: string }) {
  const { snap } = useApp();
  const [day, setDay] = useState(todayIso);
  const [note, setNote] = useState('');
  const [photo, setPhoto] = useState<File>();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const input = useRef<HTMLInputElement>(null);
  const events = snap.evidence.filter((event) => event.case_id === caseId);

  async function save(image?: File) {
    if (busy || !snap.workspace) return;
    setBusy(true);
    setError('');
    try {
      const saved = await guarded(async () => {
        await app.repo.addEvidence(snap.workspace!.id, caseId, day, note, image);
        return true;
      });
      if (!saved) setError(t('evidence.save_failed'));
      else {
        setNote('');
        setPhoto(undefined);
        if (input.current) input.current.value = '';
      }
    } finally { setBusy(false); }
  }

  return <div class="stack">
    <Field id="evidence-day" label={t('evidence.date')}>
      <input class="input" id="evidence-day" type="date" value={day} disabled={busy} onInput={(e) => setDay(e.currentTarget.value)} />
    </Field>
    <Field id="evidence-note" label={t('evidence.note')}>
      <textarea class="input" id="evidence-note" value={note} maxLength={2000} disabled={busy} onInput={(e) => setNote(e.currentTarget.value)} />
    </Field>
    <Button disabled={busy || !parseDay(day) || !note.trim() || !!photo} onClick={() => void save()}>{t('evidence.add_note')}</Button>
    <Field id="evidence-image" label={t('evidence.add_photo')}>
      <input class="input" id="evidence-image" type="file" accept="image/*" ref={input} disabled={busy} onChange={(e) => {
        const file = e.currentTarget.files?.[0];
        const valid = file && file.type.startsWith('image/') && file.size <= 15 * 1024 * 1024;
        setPhoto(valid ? file : undefined);
        setError(file && !valid ? t('evidence.photo_failed') : '');
      }} />
    </Field>
    {photo && <Button disabled={busy || !parseDay(day)} onClick={() => void save(photo)}>{t('evidence.save_photo')}</Button>}
    {error && <p role="alert">{error}</p>}
    {events.length ? <ul class="list">{events.map((event) => <EvidenceEntry key={event.id} event={event} />)}</ul>
      : <p class="small flush">{t('evidence.empty')}</p>}
  </div>;
}
