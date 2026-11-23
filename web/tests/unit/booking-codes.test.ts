import { describe, expect, it } from 'vitest';
import { scrubNotice } from '../../src/data/cases';
import golden from '../../../shared/fixtures/logic/booking_codes.json';

const removed = (line: string) => scrubNotice(line, { booking_ref: null, passenger_names: [] }) === '';

describe('booking code rule, through the notice scrub both readers get', () => {
  it.each(golden.cases)('$line', ({ line, removed: expected }) => {
    expect(removed(line)).toBe(expected);
  });
});
