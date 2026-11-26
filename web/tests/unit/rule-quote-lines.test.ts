// The Why list shows each rule pack quote line as its own line. Section 1(2) holds two lines; drawn as one array
// they ran together ("calendar yearssmall carrier", seen in the 25 Nov film).
import { describe, it, expect } from 'vitest';
import { quoteLines } from '../../src/data/ruleQuote';
import pack from '../../../shared/rules/ca-appr.json';

describe('rule pack quote lines', () => {
  it('splits a two line quote into two lines', () => {
    const row = (pack as { rules: { section: string; quote: string | string[] }[] }).rules.find((r) => r.section === '1(2)')!;
    const lines = quoteLines(row.quote);
    expect(lines).toHaveLength(2);
    expect(lines[0].endsWith('calendar years')).toBe(true);
    expect(lines[1].startsWith('small carrier')).toBe(true);
  });
  it('keeps a one line quote as one line', () => {
    expect(quoteLines('  one line ')).toEqual(['one line']);
  });
});
