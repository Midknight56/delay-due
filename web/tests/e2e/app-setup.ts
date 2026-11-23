import { expect, type Page } from '@playwright/test';

export const homeHeading = 'Cases';

export async function completeSetup(page: Page) {
  const screen = page.locator('[data-screen="S2"]');
  await expect(screen.getByLabel('Rule pack')).toHaveValue('ca-appr');
  await expect(screen.getByLabel('Currency')).toHaveValue('CAD');
  await screen.getByRole('button', { name: 'Start', exact: true }).click();
  await expect(page.locator('[data-screen="S3"]').getByText('No open cases yet.')).toBeVisible();
}
