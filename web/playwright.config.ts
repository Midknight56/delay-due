import { defineConfig, devices } from '@playwright/test';

const port = Number(process.env.DELAY_DUE_TEST_PORT ?? 4192);
const baseURL = `http://127.0.0.1:${port}`;

// Headless only, sound muted, one worker. The test build (`--mode e2e`) keeps the fake model and fake cloud (?fake=1).
export default defineConfig({
  testDir: 'tests/e2e',
  // Stops a direct `npx playwright test` while a game is up (exit 3 NOT RUN: game up). Kit file, runs once.
  globalSetup: '../tools/gates/playwright_guard.mjs',
  timeout: 60_000,
  workers: 1,
  reporter: [['list']],
  use: {
    baseURL,
    headless: true,
    launchOptions: { args: ['--mute-audio'] },
    trace: 'retain-on-failure',
  },
  projects: [
    { name: 'phone', use: { ...devices['Pixel 5'], viewport: { width: 393, height: 851 } } },
    { name: 'desktop', use: { viewport: { width: 1280, height: 800 } } },
  ],
  webServer: {
    command: `npx vite build --mode e2e --outDir dist-e2e && npx vite preview --mode e2e --outDir dist-e2e --port ${port} --strictPort --host 127.0.0.1`,
    url: baseURL,
    reuseExistingServer: false,
    timeout: 120_000,
  },
});
