import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// Shared role names mapped to the existing web and Android names.
const roles = {
  background: ['bg', 'background'],
  surface: ['surface', 'surface'],
  raised: ['raised', 'raised'],
  text: ['text', 'text'],
  second_text: ['text2', 'secondText'],
  second_on_raised: ['second-on-raised', 'secondOnRaised'],
  line: ['line', 'line'],
  main: ['main', 'main'],
  main_text: ['main-text', 'mainText'],
  device: ['device', 'deviceChip'],
  device_text: ['device-text', 'deviceChipText'],
  cloud: ['cloud', 'cloudChip'],
  cloud_text: ['cloud-text', 'cloudChipText'],
  wait: ['wait', 'waiting'],
  wait_text: ['wait-text', 'waitingText'],
  error: ['error', 'error'],
  error_on_raised: ['error-on-raised', 'errorOnRaised'],
  accent: ['accent', 'accent'],
  focus: ['focus', 'focus'],
  shade: ['shade', 'shade'],
};
// Optional roles from the 2026-11-24 redesign. A theme without one gets the role it falls back to.
const optionalRoles = {
  hair: ['hair', 'hair', 'line'],
  ok: ['ok', 'ok', 'text'],
  accent_text: ['accent-text', 'accentText', 'text'],
};
const allRoles = { ...roles, ...Object.fromEntries(Object.entries(optionalRoles).map(([role, [web, android]]) => [role, [web, android]])) };

function withOptional(colors) {
  const out = { ...colors };
  for (const [role, [, , fallback]] of Object.entries(optionalRoles)) out[role] ??= colors[fallback];
  return out;
}

const surfaces = ['background', 'surface', 'raised'];
const textPairs = {
  text: surfaces,
  second_text: surfaces,
  second_on_raised: ['raised'],
  ok: surfaces,
  accent_text: surfaces,
  main_text: ['main'],
  device_text: ['device'],
  cloud_text: ['cloud'],
  wait_text: ['wait'],
  error: surfaces,
  error_on_raised: ['raised'],
  background: ['error'],
  surface: ['error'],
};
const uiPairs = {
  accent: ['background'],
  line: surfaces,
  focus: [...surfaces, 'wait'],
};

const themeFile = new URL('../shared/tables/theme.json', import.meta.url);
const fallbackFile = new URL('../web/kit/shell-theme.json', import.meta.url);
const hexColor = /^#[\da-f]{6}$/i;
// error is left out on purpose: a chart slice is not an error.
const seriesRoles = ['accent', 'main', 'text', 'second_text'];

function rgb(hex) {
  return hex.slice(1).match(/../g).map((part) => parseInt(part, 16));
}

