import { t } from '../ui/parts';

export function Home() {
  return (
    <section data-screen="S3" class="stack">
      <h1 class="title">{t('home.title')}</h1>
      <p>{t('home.empty')}</p>
    </section>
  );
}
