import { afterEach, describe, expect, it, vi } from 'vitest';

async function shellTelemetry(strict: boolean) {
  vi.resetModules();
  vi.stubEnv('DEV', strict);
  const { features, modelTest } = await import('../../src/ai/features');
  const register = (id: string) => features.push({ ...modelTest, id });
  register('f7_cuts');
  const { app } = await import('../../src/app/core');
  return { app, register };
}

afterEach(() => vi.unstubAllEnvs());

describe('shell feature telemetry', () => {
  it('logs registered features and the model check', async () => {
    const { app } = await shellTelemetry(true);
    const { logWhy } = await import('../../src/app/events');
    logWhy('f7_cuts', 'quota');
    expect(app.telemetry.log('wait_cloud_shown', { feature: 'model_test' })).toBe(true);
    expect(app.events.filter(({ name }) => name === 'wait_cloud_shown')).toEqual(
      ['f7_cuts', 'model_test'].map((feature) => ({ name: 'wait_cloud_shown', params: { feature } })),
    );
  });

  it('accepts a feature registered after telemetry was created', async () => {
    const { app, register } = await shellTelemetry(true);
    const params = { feature: 'late_feature' };
    expect(() => app.telemetry.log('wait_cloud_shown', params)).toThrow(/telemetry:/);
    register('late_feature');
    expect(app.telemetry.log('wait_cloud_shown', params)).toBe(true);
    expect(app.events).toEqual([{ name: 'wait_cloud_shown', params }]);
  });

  it('throws for unknown features in strict builds and drops them in release builds', async () => {
    const strict = await shellTelemetry(true);
    expect(() => strict.app.telemetry.log('wait_cloud_shown', { feature: 'f9_none' })).toThrow(/telemetry:/);
    const release = await shellTelemetry(false);
    expect(release.app.telemetry.log('wait_cloud_shown', { feature: 'f9_none' })).toBe(false);
    expect(release.app.events).toEqual([]);
  });
});
