export interface DomainCollectionConfig {
  schema: string;
  parent?: string[];
  derived?: string[];
}

export const recordId = /^[A-Za-z0-9_-]{1,64}(?![\s\S])/;
const collectionName = /^[a-z][a-z_]{0,31}(?![\s\S])/;
const schemaName = /^(?:[\w-]+\/)*[\w.-]+\.schema\.json(?![\s\S])/;

const object = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const names = (value: unknown): value is string[] =>
  Array.isArray(value) && value.every((name) => typeof name === 'string' && name.length > 0) &&
  new Set(value).size === value.length;

export function checkCollectionsTable(table: unknown, privateFields: unknown): Record<string, DomainCollectionConfig> {
  if (!object(table) || !names(privateFields)) throw new Error('Invalid collections or device-only table');
  const collections: Record<string, DomainCollectionConfig> = Object.create(null);
  for (const [name, entry] of Object.entries(table)) {
    if (!collectionName.test(name) || name === 'jobs' || name === 'workspace') {
      throw new Error(`Invalid app collection: ${name}`);
    }
    if (!object(entry) || typeof entry.schema !== 'string' || !schemaName.test(entry.schema) ||
        (entry.parent !== undefined && (!names(entry.parent) || entry.parent.length === 0)) ||
        (entry.derived !== undefined && !names(entry.derived))) {
      throw new Error(`Invalid collection config: ${name}`);
    }
    if ((entry.derived as string[] | undefined)?.some((field) => privateFields.includes(field))) {
      throw new Error(`Derived field is device-only: ${name}`);
    }
    collections[name] = entry as unknown as DomainCollectionConfig;
  }
  for (const [name, entry] of Object.entries(collections)) {
    for (const parent of entry.parent ?? []) {
      if (!collections[parent] || collections[parent].parent) {
        throw new Error(`Invalid parent ${parent} for ${name}`);
      }
    }
  }
  return collections;
}
