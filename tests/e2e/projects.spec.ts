import { test, expect } from '@playwright/test';

// Example Project 3 and its named filter come from tests/e2e/setup.rb.
test('Unselect all reloads the project with no filter selected', async ({ page }) => {
  await page.goto('/projects/example-project-3');
  const projectId = await page.locator('#project_id').inputValue();
  const filter = page.getByLabel('Example Filter');

  await filter.check();
  await expect(page).toHaveURL(new RegExp(`/projects/${projectId}\\?named_filter_id`));

  // see #142: it asked for the project whose id was the filter's.
  await page.getByText('Unselect all', { exact: true }).click();
  await expect(page).toHaveURL(new RegExp(`/projects/${projectId}$`));
  await expect(filter).not.toBeChecked();
  await expect(page.locator('.search-results .result').first()).toBeVisible();
});
