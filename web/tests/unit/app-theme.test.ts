/// <reference types="node" />
import { execFileSync, spawnSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, symlinkSync, unlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, expect, it } from 'vitest';
import { copper, darkCopper, darkSeries, series, theme } from '../theme-fixture';

const shell = fileURLToPath(new URL('../../../', import.meta.url));
const vite = join(shell, 'web/node_modules/vite/bin/vite.js');
let copy: string;
let dependencies: string;
let linked = false;

beforeAll(() => {
  copy = mkdtempSync(join(realpathSync(tmpdir()), 'app-theme-'));
  mkdirSync(join(copy, 'web'));
  for (const path of ['shared', 'tools/theme.mjs', 'firebase/remoteconfig.template.json', 'PRIVACY.md', 'web/src', 'web/kit', 'web/public', 'web/index.html',
    'web/package.json', 'web/vite.config.ts', 'web/privacy-page.mjs', 'web/tsconfig.json']) {
    mkdirSync(join(copy, path, '..'), { recursive: true });
    cpSync(join(shell, path), join(copy, path), { recursive: true });
  }
  dependencies = join(copy, 'web/node_modules');
  symlinkSync(join(shell, 'web/node_modules'), dependencies, 'junction');
  linked = true;
  writeFileSync(join(copy, 'shared/tables/theme.json'), JSON.stringify(theme()));
});

afterAll(() => {
  if (linked) unlinkSync(dependencies);
  if (copy) rmSync(copy, { recursive: true, force: true });
});

function builtCss(output: string) {
  mkdirSync(join(copy, 'web', output));
  execFileSync(process.execPath, [vite, 'build', '--configLoader', 'runner', '--mode', 'e2e', '--outDir', output], {
    cwd: join(copy, 'web'), encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true,
  });
  const assets = join(copy, 'web', output, 'assets');
  return readdirSync(assets).filter(name => name.endsWith('.css'))
    .map(name => readFileSync(join(assets, name), 'utf8')).join('\n');
}

function withTheme(data: object | null, check: () => void) {
  const path = join(copy, 'shared/tables/theme.json');
  if (data) writeFileSync(path, JSON.stringify(data));
  else unlinkSync(path);
  try {
    check();
  } finally {
    writeFileSync(path, JSON.stringify(theme()));
  }
}

function androidTheme(output: string) {
  return spawnSync(process.execPath, [join(copy, 'tools/theme.mjs'), '--android',
    join(copy, output, 'kotlin'), join(copy, output, 'res')], {
    encoding: 'utf8', windowsHide: true,
  });
}

it('builds web CSS from the copied app theme', () => {
  const css = builtCss('dist-copper');
  for (const [role, value] of Object.entries({ bg: copper.background, text: copper.text, main: copper.main, device: copper.device })) {
    expect(css.match(new RegExp(`--${role}:\\s*(#[a-f0-9]+)\\b`, 'i'))?.[1]?.toUpperCase(), role).toBe(value);
  }
  expect(css).not.toContain('prefers-color-scheme:dark');
});

it('writes series CSS properties from the active palette', () => {
  withTheme(theme(copper, undefined, series), () => {
    const css = builtCss('dist-series');
    expect(css).toMatch(/--series-1:\s*#006152/i);
    expect(css).toMatch(/--series-2:\s*#8b3472/i);
    expect(css).toMatch(/--series-count:\s*3/);
  });
});

it('rejects a series colour below 3:1 on the light surface', () => {
  withTheme(theme(copper, undefined, [copper.surface, ...series]), () => {
    const result = androidTheme('generated-low-series');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire light: series 1.*surface.*1\.00:1.*3:1/i);
  });
});

it('rejects duplicate series colours regardless of case', () => {
  withTheme(theme(copper, undefined, [series[1], series[1].toLowerCase()]), () => {
    const result = androidTheme('generated-duplicate-series');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire light: series 2.*duplicate.*series 1/i);
  });
});

