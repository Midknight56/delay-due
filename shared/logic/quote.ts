import domain from '../schemas/domain_enums.json';

const classes = new Set(domain.$defs.reason_class.enum);
type CheckResult = { ok: true } | { ok: false; reason: string };

function normalizeQuote(text: string): string {
  // Match runs of Unicode whitespace and common curly quotes while keeping the original case.
  return text.replace(/[‘’]/g, "'").replace(/[“”]/g, '"').replace(/\p{White_Space}+/gu, ' ').replace(/^ +| +$/g, '');
}

function containsQuote(text: string, quote: string, exact = false): boolean {
  const part = exact ? quote : normalizeQuote(quote);
  return !!part.trim() && (exact ? text : normalizeQuote(text)).includes(part);
}

export function checkRead(read: { class: unknown; quote: unknown }, noticeText: string): CheckResult {
  if (typeof read.class !== 'string' || !classes.has(read.class)) {
    return { ok: false, reason: 'Unknown reason class.' };
  }
  if (typeof read.quote !== 'string') return { ok: false, reason: 'The quote must be text.' };
  if (read.class === 'not_stated') {
    return read.quote === '' ? { ok: true } : { ok: false, reason: 'A not_stated read must have an empty quote.' };
  }
  const quote = normalizeQuote(read.quote);
  if (!quote) return { ok: false, reason: 'A stated reason needs a quote.' };
  return containsQuote(noticeText, read.quote)
    ? { ok: true }
    : { ok: false, reason: 'The quote was not found in the notice.' };
}

export interface TariffCard { topic: string; quote: string; page: number | null }

export function checkTariffCards(text: string, rows: readonly TariffCard[], paged = false) {
  const pages = paged ? text.split('\f') : [text];
  const cards = rows.flatMap(({ topic, quote, page }) => {
    const label = topic.trim();
    const quotedPage = page != null && paged && containsQuote(pages[page - 1] ?? '', quote, true)
      ? page - 1 : pages.findIndex((source) => containsQuote(source, quote, true));
    if (!label || quotedPage < 0) return [];
    return [{ topic: label, quote, page: paged ? quotedPage + 1 : page }];
  });
  return { cards, dropped: rows.length - cards.length };
}
