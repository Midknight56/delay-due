import { useRef, useState } from 'preact/hooks';
import { confirmNotice, readPhoto } from '../ai/caseReads';
import { app } from '../app/core';
import type { CaseRecord } from '../data/cases';
import { BottomAction, Button, Field, Reading, t } from '../ui/parts';

function chromePhoto() {
  return app.state.fake || /\bChrome\//.test(navigator.userAgent) && !/\b(?:Edg|OPR)\//.test(navigator.userAgent);
}

export function WordsSheet({ record, showVerdict }: { record: CaseRecord; showVerdict: () => void }) {
  const [words, setWords] = useState(record.notice_text);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const field = useRef<HTMLTextAreaElement>(null);
  const picker = useRef<HTMLInputElement>(null);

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
      if (text && owner === app.store) setWords(text);
      else setMessage(t('words.no_photo'));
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
          if (text) setWords(text.slice(0, 4000));
        } catch { setMessage(t('words.paste_hint')); }
      }}>{t('words.paste')}</Button>
      <Button disabled={busy} onClick={() => field.current?.focus()}>{t('words.type')}</Button>
      {chromePhoto() && <>
        <Button disabled={busy} onClick={() => {
          if (app.state.gate.kind === 'available') picker.current?.click();
          else setMessage(t('words.no_photo'));
        }}>{t('words.photo')}</Button>
        <input ref={picker} type="file" accept="image/jpeg,image/png" aria-label={t('words.photo')} onChange={(e) => {
          const file = e.currentTarget.files?.[0];
          e.currentTarget.value = '';
          if (file && ['image/jpeg', 'image/png'].includes(file.type) && file.size && file.size <= 10_000_000) void photo(file);
          else if (file) setMessage(t('words.no_photo'));
        }} />
      </>}
    </div>
    <Field id="notice-text" label={t('words.text')} hint={t('words.review')}>
      <textarea ref={field} class="input" id="notice-text" maxLength={4000} value={words} disabled={busy}
        onInput={(e) => setWords(e.currentTarget.value)} />
    </Field>
    {message && <p class="small flush" role="status">{message}</p>}
    {busy && <Reading />}
    <BottomAction>
      <Button kind="main" disabled={busy || (!words.trim() && !record.notice_text)} onClick={async () => {
        setBusy(true);
        try {
          if (await confirmNotice(record.id, words)) showVerdict();
        } finally {
          setBusy(false);
        }
      }}>{t('words.confirm')}</Button>
    </BottomAction>
  </div>;
}
