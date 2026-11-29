import { expect, test } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFilters } from './helpers';

const LIST = '/s/devfx-indigo-loom/products';

test.describe('product management (fixture mode)', () => {
  test('lists products as cards on phones and tablets and a table on desktop, with pagination', async ({ page }, testInfo) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(LIST);
    await expect(page.getByText('Showing 1–10 of 24')).toBeVisible();
    if (testInfo.project.name !== 'desktop-1280') {
      await expect(page.getByRole('list', { name: 'Products in this store' })).toBeVisible();
      await expect(page.getByRole('table')).toHaveCount(0);
    } else {
      await expect(page.getByRole('table', { name: 'Products in this store' })).toBeVisible();
    }
    await expectNoHorizontalOverflow(page);
    await page.getByRole('button', { name: 'Next' }).click();
    await expect(page.getByText('Showing 11–20 of 24')).toBeVisible();
    await expect(page).toHaveURL(/page=2/);
  });

  test('filters persist in the URL and survive reload', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(LIST);
    await openFilters(page);
    await page.getByLabel('Review status').selectOption('draft');
    await expect(page).toHaveURL(/status=draft/);
    await page.reload();
    await openFilters(page);
    await expect(page.getByLabel('Review status')).toHaveValue('draft');
    await expect(page.getByText(/Showing 1–\d of \d/)).toBeVisible();
  });

  test('owner creates a draft, sees validation, then submits it for review', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${LIST}/new`);
    await page.getByRole('button', { name: 'Submit for review' }).click();
    await expect(page.getByRole('alert')).toContainText('Product name: Enter a product name');
    await expectNoHorizontalOverflow(page);

    await page.getByLabel('Product name').fill('Browser test kurta');
    await page.getByLabel('Category').selectOption('devfx-kurtas');
    await page.getByLabel('Description', { exact: true }).fill('Synthetic product created by the browser test.');
    await page.getByRole('button', { name: 'Add photo placeholder' }).click();
    await page.getByLabel('Selling price (₹)').fill('2199');
    await page.getByLabel('Colour for the sizes').fill('Rust');
    for (const size of ['S', 'M']) await page.getByRole('button', { name: size, exact: true }).click();
    await page.getByRole('button', { name: 'Add sizes' }).click();
    const skus = page.getByLabel('SKU', { exact: true });
    const stock = page.getByLabel('Stock', { exact: true });
    await skus.nth(0).fill('BTK-RS');
    await skus.nth(1).fill('BTK-RM');
    await stock.nth(0).fill('3');
    await stock.nth(1).fill('5');
    await page.getByLabel('HSN code').fill('6206');
    // A sized kurta needs its size guide before review (owner decision, 2026-11-26).
    await page.getByRole('button', { name: 'Submit for review' }).click();
    await expect(page.getByRole('alert')).toContainText('Size guide: Add a size guide for this product’s sizes');
    const guide = page.getByRole('region', { name: 'D. Size guide' });
    await guide.getByLabel('S chest (in)').fill('38');
    await guide.getByLabel('S length (in)').fill('42');
    await guide.getByLabel('M chest (in)').fill('40');
    await guide.getByLabel('M length (in)').fill('43');
    await guide.getByLabel('Measured by').fill('Measured by our store');
    await expect(guide.getByRole('figure', { name: 'Customer preview' }).getByRole('table')).toContainText('Chest (in)');
    await page.getByRole('button', { name: 'Submit for review' }).click();

    await expect(page.getByText('Submitted for review.')).toBeVisible();
    await expect(page.getByRole('heading', { level: 1, name: 'Browser test kurta' })).toBeVisible();
    await expect(page.getByText('Not verified yet')).toBeVisible();
    await expect(page.getByRole('region', { name: 'Size guide' }).getByRole('table')).toContainText('M4043');
    await expectNoHorizontalOverflow(page);
  });

  test('size guide: unit conversion, removed sizes and the read-only preview', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${LIST}/new`);
    await page.getByLabel('Product name').fill('Browser size guide kurta');
    await expect(page.getByLabel('Category')).toBeEnabled();
    await page.getByLabel('Category').selectOption('devfx-kurtas');
    await page.getByLabel('Colour for the sizes').fill('Rust');
    for (const size of ['S', 'M']) await page.getByRole('button', { name: size, exact: true }).click();
    await page.getByRole('button', { name: 'Add sizes' }).click();
    const guide = page.getByRole('region', { name: 'D. Size guide' });
    await guide.getByLabel('S chest (in)').fill('38');
    await guide.getByRole('radio', { name: 'Centimetres' }).check();
    await expect(guide.getByLabel('S chest (cm)')).toHaveValue('96.5');
    await guide.getByRole('radio', { name: 'Inches' }).check();
    await expect(guide.getByLabel('S chest (in)')).toHaveValue('38');
    await page.getByRole('button', { name: 'Remove option 1' }).click();
    await expect(guide.getByText('Removed sizes, not shown to customers')).toBeVisible();
    await expect(guide.getByLabel('S chest (in)')).toHaveCount(0);
    await expectNoHorizontalOverflow(page);

    await page.goto(`${LIST}/devfx-handloom-cotton-kurta`);
    const panel = page.getByRole('region', { name: 'Size guide' });
    await expect(panel.getByRole('table')).toContainText('Shoulder (in)');
    await expect(panel.getByRole('textbox')).toHaveCount(0);
    await expectNoHorizontalOverflow(page);
  });

  test('staff can read products but not edit them', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto(LIST);
    await expect(page.getByText(/Your role can see products but not change them/)).toBeVisible();
    await expect(page.getByRole('link', { name: 'New product' })).toHaveCount(0);
    await page.goto(`${LIST}/devfx-bandhani-stole/edit`);
    await expect(page.getByText('Your role cannot open product editing')).toBeVisible();
  });

  test('approved product edits become a change request', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${LIST}/devfx-tie-dye-scarf`);
    await page.getByRole('link', { name: 'Request changes' }).click();
    await expect(page.getByLabel('Selling price (₹)')).toHaveAttribute('readonly', '');
    await page.getByLabel('Description', { exact: true }).fill('Lightweight tie-dye scarf, now with a fringe.');
    await page.getByRole('button', { name: 'Send change request' }).click();
    await expect(page.getByText(/Change request sent/)).toBeVisible();
    await expect(page.getByText('Change request in review')).toBeVisible();
  });

  test('S1A sections still work next to products', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expect(page.getByRole('list', { name: 'Orders by fulfilment step' })).toBeVisible();
    for (const path of ['orders', 'inventory', 'store', 'team']) {
      await page.goto(`/s/devfx-indigo-loom/${path}`);
      await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
    }
  });

  test('Phase 4: KPIs, status tabs, category filtering, detail gallery, and Unlist confirmation work across viewports', async ({ page }) => {
    const errors: string[] = [];
    page.on('console', (msg) => {
      if (msg.type() === 'error') errors.push(msg.text());
    });
    page.on('pageerror', (err) => {
      errors.push(err.message);
    });

    await enterAs(page, /Owner of several stores/);
    await page.goto(LIST);

    const kpis = page.getByLabel('Catalog summary');
    await expect(kpis).toContainText('Total products');
    await expect(kpis).toContainText('24');
    await expect(kpis).toContainText('Active products');
    await expect(kpis).toContainText('14');
    await expectNoHorizontalOverflow(page);

    // Quick status tab syncs with select
    await page.getByRole('group', { name: 'Quick status tabs' }).getByRole('button', { name: /Draft/ }).click();
    await expect(page).toHaveURL(/status=draft/);
    await expect(page.getByText('Showing 1–3 of 3')).toBeVisible();

    // Reset via Category filter & chip
    await page.getByRole('group', { name: 'Quick status tabs' }).getByRole('button', { name: /^All/ }).click();
    await openFilters(page);
    await page.getByLabel('Category').selectOption('devfx-kurtas');
    await expect(page.getByText('Showing 1–3 of 3')).toBeVisible();
    await page.getByRole('button', { name: 'Reset all' }).click();
    await expect(page.getByText('Showing 1–10 of 24')).toBeVisible();

    // Detail page gallery & Unlist -> Re-list confirmation modal
    await page.goto(`${LIST}/devfx-handloom-cotton-kurta`);
    await expect(page.getByText('Cover photo')).toBeVisible();
    await page.getByRole('button', { name: 'Photo 2' }).click();
    await expect(page.getByText('Viewing photo 2 of 3')).toBeVisible();
    await expectNoHorizontalOverflow(page);

    await page.getByRole('button', { name: 'Unlist product' }).click();
    const dialog = page.getByRole('dialog', { name: 'Unlist product' });
    await dialog.getByRole('button', { name: 'Unlist product' }).click();
    await expect(page.getByText('Product unlisted from customers.')).toBeVisible();

    await page.getByRole('button', { name: 'Re-list product' }).click();
    const relistDialog = page.getByRole('dialog', { name: 'Re-list product' });
    await relistDialog.getByRole('button', { name: 'Re-list product' }).click();
    await expect(page.getByText('Product re-listed to customers.')).toBeVisible();

    // Add Product multi-colour matrix + MRP discount preview + specs helper + Section F live readiness
    await page.goto(`${LIST}/new`);
    await page.getByLabel('Product name').fill('E2E Handloom Kurta');
    await page.getByLabel('Category').selectOption('devfx-kurtas');
    await page.getByLabel('Material / fabric').fill('100% Cotton');
    await page.getByLabel('Country of origin').fill('India');
    await page.getByRole('button', { name: 'Add details to description' }).click();
    await page.getByRole('button', { name: 'Add photo placeholder' }).click();
    await page.getByLabel('Selling price (₹)').fill('1500');
    await page.getByLabel(/Price before discount/).fill('2000');
    await expect(page.getByText(/25% off/)).toBeVisible();

    await page.getByLabel('Colour for the sizes').fill('Indigo, Ivory');
    for (const size of ['S', 'M']) await page.getByRole('button', { name: size, exact: true }).click();
    await page.getByRole('button', { name: 'Add sizes' }).click();
    await expect(page.getByLabel('SKU', { exact: true })).toHaveCount(4);
    await page.getByRole('button', { name: 'Auto-fill empty SKUs' }).click();

    await expectNoHorizontalOverflow(page);
    expect(errors).toEqual([]);
  });

  test('Phase 4 Final Polish: switches to 2-column cards at 1200px without shrinking table font and shows Verified (sample data)', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.setViewportSize({ width: 1280, height: 800 });
    await page.goto(LIST);

    const table = page.getByRole('table', { name: 'Products in this store' });
    await expect(table).toBeVisible();
    const tableFontPx = await table.evaluate((el) => getComputedStyle(el).fontSize);
    expect(tableFontPx).toBe('14px');
    await expectNoHorizontalOverflow(page);

    for (const width of [1200, 1100, 1024]) {
      await page.setViewportSize({ width, height: 800 });
      const cards = page.getByRole('list', { name: 'Products in this store' });
      await expect(cards).toBeVisible();
      await expect(page.getByRole('table')).toHaveCount(0);
      const trackCount = await cards.evaluate((el) => getComputedStyle(el).gridTemplateColumns.trim().split(/\s+/).length);
      expect(trackCount).toBe(2);
      await expectNoHorizontalOverflow(page);
    }

    await page.setViewportSize({ width: 390, height: 844 });
    const mobileCards = page.getByRole('list', { name: 'Products in this store' });
    await expect(mobileCards).toBeVisible();
    const mobileTracks = await mobileCards.evaluate((el) => getComputedStyle(el).gridTemplateColumns.trim().split(/\s+/).length);
    expect(mobileTracks).toBe(1);
    await expectNoHorizontalOverflow(page);

    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto(`${LIST}/devfx-handloom-cotton-kurta`);
    const detailBadge = page.locator('.prd-verify-status');
    await expect(detailBadge).toHaveText('Verified (sample data)');
    await expect(detailBadge.locator('.prd-dot--turquoise')).toBeVisible();
    await expect(page.getByText('Verified by MYOON')).toHaveCount(0);
    await expect(page.getByText(/simulated with fixture data/)).toBeVisible();
    await expectNoHorizontalOverflow(page);

    await page.goto(`${LIST}/devfx-chanderi-dupatta/edit`);
    await expect(page.locator('.prd-verify-status')).toHaveText('Verified (sample data)');
    await expect(page.getByText('Verified by MYOON')).toHaveCount(0);
    await page.getByLabel('HSN code').fill('6215');
    await expect(page.getByText('Not verified yet')).toBeVisible();
    await expectNoHorizontalOverflow(page);
  });
});