it('uses the light series when the dark series is absent', () => {
  const common = ['#A66939', '#A46390'];
  withTheme(theme(copper, darkCopper, common), () => {
    const css = builtCss('dist-series-dark-fallback');
    expect(css).toMatch(/prefers-color-scheme:\s*dark/i);
    expect(css).toMatch(/--series-1:\s*#a66939/i);
    expect(css.match(/--series-1:\s*(#[a-f0-9]+)/ig)).toHaveLength(1);
    const result = androidTheme('generated-series-dark-fallback');
    expect(result.status, result.stderr).toBe(0);
    const kotlin = readFileSync(join(copy, 'generated-series-dark-fallback/kotlin/GeneratedTheme.kt'), 'utf8');
    expect(kotlin.match(/series = listOf\(Color\(0xFFA66939\), Color\(0xFFA46390\)\)/g)).toHaveLength(2);
  });
});

it('uses role defaults without the error colour when series is absent', () => {
  withTheme(theme(), () => {
    const result = androidTheme('generated-default-series');
    expect(result.status, result.stderr).toBe(0);
    const kotlin = readFileSync(join(copy, 'generated-default-series/kotlin/GeneratedTheme.kt'), 'utf8');
    expect(kotlin).toContain('series = listOf(Color(0xFFC0622B), Color(0xFF1E2422), Color(0xFF414743))');
  });
});

it('checks inherited light series against the dark surface', () => {
  withTheme(theme(copper, darkCopper, ['#1F2A25', series[1]]), () => {
    const result = androidTheme('generated-low-series-dark-fallback');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire dark: series 1.*surface.*1\.00:1.*3:1/i);
  });
});

it('checks each configured palette, including an unselected palette with a dark series', () => {
  const selected = theme();
  const muted = theme(copper, darkCopper, series, [darkSeries[0], darkCopper.surface]);
  const palettes = { ...selected.palettes, Muted: muted.palettes['Copper wire'] };
  withTheme({ ...selected, palettes }, () => {
    const result = androidTheme('generated-invalid-unselected');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Muted dark: series 2.*surface.*1\.00:1.*3:1/i);
  });
});

it.each([
  { light: [series[0]] },
  { light: Array(9).fill(series[0]) },
  { light: [series[0], '#123'] },
  { dark: darkSeries },
  { light: series, dark: null },
  null,
])('rejects a malformed series (%j)', (badSeries) => {
  withTheme({ default: 'Copper wire', palettes: { 'Copper wire': { light: copper, series: badSeries } } }, () => {
    const result = androidTheme('generated-malformed-series');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire (light|dark): series/i);
  });
});

it('generates each explicit Android series in order', () => {
  withTheme(theme(copper, darkCopper, series, darkSeries), () => {
    const result = androidTheme('generated-explicit-series');
    expect(result.status, result.stderr).toBe(0);
    const kotlin = readFileSync(join(copy, 'generated-explicit-series/kotlin/GeneratedTheme.kt'), 'utf8');
    expect(kotlin).toContain('series = listOf(Color(0xFF006152), Color(0xFF8B3472), Color(0xFF284C79))');
    expect(kotlin).toContain('series = listOf(Color(0xFF72DDBD), Color(0xFFF5AFE0))');
  });
});

it('keeps the default series distinct even when every eligible role has the same colour', () => {
  const inkRoles = new Set(['text', 'second_text', 'second_on_raised', 'line', 'main_text', 'device_text',
    'cloud_text', 'wait_text', 'error', 'error_on_raised', 'accent', 'focus', 'shade']);
  const mono = Object.fromEntries(Object.keys(copper).map(role => [role, inkRoles.has(role) ? '#000000' : '#FFFFFF']));
  withTheme(theme(mono as typeof copper), () => {
    const result = androidTheme('generated-monochrome-series');
    expect(result.status, result.stderr).toBe(0);
    const kotlin = readFileSync(join(copy, 'generated-monochrome-series/kotlin/GeneratedTheme.kt'), 'utf8');
    expect(kotlin).toContain('series = listOf(Color(0xFF000000), Color(0xFF666666))');
  });
});

it('uses a dark series on the light surface when there are no dark roles', () => {
  withTheme(theme(copper, undefined, series, ['#284C79', '#006152']), () => {
    const css = builtCss('dist-dark-series-only');
    expect(css).toMatch(/prefers-color-scheme:\s*dark[^}]*--series-1:\s*#284c79/i);
    expect(css).not.toMatch(/color-scheme:\s*dark\b(?!\s*\))/i);
    const result = androidTheme('generated-dark-series-only');
    expect(result.status, result.stderr).toBe(0);
    const kotlin = readFileSync(join(copy, 'generated-dark-series-only/kotlin/GeneratedTheme.kt'), 'utf8');
    expect(kotlin).toContain('val dark: Palette? = light.copy(series = listOf(Color(0xFF284C79), Color(0xFF006152)))');
  });
});

