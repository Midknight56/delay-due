import defaults from '@shared/tables/case_defaults.json';
import type { DomainRecord } from './schemas';

export type CaseState = 'draft' | 'verdict' | 'sent' | 'answered';

export interface CaseRecord extends DomainRecord {
  id: string;
  flight_no: string;
  incident_date: string;
  state: CaseState;
  created_at: string;
}

export function draftCase(id: string, stamp: string): CaseRecord {
  return { ...defaults.draft, id, state: 'draft', created_at: stamp, updated_at: stamp };
}

export function caseFlight(record: CaseRecord): string | null {
  return record.flight_no === defaults.draft.flight_no ? null : record.flight_no;
}

export function caseDate(record: CaseRecord): string | null {
  return record.incident_date === defaults.draft.incident_date ? null : record.incident_date;
}