function luminance(hex) {
  const linear = rgb(hex).map((value) => {
    const channel = value / 255;
    return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

function contrast(a, b) {
  const values = [luminance(a), luminance(b)];
  return (Math.max(...values) + 0.05) / (Math.min(...values) + 0.05);
}

function validatePalette(label, given) {
  for (const role of Object.keys(roles)) {
    if (typeof given?.[role] !== 'string' || !hexColor.test(given[role])) {
      throw new Error(`${label}: ${role} needs a #RRGGBB colour`);
    }
  }
  for (const role of Object.keys(optionalRoles)) {
    if (given[role] !== undefined && (typeof given[role] !== 'string' || !hexColor.test(given[role]))) {
      throw new Error(`${label}: ${role} needs a #RRGGBB colour`);
    }
  }
  const colors = withOptional(given);
  const faults = [];
  for (const [minimum, pairs] of [[4.5, textPairs], [3, uiPairs]]) {
    for (const [foreground, backgrounds] of Object.entries(pairs)) {
      for (const background of backgrounds) {
        const ratio = contrast(colors[foreground], colors[background]);
        if (ratio < minimum) {
          faults.push(`${label}: ${foreground} on ${background} is ${ratio.toFixed(2)}:1, needs ${minimum}:1`);
        }
      }
    }
  }
  if (faults.length) throw new Error(faults.join('\n'));
}

function defaultSeries(colors) {
  const distinct = new Set(seriesRoles.map((role) => colors[role].toUpperCase()));
  const series = [...distinct].filter((color) => contrast(color, colors.surface) >= 3);
  if (series.length === 1) {
    // A second shade a person can tell apart: text mixed towards the surface, as far as 3:1 allows.
    const background = rgb(colors.surface);
    const ink = rgb(colors.text);
    for (const share of [0.4, 0.3, 0.2, 0.1]) {
      const mix = `#${ink.map((value, i) => Math.round(value + (background[i] - value) * share)
        .toString(16).padStart(2, '0')).join('').toUpperCase()}`;
      if (mix !== series[0] && contrast(mix, colors.surface) >= 3) { series.push(mix); break; }
    }
  }
  return series;
}

function validateSeries(label, colors, surface) {
  if (!Array.isArray(colors) || colors.length < 2 || colors.length > 8) {
    throw new Error(`${label}: series needs a list of 2 to 8 #RRGGBB colours`);
  }
  const seen = new Map();
  for (const [index, color] of colors.entries()) {
    const entry = `${label}: series ${index + 1}`;
    if (typeof color !== 'string' || !hexColor.test(color)) {
      throw new Error(`${entry} needs a #RRGGBB colour`);
    }
    const key = color.toUpperCase();
    if (seen.has(key)) throw new Error(`${entry} is a duplicate of series ${seen.get(key)} (${color})`);
    seen.set(key, index + 1);
    const ratio = contrast(color, surface);
    if (ratio < 3) throw new Error(`${entry} (${color}) on surface is ${ratio.toFixed(2)}:1, needs 3:1`);
  }
}

function paletteSeries(label, { light, dark, series }) {
  if (series !== undefined && (!series || typeof series !== 'object' || Array.isArray(series))) {
    throw new Error(`${label} light: series needs an object with a light list and optional dark list`);
  }
  const lightSeries = series === undefined ? defaultSeries(light) : series.light;
  validateSeries(`${label} light`, lightSeries, light.surface);
  const darkSeries = series === undefined
    ? (dark ? defaultSeries(dark) : lightSeries)
    : (series.dark === undefined ? lightSeries : series.dark);
  if (dark || darkSeries !== lightSeries) {
    validateSeries(`${label} dark`, darkSeries, (dark ?? light).surface);
  }
  return { light: lightSeries, dark: darkSeries };
}

export function loadTheme() {
  let source;
  try {
    source = readFileSync(themeFile, 'utf8');
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    source = readFileSync(fallbackFile, 'utf8');
  }
  const { default: name, palettes } = JSON.parse(source);
  if (typeof name !== 'string' || !name.trim() || !palettes || !Object.hasOwn(palettes, name)) {
    throw new Error('theme.json: default must name a palette');
  }
  let selectedSeries;
  for (const [label, palette] of Object.entries(palettes)) {
    validatePalette(`${label} light`, palette?.light);
    if (palette?.dark !== undefined) validatePalette(`${label} dark`, palette.dark);
    const series = paletteSeries(label, palette);
    if (label === name) selectedSeries = series;
  }
  const chosen = palettes[name];
  return { name, ...chosen, light: withOptional(chosen.light), ...(chosen.dark ? { dark: withOptional(chosen.dark) } : {}), series: selectedSeries };
}

export function themeCss({ light, dark, series }) {
  const roleProperties = (mode, colors) => [`  color-scheme: ${mode};`, ...Object.entries(allRoles)
    .map(([role, [name]]) => `  --${name}: ${withOptional(colors)[role]};`)];
  const seriesProperties = (colors, count = colors.length) => [
    `  --series-count: ${colors.length};`,
    ...Array.from({ length: count }, (_, i) => `  --series-${i + 1}: ${colors[i] ?? 'initial'};`),
  ];
  const css = (properties) => `:root {\n${properties.join('\n')}\n}`;
  const lightCss = css([...roleProperties('light', light), ...seriesProperties(series.light)]);
  const darkProperties = dark ? roleProperties('dark', dark) : [];
  if (series.dark !== series.light) {
    darkProperties.push(...seriesProperties(series.dark, Math.max(series.light.length, series.dark.length)));
  }
  return darkProperties.length
    ? `${lightCss}\n@media (prefers-color-scheme: dark) { ${css(darkProperties)} }`
    : lightCss;
}

export function themePlugin() {
  const id = 'virtual:app-theme.css';
  const resolved = `\0${id}`;
  return {
    name: 'app-theme',
    resolveId(source) { if (source === id) return resolved; },
    load(source) {
      if (source !== resolved) return;
      this.addWatchFile(fileURLToPath(themeFile));
      this.addWatchFile(fileURLToPath(fallbackFile));
      return themeCss(loadTheme());
    },
    transformIndexHtml() {
      const { light, dark } = loadTheme();
      const meta = (colors, media) => ({ tag: 'meta', attrs: { name: 'theme-color', content: colors.text, ...media } });
      return dark ? [meta(light, { media: '(prefers-color-scheme: light)' }), meta(dark, { media: '(prefers-color-scheme: dark)' })] : [meta(light)];
    },
  };
}

function generateAndroid(kotlinDir, resDir, { name, light, dark, series }) {
  const escapedName = name.replace(/[\u0000-\u001f\u007f-\u009f"\\$]/g,
    (char) => `\\u${char.charCodeAt(0).toString(16).padStart(4, '0')}`);
  const color = (hex) => `Color(0xFF${hex.slice(1).toUpperCase()})`;
  const seriesList = (colors) => `listOf(${colors.map(color).join(', ')})`;
  const palette = (colors, isDark, chartColors) => `Palette(\n        name = "${escapedName}",\n        dark = ${isDark},\n${Object.entries(allRoles)
    .map(([role, [, field]]) => `        ${field} = ${color(withOptional(colors)[role])},`).join('\n')}\n        series = ${seriesList(chartColors)},\n    )`;
  const lightPalette = palette(light, false, series.light);
  let darkPalette = 'null';
  if (dark) darkPalette = palette(dark, true, series.dark);
  else if (series.dark !== series.light) darkPalette = `light.copy(series = ${seriesList(series.dark)})`;
  const kotlin = `// Generated from theme.json.\npackage com.midknightltd.delaydue.ui\n\nimport androidx.compose.ui.graphics.Color\n\ninternal object GeneratedTheme {\n    val light = ${lightPalette}\n    val dark: Palette? = ${darkPalette}\n}\n`;
  const write = (directory, file, data) => {
    mkdirSync(directory, { recursive: true });
    writeFileSync(join(directory, file), data);
  };
  const resources = (colors) => `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="bg">${colors.background}</color>\n    <bool name="theme_dark_system_icons">${luminance(colors.background) >= Math.sqrt(1.05 * 0.05) - 0.05}</bool>\n</resources>\n`;
  write(kotlinDir, 'GeneratedTheme.kt', kotlin);
  write(join(resDir, 'values'), 'theme-colors.xml', resources(light));
  // Overwrite any prior night resources when the app removes its dark palette.
  write(join(resDir, 'values-night'), 'theme-colors.xml', resources(dark ?? light));
}

export const checkPalette = validatePalette;

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [flag, kotlinDir, resDir] = process.argv.slice(2);
    if (flag !== '--android' || !kotlinDir || !resDir) throw new Error('Usage: node tools/theme.mjs --android <kotlin-dir> <res-dir>');
    generateAndroid(kotlinDir, resDir, loadTheme());
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
