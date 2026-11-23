import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { FREE_DAILY_REQUESTS, HEAVY_DAILY_REQUESTS, HEAVY_LIST, HEAVY_ONLY_DAILY_REQUESTS, LIGHT_LIST } from './freeTier';

describe('free tier reference', () => {
  it('matches the ordered model settings and the model table', () => {
    const { parameters } = JSON.parse(readFileSync(new URL('../../firebase/remoteconfig.template.json', import.meta.url), 'utf8'));
    const models = JSON.parse(readFileSync(new URL('../tables/model-allowlist.json', import.meta.url), 'utf8'));
    expect(parameters.cloud_models_heavy.defaultValue.value.split(',')).toEqual(HEAVY_LIST);
    expect(parameters.cloud_models_light.defaultValue.value.split(',')).toEqual(LIGHT_LIST);
    expect(Object.keys(FREE_DAILY_REQUESTS).sort()).toEqual([...models].sort());
  });

  it('counts shared models once and isolates the heavy only share', () => {
    expect(HEAVY_DAILY_REQUESTS).toBe(540);
    expect(HEAVY_ONLY_DAILY_REQUESTS).toBe(20);
  });
});
