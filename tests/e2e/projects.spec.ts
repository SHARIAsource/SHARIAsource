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

// see #151: the page bound its handlers twice, so each click sent its
// request twice, and a checked filter asked for the same page again for
// the sidebar.
test('each collection control sends one request', async ({ page }) => {
  await page.goto('/projects/example-project-3');
  const projectId = await page.locator('#project_id').inputValue();
  const isProject = (url: string) => new URL(url).pathname === `/projects/${projectId}`;
  const sent: string[] = [];
  page.on('request', (request) => { if (isProject(request.url())) sent.push(request.url()); });

  const controls: [string, () => Promise<void>][] = [
    ['the filter', () => page.getByLabel('Example Filter').check()],
    ['All', () => page.locator('#all_named_search').check()],
    ['Unselect all', () => page.getByText('Unselect all', { exact: true }).click()],
  ];
  for (const [name, click] of controls) {
    sent.length = 0;
    const answered = page.waitForResponse((response) => isProject(response.url()));
    await click();
    await answered;
    // The page changes its address once the answer is in.
    await expect(page).toHaveURL(name === 'Unselect all' ? new RegExp(`/projects/${projectId}$`) : /named_filter_id/);
    expect(sent, name).toHaveLength(1);
  }
});

test('Unselect All in a sidebar filter block clears only that block', async ({ page }) => {
  await page.goto('/projects/example-project-3');
  const filter = page.getByLabel('Example Filter');
  await filter.check();
  await expect(page).toHaveURL(/named_filter_id/);
  // Load that address, so the sidebar is the one the server sends.
  await page.goto(page.url());
  await expect(filter).toBeChecked();
  const address = page.url();

  const languages = page.locator('.search-sidebar .filter-language .filter-block');
  await languages.locator('.expand-contract').click();
  // The sidebar sends its form when a box changes.
  const searchResponse = () => page.waitForResponse((response) => new URL(response.url()).pathname === '/search');
  let searched = searchResponse();
  // The box is drawn on its label; the input itself has no size.
  await languages.locator('li label').first().click();
  await searched;
  await expect(languages.locator('li input:checked')).toHaveCount(1);

  const sent: string[] = [];
  page.on('request', (request) => sent.push(new URL(request.url()).pathname));
  searched = searchResponse();
  await languages.getByText('Unselect All', { exact: true }).click();
  await searched;
  await expect(languages.locator('li input:checked')).toHaveCount(0);
  await expect(filter).toBeChecked();
  await expect(page).toHaveURL(address);
  expect(sent.filter((path) => path.startsWith('/projects/'))).toEqual([]);
});

// see #160: a click on a block's title opened the block, and the block
// closed again once the next animation had run.
for (const path of ['/search?q=', '/projects/example-project-3']) {
  test(`a sidebar filter block stays open after a click, on ${path}`, async ({ page }) => {
    // jQuery slides a block open or shut. Wait until no slide runs.
    const settled = () => page.waitForFunction(() => !(window as any).jQuery(':animated').length);
    await page.goto(path);
    await settled();
    const contents = page.locator('.search-sidebar .filter-block .filter-content');
    const language = page.locator('.search-sidebar .filter-language .filter-block');

    await language.locator('.expand-contract').click();
    await settled();
    await expect(language.locator('.filter-content')).toBeVisible();
    await language.locator('.expand-contract').click();
    await settled();
    await expect(language.locator('.filter-content')).toBeHidden();

    await page.locator('.filter-header .expand-all a').click();
    await settled();
    for (const content of await contents.all()) await expect(content).toBeVisible();
    await page.locator('.filter-header .contract-all a').click();
    await settled();
    for (const content of await contents.all()) await expect(content).toBeHidden();
  });
}
