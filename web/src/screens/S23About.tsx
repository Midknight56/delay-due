import appInfo from '@shared/tables/app.json';
import { t, Button } from '../ui/parts';
import { go } from '../app/route';
import { useApp } from '../app/core';

export function About() {
  const s = useApp();
  return (
    <section data-screen="S23" class="stack">
      <Button small class="backbtn" onClick={() => go(s.snap.workspace ? 'more' : 'tour')}>{t('common.back')}</Button>
      <h1 class="title">{t('about.title')}</h1>
      <h2 class="title">{t('about.not_title')}</h2>
      <p>{t('about.not')}</p>
      <h2 class="title">{t('about.data_title')}</h2>
      <p>{t('about.data')}</p>
      <h2 class="title">{t('about.appcheck_title')}</h2>
      <p>{t('about.appcheck')}</p>
      <p>{t('about.licence')} {appInfo.maker}</p>
      <p class="small mono">{t('about.version', { v: appInfo.version })}</p>
    </section>
  );
}
