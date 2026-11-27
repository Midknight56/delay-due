import { describe, expect, it } from 'vitest';
import { requestText } from '../../src/screens/S21Up';
import { t } from '../../src/app/strings';
import { letterFeature } from '../../src/ai/features';

describe('letter request text', () => {
  it('shows the original text when there is no facts block', () => {
    const text = 'Write a short claim letter for a delayed flight.';
    expect(requestText(letterFeature, text)).toBe(text);
  });

  it('shows plain fact rows when the facts block is readable', () => {
    const text = 'Write a short claim letter. Use only these facts: {"flight_no":"ZZ123"}. Keep the slots {{BOOKING}}.';
    const shown = requestText(letterFeature, text);
    expect(shown).toContain(t('up.claim_flight') + ': ZZ123');
    expect(shown).not.toContain('Use only these facts');
  });

  it('shows unavailable when the marked facts block is unreadable', () => {
    const text = 'Write a short claim letter. Use only these facts: {bad json}. Keep the slots {{BOOKING}}.';
    expect(requestText(letterFeature, text)).toBe(t('up.claim_unavailable'));
  });
});
