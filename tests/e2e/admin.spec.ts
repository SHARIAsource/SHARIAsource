import { test as base, expect, type Page } from '@playwright/test';

// The admin, signed in as the seeded Editor (db/seeds/development.rb).
// tests/e2e/setup.rb must have run on the dataset first.

// Messages and requests that fail for a reason with an open issue. Any
// other script error or failed request fails the test.
const known: RegExp[] = [];

// Signs in through the login form, then records every script error and
// failed request on every page the test opens, and checks them at the end.
// A test sets a pattern for the problems it causes on purpose with
// test.use({ expected }). Playwright would read a list as [value, options].
const test = base.extend<{ expected: RegExp | undefined }>({
  expected: [undefined, { option: true }],
  page: async ({ page, expected }, use) => {
    const problems: string[] = [];
    page.on('pageerror', (error) => problems.push(`script error on ${page.url()}: ${error.message}`));
    page.on('console', (message) => {
      if (message.type() === 'error') problems.push(`console error on ${page.url()}: ${message.text()} ${message.location().url}`);
    });
    page.on('response', (response) => {
      if (response.status() >= 400) problems.push(`${response.status()} ${response.url()}`);
    });
    page.on('requestfailed', (request) => {
      // Leaving a page cancels its pending requests; that is no fault.
      if (!/ABORTED/.test(request.failure()?.errorText ?? '')) {
        problems.push(`request failed: ${request.url()} ${request.failure()?.errorText}`);
      }
    });

    // The admin sends a Reader to the login form, and back after sign-in.
    await page.goto('/admin/documents/published');
    await expect(page).toHaveURL(/\/users\/login$/);
    await page.getByLabel('Email').fill('editor@example.org');
    await page.getByLabel('Password').fill('testpassword');
    await page.getByRole('button', { name: 'Sign in' }).click();
    // Wait for the page to load: leaving it earlier cancels its scripts.
    await page.waitForURL(/\/admin\/documents\/published$/);

    await use(page);

    expect(problems.filter((problem) => ![...known, expected].some((pattern) => pattern?.test(problem)))).toEqual([]);
  },
});

// A TinyMCE editor started on the textarea with this id, and shows.
async function expectEditor(page: Page, id: string) {
  await expect.poll(() => page.evaluate((id) => !!(window as any).tinymce?.get(id)?.initialized, id)).toBe(true);
  await expect(page.locator(`#${id} + .tox-tinymce iframe`)).toBeVisible();
}

// Every multi-select on the page became a select2 field, and shows.
async function expectMultiSelects(page: Page) {
  const count = await page.locator('select[multiple]').count();
  expect(count).toBeGreaterThan(0);
  const fields = page.locator('select[multiple].select2-hidden-accessible + .select2-container');
  await expect(fields).toHaveCount(count);
  for (const field of await fields.all()) await expect(field).toBeVisible();
}

// The attached-files box (plupload's jQuery UI widget) and its buttons.
async function expectUploader(page: Page) {
  const box = page.locator('.attached-files-outer .plupload_container');
  await expect(box.locator('.plupload_droptext')).toHaveText(/^Upload images here/);
  const add = box.locator('.plupload_add');
  await expect(add).toHaveText('Add Files');
  await expect(add).toHaveClass(/ui-button/);
  await expect(add).not.toHaveClass(/ui-state-disabled/);
  await expect(box.locator('.plupload_start')).toHaveText('Start Upload');
}

// Opens the edit form of the record in this row of an admin table.
// Turbolinks changes the address first, then reloads the page, because the
// admin layout sets turbolinks-visit-control to reload.
async function openEditForm(page: Page, path: string, row: string) {
  await page.goto(path);
  const loaded = page.waitForEvent('load');
  await page.getByRole('row', { name: row }).getByRole('link', { name: 'Edit', exact: true }).click();
  await loaded;
  await expect(page).toHaveURL(/\/edit$/);
}

test('the new document form starts its editors and multi-selects', async ({ page }) => {
  await page.goto('/admin/documents/new');
  await expectEditor(page, 'document_summary');
  // A new document is a scan until the Editor picks another style.
  await page.locator('#document_document_style').selectOption('noscan');
  await expectEditor(page, 'document_body_attributes_text');
  await expectMultiSelects(page);
});

test('the document edit form starts its editors and multi-selects', async ({ page }) => {
  await openEditForm(page, '/admin/documents/unpublished', 'Example Unpublished 01');
  await expect(page.locator('#document_title')).toHaveValue('Example Unpublished 01');
  await expectEditor(page, 'document_summary');
  await expectEditor(page, 'document_body_attributes_text');
  await expectMultiSelects(page);
});

