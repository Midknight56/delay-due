import domain from '../schemas/domain_enums.json';

const classes = new Set(domain.$defs.reason_class.enum);
type CheckResult = { ok: true } | { ok: false; reason: string };

function normalizeQuote(text: string): string {
  // Match runs of Unicode whitespace and common curly quotes while keeping the original case.
  return text.replace(/[‘’]/g, "'").replace(/[“”]/g, '"').replace(/\p{White_Space}+/gu, ' ').replace(/^ +| +$/g, '');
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
  return normalizeQuote(noticeText).includes(quote)
    ? { ok: true }
    : { ok: false, reason: 'The quote was not found in the notice.' };
}
