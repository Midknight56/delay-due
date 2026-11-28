import shellStrings from '@shared/tables/strings.en.json';
import appStrings from '@shared/tables/strings.domain.en.json';
import { joinTables, pickTourCopy } from '@shared/logic/domainTables';

const strings = joinTables<string>(shellStrings, appStrings, 'string key');

/** A string by key, with {name} slots filled. A missing key shows the key, so a test can find it. */
export function t(key: string, vars: Record<string, string | number> = {}): string {
  const s = strings[key] ?? key;
  const plurals = s.replace(/\{(\w+)\|([^{}|]*)\|([^{}|]*)\}/g, (_match, slot, one, many) => Number(vars[slot]) === 1 ? one : many);
  return plurals.replace(/\{(\w+)\}/g, (match, slot) => slot in vars ? String(vars[slot]) : match);
}

export function featureWords(feature: string): string {
  return strings["up.feature_" + feature] ?? t('up.feature_other');
}

/** The setup screen's name hint: the app's own workspace_name_hint when set, else the shell's setup.name_hint. */
export function pickNameHint(table: Record<string, string>): string {
  return table.workspace_name_hint || table['setup.name_hint'] || '';
}

export const nameHint = (): string => pickNameHint(strings);

export const tourCopy = (card: 1 | 2 | 3, hasModel = false) => pickTourCopy(shellStrings, appStrings, card, hasModel);
