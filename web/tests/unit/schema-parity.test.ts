import { describe, it, expect } from 'vitest';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { schemas, schemaGuard as guard } from '../../src/data/schemas';
import { webSyncFixture } from './workspace-fixtures';

const files = schemas();
const ajv = new Ajv2020({ strict: false, allErrors: true });
addFormats(ajv);
for (const s of Object.values(files)) ajv.addSchema(s as object);

const fixture = webSyncFixture();
const cases = {
  workspace: {
    good: fixture.writes[0]!.data,
    bad: [{ name: '' }, { name: 'x'.repeat(61) }, { revision: 0 }, { id: 'bad' }, { extra: 1 }],
  },
  job: {
    good: fixture.writes[1]!.data,
    bad: [{ state: 'invalid' }, { attempts: -1 }, { payload_bytes: -1 }, { extra: 1 }],
  },
};

describe('shared workspace and job schema parity', () => {
  for (const [name, c] of Object.entries(cases)) {
    it(name + ' agrees with the reference validator', () => {
      const schema = name + '.schema.json';
      const ref = ajv.getSchema((files[schema] as { $id: string }).$id)!;
      expect(guard.check(schema, c.good).ok).toBe(true);
      expect(ref(c.good)).toBe(true);
      for (const changes of c.bad) {
        const value = { ...c.good, ...changes };
        expect(ref(value)).toBe(false);
        expect(guard.check(schema, value).ok).toBe(false);
      }
    });
  }
});
