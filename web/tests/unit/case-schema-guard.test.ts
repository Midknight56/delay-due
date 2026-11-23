import { describe, expect, it } from 'vitest';
import { schemaGuard } from '../../src/data/schemas';
import records from '../../../shared/fixtures/logic/domain_records.json';

const verdict = records.cases as Record<string, unknown>;
const blanks = { flight_no: null, incident_date: null, sched_arrival: null, actual_arrival: null };

// The case schema's if/then rules use "not" and "allOf" inside "if": a draft may hold blank flight fields, later states may not.
describe('case schema guard: conditional rules', () => {
  it('saves a draft with all 4 flight fields blank', () => {
    expect(schemaGuard.check('case.schema.json', { ...verdict, ...blanks, state: 'draft' }).ok).toBe(true);
  });
  it('refuses a verdict with a blank flight number', () => {
    expect(schemaGuard.check('case.schema.json', { ...verdict, flight_no: null }).ok).toBe(false);
  });
  it('refuses a delay verdict with a blank arrival, and takes it for a cancellation', () => {
    expect(schemaGuard.check('case.schema.json', { ...verdict, actual_arrival: null }).ok).toBe(false);
    expect(schemaGuard.check('case.schema.json', { ...verdict, incident_type: 'cancellation', actual_arrival: null }).ok).toBe(true);
  });
  it('takes the full verdict sample as it is', () => {
    expect(schemaGuard.check('case.schema.json', verdict).ok).toBe(true);
  });
});
