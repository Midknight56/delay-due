import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';
import { bytesText } from './bytes';

const { cases } = JSON.parse(readFileSync(new URL('../fixtures/logic/bytes_text.json', import.meta.url), 'utf8')) as {
  cases: Array<{ input: number; expect: string }>;
};

it.each(cases)('formats $input bytes as $expect', ({ input, expect: formatted }) => {
  expect(bytesText(input)).toBe(formatted);
});
