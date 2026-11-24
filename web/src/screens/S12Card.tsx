import { useApp } from '../app/core';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';

export function TariffCard({ id }: { id?: string }) {
  const card = useApp().snap.cards.find((row) => row.id === id);
  return <section class="stack" data-screen="S12">
    <ScreenHead title={t('card.title')} back={() => go('rule-pack')} />
    {card ? <article class="card stack-s rule-source">
      <h2>{card.topic}</h2>
      <blockquote class="flush">{card.quote}</blockquote>
      <p class="small flush">{card.page === null ? t('card.no_page') : t('card.page', { page: card.page })}</p>
    </article> : <p>{t('card.missing')}</p>}
  </section>;
}