it('generates the Android palette and window background from the copied app theme', () => {
  const result = androidTheme('generated-copper');
  expect(result.status, result.stderr).toBe(0);
  const kotlin = readFileSync(join(copy, 'generated-copper/kotlin/GeneratedTheme.kt'), 'utf8');
  expect(kotlin).toContain('"Copper wire"');
  for (const [role, value] of Object.entries({ background: copper.background, text: copper.text, main: copper.main, deviceChip: copper.device })) {
    expect(kotlin).toContain(`${role} = Color(0xFF${value.slice(1)})`);
  }
  expect(readFileSync(join(copy, 'generated-copper/res/values/theme-colors.xml'), 'utf8')).toContain(copper.background);
});

it('rejects grey text on white and names the pair', () => {
  withTheme(theme({ ...copper, background: '#FFFFFF', text: '#999999' }), () => {
    const result = androidTheme('generated-invalid');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire light: text on background.*4\.5:1/);
    expect(() => builtCss('dist-invalid')).toThrow(/Copper wire light: text on background.*4\.5:1/);
  });
});

it('rejects an accent below 3:1 on the background', () => {
  withTheme(theme({ ...copper, accent: copper.background }), () => {
    const result = androidTheme('generated-low-accent');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire light: accent on background.*3:1/);
  });
});

it('uses the shell palette when the app theme is missing', () => {
  withTheme(null, () => {
    const shellTheme = JSON.parse(readFileSync(join(copy, 'web/kit/shell-theme.json'), 'utf8'));
    const expected = shellTheme.palettes[shellTheme.default].light;
    expect(builtCss('dist-fallback').match(/--bg:\s*(#[a-f0-9]+)/i)?.[1]?.toUpperCase()).toBe(expected.background);
    const result = androidTheme('generated-fallback');
    expect(result.status, result.stderr).toBe(0);
    expect(readFileSync(join(copy, 'generated-fallback/kotlin/GeneratedTheme.kt'), 'utf8')).toContain(`main = Color(0xFF${expected.main.slice(1)})`);
  });
});

it('builds the optional dark palette and night window background', () => {
  const dark = {
    ...copper, background: '#151E1B', surface: '#1F2A25', raised: '#29342F', text: '#F7F5F0',
    second_text: '#E8E6E0', second_on_raised: '#E8E6E0', line: '#F7F5F0',
    device: '#153D32', device_text: '#E8E6E0', cloud: '#1E3346', cloud_text: '#E8E6E0',
    wait: '#49351D', wait_text: '#E8E6E0', error: '#F8ABA2', error_on_raised: '#F8ABA2', focus: '#F7F5F0',
  };
  withTheme({ default: 'Copper wire', palettes: { 'Copper wire': { light: copper, dark } } }, () => {
    const css = builtCss('dist-dark');
    expect(css).toMatch(/prefers-color-scheme:\s*dark/i);
    expect(css).toMatch(/--bg:\s*#151e1b/i);
    const result = androidTheme('generated-dark');
    expect(result.status, result.stderr).toBe(0);
    expect(readFileSync(join(copy, 'generated-dark/kotlin/GeneratedTheme.kt'), 'utf8')).toContain('background = Color(0xFF151E1B)');
    expect(readFileSync(join(copy, 'generated-dark/res/values-night/theme-colors.xml'), 'utf8')).toContain(dark.background);
  });
});