// see #150: TinyMCE 6 renamed the format and style drop-downs and left
// them out of the toolbar without a message.
test('the document text editor has the format and style drop-downs, and applies Footnote', async ({ page }) => {
  const id = 'document_body_attributes_text';
  await openEditForm(page, '/admin/documents/unpublished', 'Example Unpublished 01');
  await expectEditor(page, id);
  const toolbar = page.locator(`#${id} + .tox-tinymce .tox-toolbar-overlord`);
  // Each drop-down's label ends with the format of the selected text.
  await expect(toolbar.getByRole('button', { name: /^Block / })).toBeVisible();
  await expect(toolbar.getByRole('button', { name: /^Format / })).toBeVisible();

  await page.frameLocator(`#${id} + .tox-tinymce iframe`).locator('p').first().click();
  await toolbar.getByRole('button', { name: /^Format / }).click();
  await page.getByRole('menuitemcheckbox', { name: 'Footnote' }).click();
  await expect.poll(() => page.evaluate((id) => (window as any).tinymce.get(id).getContent(), id))
    .toBe('<p class="ss-footnote">Example text.</p>');
});

// The editors were a fixed height. A drag on the handle in the status bar
// makes one taller. The bar shows nothing else: no element path, no
// TinyMCE link and no help hint. The Summary editor has settings of its
// own. The project description has those of every other editor.
test('the summary and description editors show only a resize handle below, and grow when it is dragged down', async ({ page }) => {
  for (const [path, id] of [['/admin/documents/new', 'document_summary'], ['/admin/projects/new', 'project_description']]) {
    await page.goto(path);
    await expectEditor(page, id);
    const editor = page.locator(`#${id} + .tox-tinymce`);
    const statusbar = editor.locator('.tox-statusbar');
    const handle = statusbar.getByTitle('Resize');
    await expect(handle).toBeVisible();
    await expect(statusbar.getByRole('link')).toHaveCount(0);
    await expect(statusbar).toHaveText('');

    // TinyMCE gets no moves once the pointer leaves the window, so put the
    // handle at the top.
    await handle.evaluate((element) => element.scrollIntoView());
    const before = (await editor.boundingBox())!.height;
    const box = (await handle.boundingBox())!;
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await page.mouse.down();
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2 + 150, { steps: 5 });
    await page.mouse.up();
    // TinyMCE takes the first move as the start, so the editor grows a
    // little less than the drag.
    expect((await editor.boundingBox())!.height).toBeGreaterThan(before + 100);
  }
});

// The Summary toolbar once listed italic twice.
test('the summary editor has one italic button', async ({ page }) => {
  await page.goto('/admin/documents/new');
  await expectEditor(page, 'document_summary');
  const toolbar = page.locator('#document_summary + .tox-tinymce .tox-toolbar-overlord');
  await expect(toolbar.getByRole('button', { name: 'Italic', exact: true })).toHaveCount(1);
});

// see #87: with a page in the address or not, a script error on the page
// tabs once stopped every editor and multi-select on the form.
for (const fragment of ['', '#page2']) {
  test(`the page tabs of a scan switch, and each page starts its editor${fragment && `, opened at ${fragment}`}`, async ({ page }) => {
    await page.goto('/admin/documents/unpublished');
    const edit = page.getByRole('row', { name: 'Example Scan With Pages' }).getByRole('link', { name: 'Edit', exact: true });
    // Open the form at its own address, so the fragment is there on the first load.
    await page.goto(await edit.getAttribute('href') + fragment);
    await expectEditor(page, 'document_summary');
    await expectMultiSelects(page);
    const tabs = page.locator('ul.tabs a[href^="#page"]');
    await expect(tabs).toHaveCount(3);
    for (const n of [2, 3, 1]) {
      await tabs.nth(n - 1).click();
      for (const other of [1, 2, 3]) {
        await expect(page.locator(`#page${other}`)).toBeVisible({ visible: other === n });
      }
      await expectEditor(page, `document_pages_attributes_${n - 1}_body_attributes_hybrid_text`);
    }
  });
}

test('the misc page forms start their editor and the attached-files box', async ({ page }) => {
  await page.goto('/admin/miscs/new');
  await expectEditor(page, 'misc_body');
  await openEditForm(page, '/admin/miscs', 'About SHARIAsource');
  await expectEditor(page, 'misc_body');
  await expectUploader(page);
});

test('the collaborator forms start their editor and the attached-files box', async ({ page }) => {
  await page.goto('/admin/collaborators/new');
  await expectEditor(page, 'collaborator_description');
  await openEditForm(page, '/admin/collaborators', 'Example Library 1');
  await expectEditor(page, 'collaborator_description');
  await expectUploader(page);
});

