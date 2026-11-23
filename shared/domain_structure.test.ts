import { readFileSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import { checkCollectionsTable } from './logic/collections';
import collections from './tables/collections.domain.json';
import deviceOnly from './tables/device_only.json';
import records from './fixtures/logic/domain_records.json';

const read = (path: string) => JSON.parse(readFileSync(new URL(`schemas/${path}`, import.meta.url), 'utf8'));
const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);
for (const path of ['domain_enums.json', 'case.schema.json', 'event.schema.json', 'card.schema.json']) ajv.addSchema(read(path));
const valid = (schema: string, value: unknown) => {
  const ok = ajv.validate(schema, value);
  return { ok, errors: ajv.errorsText() };
};

describe('Delay Due records', () => {
  it('keeps cases, events under a case, and cards; derived fields are never device only', () => {
    const table = checkCollectionsTable(collections, deviceOnly);
    expect(Object.keys(table)).toEqual(['cases', 'events', 'cards']);
    expect(table.events.parent).toEqual(['cases']);
    expect(table.cases.derived).toEqual(['amount', 'claim_by', 'answer_due', 'delay_minutes']);
  });

  it('accepts the cloud copy of a full case, a draft case, an event and a card', () => {
    for (const [schema, value] of [['case.schema.json', records.cases], ['case.schema.json', records.draft_case],
      ['event.schema.json', records.events], ['card.schema.json', records.cards]] as const) {
      const { ok, errors } = valid(schema, value);
      expect(ok, `${schema}: ${errors}`).toBe(true);
    }
  });

  it('lists every device only field in the schema that may hold it, and none of them in the cloud samples', () => {
    const props = ['case.schema.json', 'event.schema.json'].flatMap((name) => Object.keys(read(name).properties));
    for (const field of ['booking_ref', 'passenger_names', 'photo_local_id', 'notice_photo']) {
      expect(props).toContain(field);
      expect(deviceOnly).toContain(field);
    }
    const cloud = JSON.stringify(records);
    for (const field of deviceOnly) expect(cloud).not.toContain(`"${field}"`);
  });

  it('lets a draft leave the flight number, date and times blank, but not a verdict', () => {
    const blank = { flight_no: null, incident_date: null, sched_arrival: null, actual_arrival: null };
    expect(valid('case.schema.json', { ...records.draft_case, incident_type: 'delay', ...blank }).ok).toBe(true);
    for (const field of Object.keys(blank)) {
      expect(valid('case.schema.json', { ...records.cases, [field]: null }).ok, field).toBe(false);
    }
  });

  it('lets only a cancellation have no arrival time', () => {
    expect(valid('case.schema.json', { ...records.draft_case, chose_refund: true, actual_arrival: null }).ok).toBe(true);
    expect(valid('case.schema.json', { ...records.cases, actual_arrival: null }).ok).toBe(false);
  });

  it('refuses an unknown class, a one letter flight number and a date that does not exist', () => {
    const bad = { ...records.cases, device_read: { ...records.cases.device_read, class: 'weather' } };
    expect(valid('case.schema.json', bad).ok).toBe(false);
    expect(valid('case.schema.json', { ...records.cases, flight_no: 'A' }).ok).toBe(false);
    expect(valid('case.schema.json', { ...records.cases, incident_date: '2027-02-30' }).ok).toBe(false);
  });
});
