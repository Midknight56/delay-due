import { useState } from 'preact/hooks';
import { app } from '../app/core';
import { act } from '../app/act';
import { go } from '../app/route';
import { WorkspaceExistsError } from '../data/repo';
import { Field, t } from '../ui/parts';
import { nameHint } from '../app/strings';

export function Setup() {
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);

  async function start() {
    if (busy || !name.trim()) return;
    setBusy(true);
    try {
      const saved = await act('workspace_create', {}, async () => {
        try {
          await app.repo.createWorkspace({ name });
          return true;
        } catch (error) {
          if (!(error instanceof WorkspaceExistsError)) throw error;
          await app.repo.load();
          return false;
        }
      }, (created) => created ? 'success' : 'blocked');
      if (saved !== undefined) {
        if (saved) app.telemetry.log('workspace_create');
        go('home', true);
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <section data-screen="S2" class="stack">
      <h1 class="title">{t('setup.title')}</h1>
      <form class="stack" onSubmit={(e) => { e.preventDefault(); void start(); }}>
        <Field id="workspace-name" label={t('setup.name')}>
          <input id="workspace-name" class="input" value={name} placeholder={nameHint()} maxLength={60} required onInput={(e) => setName(e.currentTarget.value)} />
        </Field>
        <button type="submit" class="btn main" disabled={busy || !name.trim()}>{t('common.start')}</button>
      </form>
    </section>
  );
}
