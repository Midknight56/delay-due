import { readFileSync, readdirSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';

const root = new URL('../shared/schemas/', import.meta.url);
const files = readdirSync(root, { recursive: true }).filter((file) => file.endsWith('.json')).sort();
const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);

const schemas = files.map((file) => JSON.parse(readFileSync(new URL(file.replaceAll('\\', '/'), root), 'utf8')));
for (const schema of schemas) ajv.addSchema(schema);

let failures = 0;
for (const schema of schemas) {
  try {
    ajv.getSchema(schema.$id);
  } catch (error) {
    failures++;
    console.error(schema.$id, error.message);
  }
}
console.log(`${schemas.length} schemas, ${failures} failed`);
process.exitCode = failures ? 1 : 0;