// A page not saved yet claims its files when it is saved. Each run adds
// a page of its own, which the public pages do not list.
test('a file attached on the new misc page form stays with the saved page', async ({ page }) => {
  const title = `Example Page With A File ${test.info().project.name} ${Date.now()}`;
  await page.goto('/admin/miscs/new');
  await expectUploader(page);
  // The upload box starts on its own once a file is chosen in its hidden
  // file input.
  const uploaded = page.waitForResponse((response) => response.url().includes('/admin/attached_files'));
  await page.locator('.attached-files-outer input[type=file]').setInputFiles('spec/fixtures/files/tiny.png');
  expect((await uploaded).status()).toBe(200);
  await expect(page.locator('.file-list img[alt="tiny.png"]')).toHaveCount(1);

  await page.locator('#misc_title').fill(title);
  await page.locator('#misc_slug').fill(title.toLowerCase().replace(/ /g, '-'));
  await page.locator('input[type=submit]').click();
  // Wait for the list to load: leaving it earlier cancels its scripts.
  await page.waitForURL(/\/admin\/miscs$/);
  await openEditForm(page, '/admin/miscs', title);
  await expect(page.locator('.file-list img[alt="tiny.png"]')).toHaveCount(1);
});

// A save that fails keeps the form's files: the form shown again keeps
// their token and lists them, and the corrected save claims them. See
// #141.
test('a file attached on the new misc page form stays after a save that fails', async ({ page }) => {
  const title = `Example Page Saved Twice ${test.info().project.name} ${Date.now()}`;
  const slug = title.toLowerCase().replace(/ /g, '-');
  await page.goto('/admin/miscs/new');
  await expectUploader(page);
  const uploaded = page.waitForResponse((response) => response.url().includes('/admin/attached_files'));
  await page.locator('.attached-files-outer input[type=file]').setInputFiles('spec/fixtures/files/tiny.png');
  expect((await uploaded).status()).toBe(200);
  await expect(page.locator('.file-list img[alt="tiny.png"]')).toHaveCount(1);

  // The CDN reserves paths that start with "media", so this save fails.
  await page.locator('#misc_title').fill(title);
  await page.locator('#misc_slug').fill(`media-${slug}`);
  await page.locator('input[type=submit]').click();
  await expect(page.locator('.alert-box.alert')).toContainText('cannot start with');
  await expectUploader(page);
  await expect(page.locator('.file-list img[alt="tiny.png"]')).toHaveCount(1);

  await page.locator('#misc_slug').fill(slug);
  await page.locator('input[type=submit]').click();
  // Wait for the list to load: leaving it earlier cancels its scripts.
  await expect(page.locator('.alert-box', { hasText: 'Misc. page created successfully' })).toBeVisible();
  await openEditForm(page, '/admin/miscs', title);
  await expect(page.locator('.file-list img[alt="tiny.png"]')).toHaveCount(1);
});

// The box is written for the jQuery UI 1.11 button API. jQuery UI 1.14
// has that API only because jquery-ui-back-compat.js asks for it. Without
// it the buttons lose their icons, and no message says so. See #132.
test('the attached-files box has its button icons, its list view and its progress bar', async ({ page }) => {
  await page.goto('/admin/miscs/new');
  await expectUploader(page);
  const box = page.locator('.attached-files-outer .plupload_container');
  await expect(box.locator('.plupload_add .ui-icon')).toHaveClass(/ui-icon-circle-plus/);
  await expect(box.locator('.plupload_start .ui-icon')).toHaveClass(/ui-icon-circle-arrow-e/);
  // The widget picks the list view through its view switch, which the
  // admin's styles hide.
  await expect(box).toHaveClass(/plupload_view_list/);
  await expect(box).toHaveClass(/ui-resizable/);

  const bar = box.locator('.plupload_progress_container');
  await expect(bar).toHaveAttribute('aria-valuenow', '0');
  const uploaded = page.waitForResponse((response) => response.url().includes('/admin/attached_files'));
  await page.locator('.attached-files-outer input[type=file]').setInputFiles('spec/fixtures/files/tiny.png');
  expect((await uploaded).status()).toBe(200);
  await expect(bar).toHaveAttribute('aria-valuenow', '100');
  await expect(box.locator('.plupload_upload_status')).toHaveText('Uploaded 1/1 files');
});

