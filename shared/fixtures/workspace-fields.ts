import { readFileSync } from 'node:fs';
import workspaceSchema from '../schemas/workspace.schema.json';

const sampleFile = new URL('./workspace_fields.sample.json', import.meta.url);

export function loadWorkspaceFields(file: string | URL = sampleFile): Record<string, unknown> {
  let text: string;
  try {
    text = readFileSync(file, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return {};
    throw error;
  }
  const fields = JSON.parse(text);
  if (fields === null || typeof fields !== 'object' || Array.isArray(fields)) {
    throw new Error('Workspace sample fields must be an object');
  }
  for (const field of Object.keys(fields)) {
    if (Object.hasOwn(workspaceSchema.properties, field)) {
      throw new Error(`Workspace sample field overlaps a shell field: ${field}`);
    }
  }
  return fields;
}

export function withWorkspaceFields<T extends object>(record: T, file?: string | URL): T & Record<string, unknown> {
  return { ...loadWorkspaceFields(file), ...record };
}
