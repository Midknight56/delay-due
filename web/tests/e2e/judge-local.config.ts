import { defineConfig } from '@playwright/test';
import config from '../../playwright.config';

// The main config has already picked this run's free port and kept it in E2E_PORT.
const port = Number(process.env.E2E_PORT);
const url = `http://127.0.0.1:${port}`;
const out = 'dist-e2e/guard';

export default defineConfig({
  ...config,
  testDir: '.',
  testMatch: 'judge-walk-bad.spec.ts',
  outputDir: '../../test-results/judge-guards',
  globalSetup: '../../../tools/browser-guard.mjs',
  use: { ...config.use, baseURL: url },
  webServer: {
    command: `npx vite build --config tests/e2e/judge-guards.vite.ts --mode e2e --outDir ${out} && npx vite preview --mode e2e --outDir ${out} --port ${port} --strictPort --host 127.0.0.1`,
    cwd: '../..',
    url,
    reuseExistingServer: false,
    timeout: 120_000,
  },
});
