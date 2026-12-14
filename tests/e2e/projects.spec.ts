import { test, expect, type Page } from '@playwright/test';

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
  test.skip(true, 'Project pages hide the search sidebar until #173 brings it back.');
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

// see #161: each date field was drawn as three drop-downs with one name,
// so the search got three values for each field.
test('the project sidebar sends one value for each date field, and the search keeps to the dates', async ({ page }) => {
  test.skip(true, 'Project pages hide the search sidebar until #173 brings it back.');
  await page.goto('/projects/example-project-3');
  const sidebar = page.locator('.search-sidebar');
  await sidebar.locator('.filter-date .expand-contract').click();
  // The calendar script finds the fields by id. It shows the form of the
  // chosen calendar and starts a date picker on each.
  const from = sidebar.locator('[name=date_from]');
  await sidebar.locator('select[name=date_format]').selectOption('ah');
  await expect(from).toHaveAttribute('placeholder', 'yyyy/mm/dd');
  await sidebar.locator('select[name=date_format]').selectOption('ce');
  await expect(from).toHaveAttribute('placeholder', 'mm/dd/yyyy');
  await expect(from).toHaveClass(/is-calendarsPicker/);

  // Sends the sidebar's search with a CE date range, and returns the
  // result count of the answer.
  const search = async (from: string, to: string) => {
    await sidebar.locator('[name=date_from]').fill(from);
    await sidebar.locator('[name=date_to]').fill(to);
    // Close the date picker, as a reader would, before the Search button.
    await page.keyboard.press('Escape');
    await expect(page.locator('.calendars-popup:visible')).toHaveCount(0);
    const answered = page.waitForResponse((response) => new URL(response.url()).pathname === '/search');
    await sidebar.getByRole('button', { name: 'Search' }).click();
    const response = await answered;
    const sent = new URL(response.url()).searchParams;
    expect(sent.getAll('date_from')).toEqual([from]);
    expect(sent.getAll('date_to')).toEqual([to]);
    return Number((await response.text()).match(/<span class="count">(\d+) result/)![1]);
  };
  // The seeded documents are dated the day the dataset was loaded.
  expect(await search('01/01/2000', '12/31/2999')).toBeGreaterThan(0);
  expect(await search('01/01/1900', '12/31/1999')).toBe(0);
});

// The test below ran on a project page until its sidebar was hidden. It
// runs on a contributor page, which has the same sidebar beside its
// results, until #173 brings the project sidebar back. The dataset sets
// that page's id, so the test finds it by Example Editor's link.
const visit = async (page: Page, path: string) => {
  if (path === 'a contributor page') {
    await page.goto('/contributors');
    path = (await page.locator('#contributors-table a', { hasText: 'Example Editor' }).getAttribute('href'))!;
  }
  await page.goto(path);
};

// see #160: a click on a block's title opened the block, and the block
// closed again once the next animation had run.
for (const path of ['/search?q=', 'a contributor page']) {
  test(`a sidebar filter block stays open after a click, on ${path}`, async ({ page }) => {
    // jQuery slides a block open or shut. Wait until no slide runs.
    const settled = () => page.waitForFunction(() => !(window as any).jQuery(':animated').length);
    await visit(page, path);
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

// see #174: the header counted the results' closed summaries as closed
// filter blocks, so it never showed every block as closed. On a project
// page the date format started on All, the named filter's stored format.
for (const path of ['/search?q=', '/projects/example-project-3']) {
  test(`the sidebar header and date format start as on the search page, on ${path}`, async ({ page }) => {
    // A contributor page cannot stand in: its Contributors block starts open.
    test.skip(path.startsWith('/projects/'), 'Project pages hide the search sidebar until #173 brings it back.');
    const settled = () => page.waitForFunction(() => !(window as any).jQuery(':animated').length);
    await page.goto(path);
    await settled();
    await expect(page.locator('.search-results .summary-block.is-contracted').first()).toBeAttached();
    await expect(page.locator('.search-sidebar select[name=date_format]')).toHaveValue('ce');

    // Every filter block starts closed, so only "expand all" shows.
    const expandAll = page.locator('.filter-header .expand-all a');
    const contractAll = page.locator('.filter-header .contract-all a');
    await expect(expandAll).toBeVisible();
    await expect(contractAll).toBeHidden();
    await expandAll.click();
    await settled();
    await expect(expandAll).toBeHidden();
    await expect(contractAll).toBeVisible();
    await contractAll.click();
    await settled();
    await expect(expandAll).toBeVisible();
    await expect(contractAll).toBeHidden();
  });
}

// The search sidebar is hidden on project pages until #173. The collections
// and the results stay, and the results take the sidebar's width.
test('a project page shows its collections and results, and no search sidebar', async ({ page }) => {
  await page.goto('/projects/example-project-3');
  const collections = page.locator('.collection-filters-checkboxes');
  await expect(collections.getByText('Example Filter', { exact: true })).toBeVisible();
  await expect(collections.getByText('Unselect all', { exact: true })).toBeVisible();
  await expect(page.getByLabel('Example Filter')).not.toBeChecked();

  const results = page.locator('.search-results');
  await expect(results.locator('.count')).toHaveText(/^[1-9]\d* results?/);
  await expect(results.locator('.result').first()).toBeVisible();
  await expect(page.locator('.search-sidebar')).toHaveCount(0);

  const column = (await page.locator('.project-results').boundingBox())!;
  const list = (await results.boundingBox())!;
  expect(list.x).toBeCloseTo(column.x, 0);
  expect(list.width).toBeCloseTo(column.width, 0);
});

// see #209: Load More added each new result twice, once for its link and
// once for the form around the results. The search and Paged Contributor's
// page, from tests/e2e/setup.rb, each have more than one page of results.
for (const path of ['/search?q=', "Paged Contributor's page"]) {
  test(`Load More adds each result once, and the sidebar replaces them, on ${path}`, async ({ page }) => {
    if (path.startsWith('/')) {
      await page.goto(path);
    } else {
      await page.goto('/contributors');
      await page.goto((await page.locator('#contributors-table a', { hasText: 'Paged Contributor' }).getAttribute('href'))!);
    }
    const links = page.locator('.search-results .result h2 a');
    const total = async () =>
      Number((await page.locator('.search-results .count').textContent())!.match(/^(\d+) result/)![1]);
    // The list holds this many results, and no document twice.
    const expectEachOnce = async (count: number) => {
      await expect(links).toHaveCount(count);
      const documents = await links.evaluateAll((all) => all.map((link) => link.getAttribute('href')));
      expect(new Set(documents).size).toBe(documents.length);
    };

    const all = await total();
    expect(all).toBeGreaterThan(20);
    await expectEachOnce(20);
    await page.locator('.more-results a').click();
    await expectEachOnce(Math.min(all, 40));

    // The sidebar's form sends its search, and the first page of the answer
    // replaces the list. The address changes once the answer is in.
    await page.locator('#search_filters_sort').selectOption('oldest');
    await expect(page).toHaveURL(/sort=oldest/);
    await expectEachOnce(Math.min(await total(), 20));
  });
}
