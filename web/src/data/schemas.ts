import { createSchemaGuard, type JsonSchema } from '@kit';
import { joinWorkspaceSchemas } from '@shared/logic/domainTables';
import { checkCollectionsTable, type DomainCollectionConfig } from '@shared/logic/collections';
import collections from '@shared/tables/collections.domain.json';
import deviceOnly from '@shared/tables/device_only.json';
import changeSchema from '@shared/schemas/local/change.schema.json';
import { cleanCaseNotice, type CaseRecord } from './cases';
import type { OwnerStore } from './ownerStore';

const schemaFiles = import.meta.glob('../../../shared/schemas/**/*.json', { eager: true, import: 'default' }) as Record<string, JsonSchema>;

export function schemas(appFiles: Record<string, JsonSchema> = {}): Record<string, JsonSchema> {
  const files = Object.fromEntries(Object.entries(schemaFiles).map(([path, schema]) => [
    path.split('/shared/schemas/')[1]!, schema,
  ]));
  Object.assign(files, appFiles);
  files['workspace.schema.json'] = joinWorkspaceSchemas(files['workspace.schema.json']!, files['workspace_fields.schema.json']!);
  return files;
}

export const schemaGuard = createSchemaGuard(schemas());

export function isWorkspaceRecord(value: unknown): boolean {
  return schemaGuard.check('workspace.schema.json', value).ok;
}

export const domainCollections = checkCollectionsTable(collections, deviceOnly);
export type DomainCollection = string;
export type DomainRecord = Record<string, unknown>;

export function isDomainCollection(value: string | undefined): value is DomainCollection {
  return value !== undefined && Object.hasOwn(domainCollections, value);
}

export function childCollections(parent?: string): string[] {
  return Object.keys(domainCollections).filter((kind) =>
    parent === undefined ? !domainCollections[kind]!.parent : domainCollections[kind]!.parent?.includes(parent));
}

const pathPattern = new RegExp(changeSchema.properties.path.pattern);

export function syncPath(path: string): { id: string; domain?: DomainCollectionConfig; kind: string } | undefined {
  if (!pathPattern.test(path)) return;
  const [, workspaceId, top, childId, nested, nestedId] = path.split('/');
  if (!top) return { id: workspaceId!, kind: 'workspace' };
  if (top === 'jobs') return { id: childId!, kind: top };
  if (!isDomainCollection(top) || domainCollections[top]!.parent) return;
  const kind = nested ?? top;
  const domain = domainCollections[kind];
  if (!domain || (nested && !domain.parent?.includes(top))) return;
  return { id: nestedId ?? childId!, domain, kind };
}

const privateNames = new Set<string>(deviceOnly);

export async function storedPersonalValues(store: OwnerStore): Promise<string[]> {
  if (!privateNames.size) return [];
  const values = new Set<string>();
  const collect = (value: unknown) => {
    if (Array.isArray(value)) {
      value.forEach(collect);
    } else if (value !== null && typeof value === 'object') {
      for (const [name, field] of Object.entries(value)) {
        if (privateNames.has(name)) {
          for (const item of Array.isArray(field) ? field : [field]) {
            if (typeof item !== 'string') continue;
            const text = item.trim();
            if (text.length >= 2) values.add(text);
          }
        }
        collect(field);
      }
    }
  };
  for (const { key, value } of await store.all<DomainRecord>('records')) {
    if (syncPath(key)?.domain) collect(value);
  }
  return [...values];
}

function stripPrivate(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(stripPrivate);
  if (value && Object.getPrototypeOf(value) === Object.prototype) {
    return Object.fromEntries(Object.entries(value).flatMap(([key, field]) =>
      privateNames.has(key) ? [] : [[key, stripPrivate(field)]]));
  }
  return value;
}

function hasPrivate(value: unknown): boolean {
  if (Array.isArray(value)) return value.some(hasPrivate);
  return value !== null && typeof value === 'object' &&
    Object.entries(value).some(([key, field]) => privateNames.has(key) || hasPrivate(field));
}

export function cloudBody(path: string, record: DomainRecord | null): DomainRecord | null {
  if (record === null) return null;
  const target = syncPath(path);
  const safe = target?.kind === 'cases' && typeof record.notice_text === 'string' &&
    [record.device_read, record.cloud_read].every((read) => read === null ||
      (typeof read === 'object' && read && 'quote' in read && typeof read.quote === 'string')) &&
    (record.booking_ref == null || typeof record.booking_ref === 'string') &&
    (record.passenger_names == null || (Array.isArray(record.passenger_names) &&
      record.passenger_names.every((name) => typeof name === 'string')))
    ? cleanCaseNotice(record as CaseRecord) : record;
  const clean = (privateNames.size ? stripPrivate(safe) : safe) as DomainRecord;
  const derived = target?.domain?.derived;
  return derived?.length ? { ...clean, ...Object.fromEntries(derived.map((field) => [field, null])) } : clean;
}

export function validCloudRecord(path: string, record: DomainRecord | null): boolean {
  const target = syncPath(path);
  if (!target) return false;
  if (record === null) return true;
  if (record.id !== target.id || (privateNames.size && hasPrivate(record))) return false;
  if (target.domain) {
    return !target.domain.derived?.some((field) => record[field] !== null) &&
      schemaGuard.check(target.domain.schema, record).ok;
  }
  return target.kind === 'jobs' || isWorkspaceRecord(record);
}

export function localPrivateFields(record: DomainRecord | undefined): DomainRecord {
  return Object.fromEntries(Object.entries(record ?? {}).filter(([key]) => privateNames.has(key)));
}
