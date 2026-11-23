import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const rules = readFileSync(new URL('../firebase/firestore.rules', import.meta.url), 'utf8');
const pairs = { validWorkspace: 'workspace', validJob: 'job' };

function mismatches(text: string): string[] {
  const lists = new Map(
    [...text.matchAll(/function (valid\w+)\(d\)\s*\{\s*return keysExact\(d, \[([^\]]*)\]\)/g)]
      .map((match) => [match[1], [...match[2].matchAll(/'([a-z0-9_]+)'/g)].map((key) => key[1]).sort()]),
  );
  return Object.entries(pairs).flatMap(([fn, name]) => {
    const schema = JSON.parse(readFileSync(new URL(`../shared/schemas/${name}.schema.json`, import.meta.url), 'utf8'));
    const expected: string[] = schema.required.sort();
    const actual = lists.get(fn);
    return JSON.stringify(actual) === JSON.stringify(expected) ? [] : [`${fn}: [${actual ?? ''}] should be [${expected}]`];
  });
}

describe('rules and schema fields', () => {
  it('require the same exact fields', () => expect(mismatches(rules)).toEqual([]));

  it('detects a dropped or renamed field', () => {
    expect(mismatches(rules.replace("'name',", ''))).toHaveLength(1);
    expect(mismatches(rules.replace("'payload_ref'", "'payload_path'"))[0]).toContain('payload_path');
  });
});