// The box takes the extensions AttachedFileUploader allows, and shows why
// the server refused a file. See #164.
test.describe('the attached-files box', () => {
  // The refusal is a 422, and Chromium logs the failed request.
  test.use({ expected: /^422 .*\/admin\/attached_files|status of 422/ });

  test('takes a gif, and shows why the server refused a file', async ({ page }) => {
    await page.goto('/admin/miscs/new');
    await expectUploader(page);
    const input = page.locator('.attached-files-outer input[type=file]');
    const sent = () => page.waitForResponse((response) => response.url().includes('/admin/attached_files'));

    // One transparent pixel.
    const gif = Buffer.from('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7', 'base64');
    let uploaded = sent();
    await input.setInputFiles({ name: 'pixel.gif', mimeType: 'image/gif', buffer: gif });
    expect((await uploaded).status()).toBe(200);
    await expect(page.locator('.file-list img[alt="pixel.gif"]')).toHaveCount(1);

    // The box's filter stops most refused files before they are sent.
    // Lift it, so the server makes the refusal.
    await page.evaluate(() => (window as any).$('.uploader').plupload('getUploader').setOption('filters', {}));
    uploaded = sent();
    await input.setInputFiles({ name: 'notes.txt', mimeType: 'text/plain', buffer: Buffer.from('Invented notes.') });
    expect((await uploaded).status()).toBe(422);
    const reason = page.locator('.attached-files-outer [role=alert]');
    await expect(reason).toBeVisible();
    await expect(reason).toHaveText('File You are not allowed to upload "txt" files, allowed types: png, jpg, jpeg, gif');
  });
});

// A date input sends nothing for a date it cannot read, such as the 30th
// of the second month of an AH range, so the server cannot refuse that
// date. The browser checks the named filter form before it sends it. See
// #177.
test('the named filter form is not sent while a date field holds a date it cannot read', async ({ page }) => {
  const name = `Example Unreadable Date ${test.info().project.name} ${Date.now()}`;
  await page.goto('/admin/named_filters/new');
  await page.locator('#named_filter_name').fill(name);
  await page.locator('#named_filter_date_format').selectOption('ah');
  const to = page.locator('#named_filter_date_to');
  await to.focus();
  await page.keyboard.type('02301440');
  expect(await to.evaluate((input: HTMLInputElement) => [input.value, input.validity.badInput])).toEqual(['', true]);

  // The browser shows its own message at the field and sends nothing. A
  // form that the browser does not check is sent at once.
  const sent = page.waitForRequest((request) => request.method() === 'POST', { timeout: 2000 })
    .then(() => true, () => false);
  await page.locator('input[type=submit]').click();
  expect(await sent).toBe(false);
  await expect(page).toHaveURL(/\/admin\/named_filters\/new$/);
  await expect(page.locator('.alert-box')).toHaveCount(0);

  await page.goto('/admin/named_filters');
  await expect(page.getByRole('heading', { name: 'Named filters' })).toBeVisible();
  await expect(page.getByText(name)).toHaveCount(0);
});

// The document tables load their rows from the server, which sorts, pages
// and searches them.
const titles = (page: Page) => page.locator('#document-datatable tbody tr td:first-child');
const search = async (page: Page, text: string) => {
  await page.locator('#document-datatable_filter input').fill(text);
  await page.locator('#document-datatable_filter input').press('Enter');
};

test('the published documents table sorts and searches', async ({ page }) => {
  const published = [
    'Example Contemporary Primary Sources',
    'Example Expert Analysis',
    'Example Historical Primary Sources',
    'Example Other Legal Documents',
    'Example Sources By School',
    'Example Special Collections',
  ];
  await page.goto('/admin/documents/published');
  await expect(titles(page)).toHaveText(published);
  await page.getByRole('columnheader', { name: /^Title/ }).click();
  await expect(titles(page)).toHaveText([...published].reverse());
  await search(page, 'Expert');
  await expect(titles(page)).toHaveText(['Example Expert Analysis']);
});

test('the unpublished documents table pages, sorts and searches', async ({ page }) => {
  const unpublished = ['Example Scan With Pages'].concat(
    Array.from({ length: 11 }, (_, i) => `Example Unpublished ${String(i + 1).padStart(2, '0')}`));
  const info = page.locator('#document-datatable_info');
  await page.goto('/admin/documents/unpublished');
  await expect(titles(page)).toHaveText(unpublished.slice(0, 10));
  await expect(info).toHaveText('Showing 1 to 10 of 12 entries');
  await page.locator('#document-datatable_next').click();
  await expect(titles(page)).toHaveText(unpublished.slice(10));
  await expect(info).toHaveText('Showing 11 to 12 of 12 entries');
  await page.getByRole('columnheader', { name: /^Title/ }).click();
  await expect(titles(page)).toHaveText([...unpublished].reverse().slice(0, 10));
  await search(page, 'Scan');
  await expect(titles(page)).toHaveText(['Example Scan With Pages']);
});
