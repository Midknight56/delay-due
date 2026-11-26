import { useEffect, useRef, useState } from 'preact/hooks';
import type { GateState } from '@kit';
import { confirmNotice, readPhoto } from '../ai/caseReads';
import { ReadModelNotice } from '../ui/modelCard';
import { app, useApp } from '../app/core';
import type { CaseRecord } from '../data/cases';
import { BottomAction, Button, Field, Reading, t } from '../ui/parts';

function chromePhoto() {
  return app.state.fake || /\bChrome\//.test(navigator.userAgent) && !/\b(?:Edg|OPR)\//.test(navigator.userAgent);
}


export function noticePhotoDigitWords(text: string): string[] {
  const tokens = text.match(/(?:[$£€](?=\p{Nd}))?[\p{L}\p{M}\p{N}]+(?:[-:/_\u2019][\p{L}\p{M}\p{N}]+|(?<=\p{Nd})[,.](?=\p{Nd})[\p{L}\p{M}\p{N}]+)*/gu) ?? [];
  return [...new Set(tokens.filter(token => /\p{Nd}/u.test(token)))];
}

export function WordsSheet({ record, showVerdict }: { record: CaseRecord; showVerdict: () => void }) {
  const { gate } = useApp();
  const [checked, setChecked] = useState<GateState>();
  const photoGate = gate.kind === 'available' ? checked : gate;
  const unavailable = photoGate?.kind === 'unavailable' || photoGate?.kind === 'no_api';
  const [model, setModel] = useState(false);
  const [words, setWords] = useState(record.notice_text);
  const [photoDigits, setPhotoDigits] = useState<string[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const field = useRef<HTMLTextAreaElement>(null);
  const picker = useRef<HTMLInputElement>(null);

  useEffect(() => {
    if (gate.kind !== 'available') {
      setChecked(undefined);
      return;
    }
    const ctl = new AbortController();
    void app.hybrid.gate.check(['text', 'image'], ctl.signal).then(setChecked).catch(() => undefined);
    return () => ctl.abort();
  }, [gate]);

  async function getModel() {
    if (photoGate?.kind === 'error') await app.hybrid.gate.refresh();
    else await app.hybrid.gate.get();
    if (app.state.gate.kind === 'available') setChecked(await app.hybrid.gate.check(['text', 'image']));
  }

  async function photo(file: File | undefined) {
    if (!file) return;
    setMessage('');
    setBusy(true);
    const owner = app.store;
    try {
      const result = await new Promise<string>((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(String(reader.result));
        reader.onerror = reject;
        reader.readAsDataURL(file);
      });
      if (owner !== app.store) return;
      const text = await readPhoto({ mimeType: file.type, bytes: file.size, base64: result.slice(result.indexOf(',') + 1) });
      if (text && owner === app.store) {
        setWords(text);
        setPhotoDigits(noticePhotoDigitWords(text));
      } else setMessage(t('words.no_photo'));
    } catch {
      setMessage(t('words.no_photo'));
    } finally {
      setBusy(false);
    }
  }

  return <div class="stack">
    <div class="row-btns">
      <Button disabled={busy} onClick={async () => {
        field.current?.focus();
        try {
          const text = await navigator.clipboard.readText();
          if (text) {
            setWords(text.slice(0, 4000));
            setPhotoDigits(null);
          }
        } catch { setMessage(t('words.paste_hint')); }
      }}>{t('words.paste')}</Button>
      <Button disabled={busy} onClick={() => field.current?.focus()}>{t('words.type')}</Button>
      {(!unavailable || chromePhoto()) && <>
        <Button disabled={busy} onClick={() => {
          setMessage('');
          setModel(photoGate?.kind !== 'available');
          if (photoGate?.kind === 'available') picker.current?.click();
        }}>{t('words.photo')}</Button>
        <input ref={picker} type="file" accept="image/jpeg,image/png" aria-label={t('words.photo')} onChange={(e) => {
          const file = e.currentTarget.files?.[0];
          e.currentTarget.value = '';
          if (file && ['image/jpeg', 'image/png'].includes(file.type) && file.size && file.size <= 10_000_000) void photo(file);
          else if (file) setMessage(t('words.no_photo'));
        }} />
      </>}
    </div>
    <Field id="notice-text" label={t('words.text')} hint={photoDigits === null ? t('words.review') : undefined}>
      <textarea ref={field} class="input" id="notice-text" maxLength={4000} value={words} disabled={busy}
        aria-describedby={photoDigits === null ? undefined : 'notice-photo-check'}
        onInput={(e) => {
          const text = e.currentTarget.value;
          setWords(text);
          if (!text.trim() || (e as InputEvent).inputType === 'insertFromPaste') setPhotoDigits(null);
        }} />
      {photoDigits !== null && <div id="notice-photo-check" class="small" role="status">
        <strong>{t('words.photo_review')}</strong>
        <div>{t('words.photo_lookalikes')}</div>
        {photoDigits.length > 0 && <div class="long-word">
          {t('words.photo_digits', { words: photoDigits.join(', ') })}
        </div>}
      </div>}
    </Field>
    {model && (unavailable ? <p class="small flush" role="status">{t('words.no_photo')}</p>
      : photoGate ? <ReadModelNotice gate={photoGate} onGet={() => void getModel()} />
      : <p class="small flush" role="status">{t('gate.bar_start')}</p>)}
    {message && <p class="small flush" role="status">{message}</p>}
    {busy && <Reading />}
    <BottomAction>
      <Button kind="main" disabled={busy || (!words.trim() && !record.notice_text)} onClick={async () => {
        setBusy(true);
        try {
          if (await confirmNotice(record.id, words)) {
            setPhotoDigits(null);
            showVerdict();
          }
        } finally {
          setBusy(false);
        }
      }}>{t('words.confirm')}</Button>
    </BottomAction>
  </div>;
}
