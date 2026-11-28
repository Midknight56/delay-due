import { cpSync, existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import records from './fixtures/local/records.json';
import { withWorkspaceFields } from './fixtures/workspace-fields';
import { joinTables, joinWorkspaceSchemas } from './logic/domainTables';
import { checkCollectionsTable } from './logic/collections';

const schemas = new URL('./schemas/', import.meta.url);
const stringsFile = new URL('./tables/strings.en.json', import.meta.url);
const json = (path: string | URL) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8'));

function checkAppTourStrings(table: Record<string, unknown>, shell = false): void {
  if (shell) return;
  const line = table['app.tour.1.line'];
  if (typeof line !== 'string' || !line.trim()) throw new Error('Missing required app string: app.tour.1.line');
  for (const [key, value] of Object.entries(table)) {
    if (!key.startsWith('app.tour.')) continue;
    if (typeof value !== 'string' || !value.trim() || value.length > 120 || /[\u2012-\u2015]|[\p{L}\p{N}]-[\p{L}\p{N}]/u.test(value)) {
      throw new Error(`Invalid app tour string: ${key}`);
    }
  }
}

function checkAppOwnedFolders(folder: URL) {
  const schemas = new URL('schemas/', folder);
  expect(existsSync(schemas), 'schema directory exists').toBe(true);
  expect(readdirSync(schemas)).toEqual(expect.arrayContaining(
    ['ai', 'enums.json', 'job.schema.json', 'local', 'workspace.schema.json', 'workspace_fields.schema.json'],
  ));
  expect(existsSync(new URL('ai/', schemas)), 'AI schema directory exists').toBe(true);
  expect(readdirSync(new URL('local/', schemas)).sort()).toEqual(
    ['change', 'consent', 'deletion', 'ledger_entry', 'payload', 'payload_log', 'prefs', 'work']
      .map((name) => `${name}.schema.json`),
  );
  expect(existsSync(new URL('prompts/', folder)), 'prompt directory exists').toBe(true);
}

describe('shared shell files', () => {
  it('defines just the six workspace fields', () => {
    const path = new URL('workspace.schema.json', schemas);
    expect(existsSync(path), 'workspace schema exists').toBe(true);
    const schema = JSON.parse(readFileSync(path, 'utf8'));
    const fields = ['created_at', 'id', 'name', 'revision', 'schema_version', 'updated_at'];
    expect(Object.keys(schema.properties).sort()).toEqual(fields);
    expect([...schema.required].sort()).toEqual(fields);
    expect(schema.additionalProperties).toBe(false);
    expect(schema.properties.name).toMatchObject({ type: 'string', minLength: 1, maxLength: 60 });
    expect(schema.properties.id).toMatchObject({ type: 'string', format: 'uuid' });
    expect(schema.properties.schema_version.const).toBe(1);
  });

  it('keeps the shell schemas and the app workspace field file', () => {
    checkAppOwnedFolders(new URL('./', import.meta.url));
  });

  it('uses existing schemas and valid parents for app collections', () => {
    const table = checkCollectionsTable(json('./tables/collections.domain.json'), json('./tables/device_only.json'));
    for (const { schema } of Object.values(table)) {
      expect(readdirSync(schemas, { recursive: true }).map((file) => String(file).replaceAll('\\', '/'))).toContain(schema);
      expect(json(new URL(schema, schemas)).$id).toBe(schema);
    }
  });

  it('rejects reserved collection names, invalid parents and private derived fields', () => {
    const schema = 'record.schema.json';
    expect(() => checkCollectionsTable({ jobs: { schema } }, [])).toThrow('Invalid app collection');
    expect(() => checkCollectionsTable({ workspace: { schema } }, [])).toThrow('Invalid app collection');
    expect(() => checkCollectionsTable({ Things: { schema } }, [])).toThrow('Invalid app collection');
    expect(() => checkCollectionsTable({ revisions: { schema, parent: ['things'] } }, [])).toThrow('Invalid parent');
    expect(() => checkCollectionsTable({ bills: { schema, derived: ['split'] } }, ['split'])).toThrow('Derived field is device-only');
  });

  it('accepts mixed-case ids up to 64 characters and two collection levels', () => {
    const ajv = new Ajv2020({ strict: true });
    addFormats(ajv);
    ajv.addSchema(json(new URL('enums.json', schemas)));
    const validate = ajv.compile(json(new URL('local/change.schema.json', schemas)));
    const root = 'workspaces/workspace_ABC';
    const child = `${root}/things/${'a'.repeat(64)}`;
    for (const path of [root, `${root}/jobs/job-1`, child, `${child}/revisions/rev-1`]) {
      expect(validate({ ...records.change, path }), path).toBe(true);
    }
    for (const path of [`${root}/Things/a`, `${child}/revisions/rev-1/x/a`, `${root}/things/${'a'.repeat(65)}`, `${child}\n`]) {
      expect(validate({ ...records.change, path }), path).toBe(false);
    }
  });

  it('allows app-owned schemas and prompts', () => {
    const folderPath = mkdtempSync(join(tmpdir(), 'shell-structure-'));
    const folder = new URL(`file://${folderPath.replaceAll('\\', '/')}/`);
    try {
      cpSync(new URL('./schemas/', import.meta.url), new URL('schemas/', folder), { recursive: true });
      cpSync(new URL('./prompts/', import.meta.url), new URL('prompts/', folder), { recursive: true });
      writeFileSync(new URL('ai/x.schema.json', new URL('schemas/', folder)), '{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}');
      writeFileSync(new URL('x.txt', new URL('prompts/', folder)), 'app prompt');
      expect(() => checkAppOwnedFolders(folder)).not.toThrow();
    } finally {
      rmSync(folderPath, { recursive: true, force: true });
    }
  });

  it('keeps the exact Google sign in messages', () => {
    expect(existsSync(stringsFile), 'English strings table exists').toBe(true);
    const strings = JSON.parse(readFileSync(stringsFile, 'utf8'));
    expect(strings['more.link_cancelled']).toBe('Google sign in did not finish. Try again.');
    expect(strings['more.link_blocked']).toBe(
      'Your browser closed the Google window. Allow popups for this site, then try again.',
    );
    expect(strings['more.collision']).toBe('Account in use');
    expect(strings['more.older']).toBe('Older workspaces');
    expect(strings['more.delete']).toBe('Delete my data');
    expect(strings['home.title']).toBeTruthy();
    expect(strings['home.empty']).toBeTruthy();
  });

  it('loads app strings and events without duplicate names', () => {
    for (const [base, app, kind] of [
      ['strings.en.json', 'strings.domain.en.json', 'string key'],
      ['events.json', 'events.domain.json', 'event name'],
    ]) {
      const appFile = new URL(`./tables/${app}`, import.meta.url);
      expect(existsSync(appFile), app).toBe(true);
      const table = json(appFile);
      expect(table).toBeTypeOf('object');
      expect(table).not.toBeNull();
      expect(Array.isArray(table)).toBe(false);
      expect(() => joinTables(json(`./tables/${base}`), table, kind)).not.toThrow();
    }
  });

  it('checks the tour lines of this app (an app folder holds kit-shell.json; the kit shell does not)', () => {
    const app = existsSync(new URL('../kit-shell.json', import.meta.url));
    expect(() => checkAppTourStrings(json('./tables/strings.domain.en.json'), !app)).not.toThrow();
  });

  it('requires a first tour line in app strings but allows the shell domain table to be empty', () => {
    const folder = mkdtempSync(join(tmpdir(), 'shell-tour-strings-'));
    const path = join(folder, 'strings.domain.en.json');
    try {
      writeFileSync(path, '{}');
      expect(() => checkAppTourStrings(JSON.parse(readFileSync(path, 'utf8')), true)).not.toThrow();
      expect(() => checkAppTourStrings(JSON.parse(readFileSync(path, 'utf8')))).toThrow('app.tour.1.line');
      writeFileSync(path, JSON.stringify({ 'app.tour.1.line': 'Your hours, kept by you.' }));
      expect(() => checkAppTourStrings(JSON.parse(readFileSync(path, 'utf8')))).not.toThrow();
    } finally {
      rmSync(folder, { recursive: true, force: true });
    }
  });

  it('compiles every schema and the joined workspace in strict mode', () => {
    const files = readdirSync(schemas, { recursive: true, encoding: 'utf8' }).filter((file) => file.endsWith('.json'));
    const ajv = new Ajv2020({ strict: true, allErrors: true });
    addFormats(ajv);
    const definitions = files.map((file) => json(new URL(file.replaceAll('\\', '/'), schemas)));
    for (const definition of definitions) ajv.addSchema(definition);
    for (const definition of definitions) expect(ajv.getSchema(definition.$id)).toBeTypeOf('function');
    const savedWorkspace = withWorkspaceFields(records.change.after);
    for (const [name, record] of Object.entries(records)) {
      const value = name === 'change' ? { ...record, after: savedWorkspace } : record;
      expect(ajv.validate(`local/${name}.schema.json`, value), JSON.stringify(ajv.errors)).toBe(true);
    }
    const fields = json(new URL('workspace_fields.schema.json', schemas));
    expect(fields).toMatchObject({
      $id: 'workspace_fields.schema.json', type: 'object', additionalProperties: false,
    });
    const workspace = json(new URL('workspace.schema.json', schemas));
    const joined = joinWorkspaceSchemas(workspace, fields);
    ajv.removeSchema(workspace.$id);
    ajv.addSchema(joined);
    expect(ajv.validate(workspace.$id, savedWorkspace), JSON.stringify(ajv.errors)).toBe(true);
  });

  it('keeps the app identity and cloud settings in sync', () => {
    const app = json('./tables/app.json');
    const strings = joinTables(json(stringsFile), json('./tables/strings.domain.en.json'), 'string key');
    expect(app).toMatchObject({
      app_name: expect.stringMatching(/\S/), short_name: expect.stringMatching(/\S/),
      app_id: expect.stringMatching(/\S/), version: expect.stringMatching(/\S/),
    });
    expect(app.app_name).toBe(strings['app.name']);
    expect(new URL(app.privacy_url).protocol).toBe('https:');
    const regions = json('./rules/cloud-regions.json');
    const config = json('../firebase/remoteconfig.template.json');
    // Gemini API available regions (read 27 Nov 2026) outside the EEA, Switzerland and the UK.
    const closed = ['AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU', 'IE', 'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK', 'SI', 'ES', 'SE', 'IS', 'LI', 'NO', 'CH', 'GB'];
    expect(regions.codes.length).toBe(196);
    expect(new Set(regions.codes).size).toBe(196);
    expect(regions.codes.slice(0, 5)).toEqual(['US', 'CA', 'AU', 'NZ', 'JM']);
    expect(regions.codes).toEqual(expect.arrayContaining(['IN', 'JP', 'BR', 'NG', 'KR']));
    expect(regions.codes.filter((c: string) => closed.includes(c))).toEqual([]);
    expect(JSON.parse(config.parameters.cloud_allowed_countries.defaultValue.value)).toEqual(regions.codes);
    const condition = config.conditions.find(({ name }: { name: string }) => name === 'cloud_allow_region');
    expect([...condition.expression.matchAll(/'([a-z]{2})'/g)].map((match) => match[1].toUpperCase())).toEqual(regions.codes);
    expect(config.parameters.cloud_enabled).toMatchObject({
      defaultValue: { value: 'false' }, conditionalValues: { cloud_allow_region: { value: 'true' } },
    });
  });
});
