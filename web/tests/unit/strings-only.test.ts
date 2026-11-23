/// <reference types="node" />
// Every user facing line comes from shared/tables/strings.en.json, the one source the web, Android and iPhone apps read.
// Fails on words written straight into a screen, the shell, the UI parts: JSX text, a text prop
// (title, label, aria-label, placeholder, alt), a toast or error string, or a quoted sentence.
import { describe, it, expect } from 'vitest';
import { mkdtempSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const SRC = fileURLToPath(new URL('../../src', import.meta.url));
const files = (src: string) =>
  ['screens', 'app', 'ui'].flatMap((d) => readdirSync(join(src, d)).filter((f) => /\.(tsx?|jsx?)$/.test(f)).map((f) => join(d, f)));
// Code words that look like text but are not shown: CSS classes, ids, routes, keys, enum values, file and MIME types.
const CODE = /^[\w./:#@%+*=-]*$|^(?:[a-z][\w-]*)(?: [a-z][\w-]*)*$/;

export function literalFaults(src = SRC): string[] {
  const out: string[] = [];
  for (const rel of files(src)) {
    const lines = readFileSync(join(src, rel), 'utf8').split(/\r?\n/);
    lines.forEach((raw, i) => {
      const line = raw.replace(/\/\/.*$/, '').replace(/\/\*.*?\*\//g, '');
      if (/^\s*(\*|import |export \* )/.test(line)) return;
      const hits: string[] = [];
      // JSX text between tags: >Words here<
      for (const m of line.matchAll(/(?<![=-])>([^<>{}]*[A-Za-z]{2,}[^<>{}]*)</g)) if (!/^\s*$/.test(m[1]!) && !/=>|&&|\|\||[()=?:;,]/.test(m[1]!)) hits.push(m[1]!.trim());
      // Text props written as plain strings.
      for (const m of line.matchAll(/\b(?:title|label|aria-label|placeholder|alt|text)=["']([^"']*[A-Za-z][^"']*)["']/g)) hits.push(m[1]!);
      // Quoted strings with a capital start and a space, or ending in a full stop: sentences.
      for (const m of line.matchAll(/(['"`])((?:(?!\1).)*)\1/g)) {
        const s = m[2]!;
        if (s.includes('${') && !/[A-Za-z]{3,} [A-Za-z]{3,}/.test(s.replace(/\$\{[^}]*\}/g, ''))) continue;
        if (CODE.test(s)) continue;
        if (/^[A-Z][a-z]+(?: [A-Za-z][\w']*)+|[a-z]{3,}[.!?]$|^[A-Z][a-z]{2,}$/.test(s.replace(/\$\{[^}]*\}/g, 'X'))) hits.push(s);
      }
      const at = `${rel.split('\\').join('/')}:${i + 1}`;
      for (const h of hits) out.push(`${at} ${h.slice(0, 70)}`);
    });
  }
  return out;
}

describe('user facing words live in strings.en.json', () => {
  it('no text written straight into a screen, the shell, the UI parts ', () => {
    expect(literalFaults()).toEqual([]);
  });

  it('finds the same literal text faults in LF and CRLF source', () => {
    const dir = mkdtempSync(join(tmpdir(), 'kit-strings-eol-'));
    try {
      const outcomes = ['\n', '\r\n'].map((eol) => {
        for (const rel of files(SRC)) {
          const target = join(dir, rel);
          mkdirSync(dirname(target), { recursive: true });
          writeFileSync(target, readFileSync(join(SRC, rel), 'utf8').replace(/\r?\n/g, eol));
        }
        return literalFaults(dir);
      });
      expect(outcomes[1]).toEqual(outcomes[0]);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe('every key the web code asks for exists', () => {
  it('t("...") keys, the country names are all in strings.en.json', async () => {
    const strings = { ...(await import('../../../shared/tables/strings.en.json')).default, ...(await import('../../../shared/tables/strings.domain.en.json')).default } as Record<string, string>;
    const regions = (await import('../../../shared/rules/cloud-regions.json')).default as { codes: string[] };
    const missing: string[] = [];
    const walk = (d: string): string[] => readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(join(d, e.name)) : [join(d, e.name)]));
    for (const f of walk(SRC).filter((x) => /\.tsx?$/.test(x))) {
      for (const m of readFileSync(f, 'utf8').matchAll(/\bt\('([\w.]+)'/g)) if (!(m[1]! in strings)) missing.push(`${f.slice(SRC.length + 1)}: ${m[1]}`);
    }
    for (const c of [...regions.codes.map((x) => x.toUpperCase()), 'GB', 'IE', 'FR', 'DE', 'MX', 'BS', 'BB', 'TT', 'ZZ']) if (!(`country.${c}` in strings)) missing.push(`country.${c}`);
    const { features, modelTest } = await import('../../src/ai/features');
    for (const id of [modelTest.id, 'task', ...features.map((f) => f.id)]) if (!(`up.feature_${id}` in strings)) missing.push(id);
    expect(missing).toEqual([]);
  });
});
