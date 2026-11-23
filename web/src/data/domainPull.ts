import * as appDomain from '../app/domain';
import { syncPath, localPrivateFields, type DomainRecord } from './schemas';

type FillDerived = (path: string, record: DomainRecord, rows: ReadonlyMap<string, DomainRecord>) => DomainRecord;

export function pulledRecord(path: string, value: DomainRecord, previous: DomainRecord | undefined, rows: ReadonlyMap<string, DomainRecord>): DomainRecord {
  const derived = syncPath(path)?.domain?.derived;
  const fill = (appDomain as { fillDerived?: FillDerived }).fillDerived;
  const result = { ...value, ...localPrivateFields(previous) };
  if (fill && derived?.length) {
    const filled = fill(path, structuredClone(result), new Map([...rows].map(([key, row]) => [key, structuredClone(row)])));
    for (const name of derived) if (Object.hasOwn(filled, name)) result[name] = filled[name];
  }
  return result;
}
