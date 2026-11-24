import { defineConfig } from '@playwright/test';
import config from '../../playwright.config';

const url = 'http://127.0.0.1:14223';
const out = 'dist-e2e/guard';

export default defineConfig({
  ...config,
  testDir: '.',
  testMatch: 'judge-walk-bad.spec.ts',
  outputDir: '../../test-results/judge-guards',
  globalSetup: '../../../tools/browser-guard.mjs',
  use: { ...config.use, baseURL: url },
  webServer: {
    command: `npx vite build --config tests/e2e/judge-guards.vite.ts --mode e2e --outDir ${out} && npx vite preview --mode e2e --outDir ${out} --port 14223 --strictPort --host 127.0.0.1`,
    cwd: '../..',
    url,
    reuseExistingServer: false,
    timeout: 120_000,
  },
});
