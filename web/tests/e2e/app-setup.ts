import { expect, type Page } from '@playwright/test';

export const homeHeading = 'Home';

export async function completeSetup(page: Page) {
  const screen = page.locator('[data-screen="S2"]');
  await expect(screen.getByRole('textbox')).toHaveCount(1);
  await screen.getByRole('textbox', { name: 'Workspace name' }).fill('My workspace');
  await screen.getByRole('button', { name: 'Start', exact: true }).click();
  await expect(page.locator('[data-screen="S3"]').getByText('Your workspace is ready.')).toBeVisible();
}
