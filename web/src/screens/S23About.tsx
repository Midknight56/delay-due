import appInfo from '@shared/tables/app.json';
import { t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { go } from '../app/route';
import { useApp } from '../app/core';

export function About() {
  const s = useApp();
  return (
    <section data-screen="S23" class="stack">
      <ScreenHead title={t('about.title')} back={() => go(s.snap.workspace ? 'more' : 'tour')} />
      <h2 class="title">{t('about.not_title')}</h2>
      <p>{t('about.not')}</p>
      <h2 class="title">{t('about.data_title')}</h2>
      <p>{t('about.evidence_data')}</p>
      <h2 class="title">{t('about.appcheck_title')}</h2>
      <p>{t('about.cloud_check')}</p>
      <p>{t('about.licence')} {appInfo.maker}</p>
      <p class="small mono">{t('about.version', { v: appInfo.version })}</p>
    </section>
  );
}
