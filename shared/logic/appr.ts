import pack from '../rules/ca-appr.json';

export function apprRule<Value>(id: string) {
  const row = pack.rules.find((rule) => rule.id === id);
  if (!row) throw new Error(`Missing APPR rule: ${id}`);
  return { section: row.section, value: row.value as Value };
}

export const compensationArticle = pack.compensation_article;
