import { defineConfig } from 'vitest/config';
import { kitEntry } from './kit-path.mjs';

export default defineConfig({
  resolve: { alias: { '@kit': kitEntry } },
  test: {
    include: ['**/shared/**/*.test.ts', '**/tools/rules-parity.test.ts'],
    exclude: ['**/node_modules/**'],
    environment: 'node',
  },
});
