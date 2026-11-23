import { expect, test, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };

function savedWorkspace(page: Page) {
  return page.evaluate(async () => {
    const { repo, remote } = (window as TestWindow).__shell;
    const local = repo.snap().workspace!;
    return { local, cloud: await remote.read(`workspaces/${local.id}`) };
  });
}

test('fake cloud keeps synced records across a full page reload', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace#/home');
  const home = page.locator('[data-screen="S3"]');
  await expect(home).toBeVisible();
  const pushed = await page.evaluate(async () => {
    const { repo, remote } = (window as TestWindow).__shell;
    const workspace = repo.snap().workspace!;
    const canonical = (value: unknown): string => {
      if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
      if (value === null || typeof value !== 'object') return JSON.stringify(value);
      const fields = Object.entries(value).sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0);
      return `{${fields.map(([key, field]) => `${JSON.stringify(key)}:${canonical(field)}`).join(',')}}`;
    };
    const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(canonical(workspace)));
    const afterHash = [...new Uint8Array(hash)].map((byte) => byte.toString(16).padStart(2, '0')).join('');
    return remote.apply(`workspaces/${workspace.id}`, null, workspace, afterHash);
  });
  expect(pushed).toBe('ok');
  const synced = await savedWorkspace(page);
  expect(synced.cloud).toEqual(synced.local);
  await page.reload();
  await expect(home).toBeVisible();
  expect(await savedWorkspace(page)).toEqual(synced);
});
