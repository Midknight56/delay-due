import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { createTelemetry, type EventsTable } from '@kit';
import shellEvents from './tables/events.json';

const events = shellEvents as EventsTable;

describe('shell events', () => {
  it('documents all 38 events and allows fixed values, counts, and app features', () => {
    const privacy = readFileSync(new URL('../PRIVACY.md', import.meta.url), 'utf8');
    expect(Object.keys(events)).toHaveLength(38);
    for (const [name, params] of Object.entries(events)) {
      expect(privacy).toContain(`\`${name}\``);
      const rules: unknown[] = Object.values(params);
      for (const rule of rules) {
        expect(rule === 'int' || rule === 'feature' ||
          (Array.isArray(rule) && rule.every((value) => typeof value === 'string'))).toBe(true);
      }
    }
  });

  it('rejects user text and unknown events', () => {
    const telemetry = createTelemetry({ events, sink: () => undefined, strict: true });
    expect(() => telemetry.log('model_state', { platform: 'my phone', state: 'available' })).toThrow();
    expect(() => telemetry.log('workspace_create', { name: 'My workspace' })).toThrow();
    expect(() => telemetry.log('made_up_event', {})).toThrow();
  });

  it('reports a known event with known values', () => {
    const sent: string[] = [];
    const telemetry = createTelemetry({ events, sink: (name) => sent.push(name), strict: true });
    expect(telemetry.log('model_state', { platform: 'web', state: 'available' })).toBe(true);
    expect(sent).toEqual(['model_state']);
  });

  it.each(['f7_cuts', 'model_test'])('logs the allowed feature %s from the shared table', (feature) => {
    const sent: unknown[] = [];
    const telemetry = createTelemetry({
      events, featureIds: () => ['f7_cuts'], strict: true,
      sink: (name, params) => sent.push({ name, params }),
    });
    expect(telemetry.log('wait_cloud_shown', { feature })).toBe(true);
    expect(sent).toEqual([{ name: 'wait_cloud_shown', params: { feature } }]);
  });

  it('refuses an unregistered feature until it is added to the live list', () => {
    const ids = ['f7_cuts'];
    const options = { events, featureIds: () => ids, sink: () => undefined };
    const strict = createTelemetry({ ...options, strict: true });
    const release = createTelemetry({ ...options, strict: false });
    expect(() => strict.log('wait_cloud_shown', { feature: 'f9_none' })).toThrow(/telemetry:/);
    expect(release.log('wait_cloud_shown', { feature: 'f9_none' })).toBe(false);
    expect(release.refused()).toBe(1);
    ids.push('late_feature');
    expect(strict.log('wait_cloud_shown', { feature: 'late_feature' })).toBe(true);
  });

  it('uses and documents the feature rule for all six feature events', () => {
    const privacy = readFileSync(new URL('../PRIVACY.md', import.meta.url), 'utf8');
    const featureEvents = Object.entries(events).flatMap(([name, params]) =>
      'feature' in params ? [[name, params.feature] as const] : [],
    );
    expect(featureEvents.map(([name]) => name).sort()).toEqual([
      'check_reject', 'consent_end', 'consent_start', 'preview_not_now', 'preview_send', 'wait_cloud_shown',
    ]);
    for (const [name, rule] of featureEvents) {
      expect(rule, name).toBe('feature');
      expect(privacy).toContain(`- \`${name}\` carries feature (a feature name of this app)`);
    }
  });
});
