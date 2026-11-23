/// <reference types="node" />
// The theme supplies colours; tokens.css owns type size, radius, spacing and icon size.
import { describe, it, expect } from 'vitest';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const SRC = fileURLToPath(new URL('../../src', import.meta.url));
const DIRS = ['screens', 'app', 'ui'];
const RULES: Array<[string, RegExp]> = [
  ['px size', /\b\d+(?:\.\d+)?px\b/],
  // A style object may only pass data in as custom properties (style={{ '--fill': ... }}).
  ['inline style', /\bstyle=\{\{(?!\s*'--)/],
  ['numeric size', /(?<![.\w])(?:size|width|height|maxWidth|minWidth|gap|margin|padding|fontSize|borderRadius)\s*[=:]\s*\{?\s*(?:[^}]*\?\s*)?\d/],
];

export function themeFaults(): string[] {
  const out: string[] = [];
  for (const d of DIRS) {
    for (const f of readdirSync(join(SRC, d))) {
      if (!/\.(tsx?|jsx?)$/.test(f)) continue;
      readFileSync(join(SRC, d, f), 'utf8').split('\n').forEach((line: string, i: number) => {
        for (const [name, re] of RULES) if (re.test(line)) out.push(`${d}/${f}:${i + 1} ${name}: ${line.trim().slice(0, 90)}`);
      });
    }
  }
  return out;
}

describe('theme lives in one file', () => {
  it('uses no raw colour anywhere in web src', () => {
    const colour = /(?<![&\w])#(?:[\da-f]{3}|[\da-f]{4}|[\da-f]{6}|[\da-f]{8})\b|\b(?:rgba?|hsla?|hwb|lab|lch|oklab|oklch)\(|(?:[:,]\s*|['"])(?:black|white)(?=\s*[;),'"])/i;
    const faults = readdirSync(SRC, { recursive: true, withFileTypes: true })
      .filter(file => file.isFile() && /\.(?:[jt]sx?|css|svg|html)$/.test(file.name))
      .flatMap(file => readFileSync(join(file.parentPath, file.name), 'utf8').split('\n')
        .flatMap((line, index) => colour.test(line) ? [`${file.name}:${index + 1}: ${line.trim()}`] : []));
    expect(faults).toEqual([]);
  });

  it('uses no raw px size, inline style or numeric size outside tokens.css', () => {
    expect(themeFaults()).toEqual([]);
  });
});
