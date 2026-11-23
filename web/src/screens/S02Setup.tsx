import { useRef, useState } from 'preact/hooks';
import appInfo from '@shared/tables/app.json';
import defaults from '@shared/tables/case_defaults.json';
import { app } from '../app/core';
import { act } from '../app/act';
import { go } from '../app/route';
import { WorkspaceExistsError, type Repo } from '../data/repo';
import { Field, t } from '../ui/parts';

export async function saveSetup(repo: Repo): Promise<boolean> {
  try {
    await repo.createWorkspace({ name: appInfo.app_name });
    return true;
  } catch (error) {
    if (!(error instanceof WorkspaceExistsError)) throw error;
    await repo.load();
    return false;
  }
}

export function Setup() {
  const saving = useRef(false);
  const [busy, setBusy] = useState(false);

  async function start() {
    if (saving.current) return;
    saving.current = true;
    setBusy(true);
    try {
      const repo = app.repo;
      const saved = await act('workspace_create', {}, () => saveSetup(repo), (created) => created ? 'success' : 'blocked');
      if (repo !== app.repo) return;
      if (saved !== undefined) {
        if (saved) app.telemetry.log('workspace_create');
        go('home', true);
      }
    } finally {
      saving.current = false;
      setBusy(false);
    }
  }

  return (
    <section data-screen="S2" class="stack">
      <h1 class="title">{t('delay_setup.title')}</h1>
      <form class="stack" onSubmit={(e) => { e.preventDefault(); void start(); }}>
        <Field id="rule-pack" label={t('delay_setup.pack')}>
          <select id="rule-pack" class="input" aria-describedby="rule-pack-name">
            <option value={defaults.draft.pack}>{t('delay_setup.canada')}</option>
          </select>
          <span id="rule-pack-name" class="small">{t('delay_setup.pack_name')}</span>
        </Field>
        <Field id="case-currency" label={t('delay_setup.currency')}>
          <select id="case-currency" class="input mono">
            <option value={defaults.currency}>{t('delay_setup.cad')}</option>
          </select>
        </Field>
        <button type="submit" class="btn main" disabled={busy}>{t('delay_setup.start')}</button>
      </form>
    </section>
  );
}
