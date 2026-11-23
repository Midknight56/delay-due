import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, it } from 'vitest';
import { loadWorkspaceFields, withWorkspaceFields } from '../../../shared/fixtures/workspace-fields';

let folder: string;
let sample: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'workspace-fields-'));
  sample = join(folder, 'workspace_fields.sample.json');
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

it('uses empty fields when the sample is absent', () => {
  expect(loadWorkspaceFields(sample)).toEqual({});
});

it('adds the sample fields to a workspace record', () => {
  writeFileSync(sample, '{"currency":"USD"}');
  const record = { name: 'Example workspace' };
  expect(withWorkspaceFields(record, sample)).toEqual({ ...record, currency: 'USD' });
});

it('rejects a sample field that belongs to the shell', () => {
  writeFileSync(sample, '{"name":"Duplicate"}');
  expect(() => loadWorkspaceFields(sample)).toThrow(/name/);
});
