import { HybridError, plainAnswer, type JobHandler } from '@kit';
import { checkTariffCards, type TariffCard } from '@shared/logic/quote';
import prompt from '@shared/prompts/f5_cards.txt?raw';
import { app, askUp, cloudOpen, closedReason } from '../app/core';
import { tariffFeature } from './features';
import { REGION_CODES } from './consent';
import type { TariffFile } from '../data/tariffFile';

function tariffInput(text: string, paged: boolean) {
  const source = paged ? text.split('\f').map((page, index) => `[Page ${index + 1}]\n${page}`).join('\n\n') : text;
  return { prompt: prompt.trimEnd().replace('{text}', () => source) };
}

function canQueue() {
  const country = app.state.consent.current_country?.toUpperCase();
  return cloudOpen() || (!app.state.online && closedReason() === 'fetch' && !!country && REGION_CODES.includes(country));
}

export async function queueTariff(file: TariffFile) {
  const { repo, store, hybrid } = app;
  const workspace = repo.snap().workspace?.id;
  if (!workspace || !file.text.trim()) return false;
  const desc = hybrid.router.describe(tariffFeature, tariffInput(file.text, file.paged), { mode: 'ONLY_IN_CLOUD' });
  try {
    await hybrid.preview.assertClean?.(desc.text);
  } catch (error) {
    if (error instanceof HybridError && error.kind === 'forbidden_mode') return 'personal' as const;
    throw error;
  }
  const approved = await askUp({ ...desc, canRemember: false }, undefined, true);
  if (approved !== 'send' || !canQueue() || store !== app.store || workspace !== repo.snap().workspace?.id) return false;
  await hybrid.queue.enqueue(tariffFeature, tariffFeature, { ...file, workspace },
    { private: true, bytes: desc.bytes, approved: true });
  if (app.state.online) void hybrid.queue.tick();
  return true;
}

export const readTariffJob: JobHandler = async (job, { payload, modelIndex }) => {
  const { repo, store } = app;
  const workspace = repo.snap().workspace?.id;
  if (!job.approved || !workspace || !payload || typeof payload !== 'object' || Array.isArray(payload) ||
      payload.workspace !== workspace || typeof payload.text !== 'string' || typeof payload.sourceName !== 'string' ||
      typeof payload.paged !== 'boolean') {
    throw new HybridError('bad_request', 'Missing approved tariff text');
  }
  const { text, sourceName, paged } = payload;
  const answer = await app.hybrid.router.run<{ cards: TariffCard[] }>('f5_cards', tariffInput(text, paged), {
    mode: 'ONLY_IN_CLOUD', consentGiven: true, modelIndex, stepDown: false,
  });
  if (repo !== app.repo || store !== app.store || workspace !== repo.snap().workspace?.id || !cloudOpen()) {
    throw new HybridError('bad_request', 'Workspace or consent changed');
  }
  if (!answer.value) throw new HybridError('bad_output', 'Missing tariff cards');
  // The topic is the model's own words, shown as a label: its markdown marks go. The quote must stay the tariff's words.
  const rows = answer.value.cards.map((card) => ({ ...card, topic: typeof card.topic === 'string' ? plainAnswer(card.topic) : card.topic }));
  const { cards, dropped } = checkTariffCards(text, rows, paged);
  await repo.saveTariffCards(workspace, cards.map((card, i) => ({ ...card, id: `${job.id}-${i}`, source_name: sourceName })));
  return { kept: cards.length, dropped };
};
