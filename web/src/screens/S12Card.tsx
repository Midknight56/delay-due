import { useApp } from '../app/core';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';

export function TariffCard({ id }: { id?: string }) {
  const card = useApp().snap.cards.find((row) => row.id === id);
  return <section class="stack" data-screen="S12">
    <div class="case-header">
      <h1 class="title">{t('card.title')}</h1>
      <Button onClick={() => go('rule-pack')}>{t('common.back')}</Button>
    </div>
    {card ? <article class="card stack-s rule-source">
      <h2>{card.topic}</h2>
      <blockquote class="flush">{card.quote}</blockquote>
      <p class="small flush">{card.page === null ? t('card.no_page') : t('card.page', { page: card.page })}</p>
    </article> : <p>{t('card.missing')}</p>}
  </section>;
}
