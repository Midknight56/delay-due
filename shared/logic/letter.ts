const requiredSlots = ['NAME', 'BOOKING', 'AMOUNT', 'SECTION'] as const;
type Slot = typeof requiredSlots[number];
type LetterSlots = Partial<Record<Slot, string | null>>;

export interface LetterDraft {
  subject: string;
  body: string;
}

export const builtInLetter: LetterDraft = {
  subject: 'Compensation request for booking {{BOOKING}}',
  body: 'Hello,\n\nI am requesting {{AMOUNT}} in compensation under section {{SECTION}} of the Air Passenger Protection Regulations for the disruption to booking {{BOOKING}}.\n\nThank you,\n{{NAME}}',
};

const slot = /\{\{([^{}\r\n]*)\}\}/g;
const money = /(?:\b(?:CAD|USD|CA|US)[ \t]*)?\$[ \t]*(?:\d+(?:[, \u00a0\u202f]\d{3})*(?:[.,]\d+)?|[.,]\d+)(?:[ \t]*(?:CAD|USD)\b)?/i;
const sectionNumber = /\d+(?:\.\d+)*(?:[ \t]*\([a-z0-9]+\))*/i;
const sectionJoin = /(?:[ \t]*,[ \t]*(?:(?:and|or)[ \t]+)?|[ \t]+(?:and|or|to)[ \t]+|[ \t]*[-–][ \t]*)/i;
const sectionLabel = /(?<![a-z0-9_])(?:subparagraphs?|paragraphs?|subsections?|sections?|ss?\.|§{1,2})[ \t\r\n\u00a0\u202f]*/i;
const bareSection = /(?<![a-z0-9_])\d+(?:\.\d+)*(?:[ \t]*\([a-z0-9]+\))+(?![a-z0-9_])/i;
const labeledSection = sectionLabel.source + sectionNumber.source +
  '(?:' + sectionJoin.source + sectionNumber.source + ')*';
const draftParts = new RegExp([slot.source, money.source, labeledSection, bareSection.source].join('|'), 'gi');

function stripDraftClaims(text: string): string {
  const stripped = text.replace(draftParts, (part) => part.startsWith('{{') ? part : '');
  if (stripped === text) return stripped;
  return stripped
    .replace(/[ \t]{2,}/g, ' ')
    .replace(/^[ \t]*[.,:;]+[ \t]*/gm, '')
    .replace(/([.!?])(?:[ \t]*[.!?])+(?=[ \t]*\r?$)/gm, '$1')
    .trim();
}

export function fillLetter(draft: LetterDraft | null, values: LetterSlots) {
  const template = draft ?? builtInLetter;
  const seen = new Set<Slot>();
  const unfilled = new Set<string>();
  const fill = (text: string) => stripDraftClaims(text).replace(slot, (placeholder, rawName: string) => {
    const name = requiredSlots.find((candidate) => candidate === rawName);
    if (name) {
      seen.add(name);
      const value = values[name];
      if (value?.trim()) return value;
    }
    unfilled.add(rawName);
    return placeholder;
  });
  const subject = fill(template.subject);
  const body = fill(template.body);
  for (const name of requiredSlots) if (!seen.has(name)) unfilled.add(name);
  for (const text of [subject, body]) {
    for (const match of text.matchAll(slot)) unfilled.add(match[1]);
  }
  return { subject, body, unfilledSlots: [...unfilled], canExport: unfilled.size === 0 };
}
