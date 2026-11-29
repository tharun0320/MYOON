import path from 'node:path';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { enterAs } from './helpers';

// S1B-1 review screenshots, written to MYOON/docs/screenshots/s1b1.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 's1b1');
const LIST = '/s/devfx-indigo-loom/products';

function shooter(page: Page, testInfo: TestInfo) {
  return async (name: string) => {
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
  };
}

test.describe('S1B-1 review screenshots', () => {
  test('owner product screens', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Owner of several stores/);

    await page.goto(LIST);
    await expect(page.getByText('Showing 1–10 of 24')).toBeVisible();
    await shot('01-product-list');
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-01b-product-list-first-screen.png`) });

    await page.goto(`${LIST}?status=rejected`);
    await expect(page.getByText('Showing 1–2 of 2')).toBeVisible();
    await shot('02-product-list-filtered');

    await page.goto(`${LIST}/devfx-bandhani-stole`);
    await expect(page.getByText(/Note from the MYOON review/)).toBeVisible();
    await shot('03-detail-changes-needed');

    await page.goto(`${LIST}/devfx-linen-coord-set`);
    await expect(page.getByText('Change request in review')).toBeVisible();
    await shot('04-detail-change-request-pending');

    await page.goto(`${LIST}/devfx-ajrakh-wrap-skirt/edit`);
    await expect(page.getByLabel('Product name')).toBeVisible();
    await shot('05-editor-draft');

    await page.goto(`${LIST}/new`);
    await page.getByLabel('Product name').fill('Half-finished kurta');
    await page.getByRole('button', { name: 'Submit for review' }).click();
    await expect(page.getByRole('alert')).toBeVisible();
    await shot('06-editor-validation');

    await page.goto(`${LIST}/devfx-chanderi-dupatta/edit`);
    await expect(page.getByRole('heading', { level: 1, name: /Request changes/ })).toBeVisible();
    await shot('07-editor-change-request');

    await page.goto(`${LIST}/devfx-myoon-basics-cotton-tee`);
    await expect(page.getByText('MYOON catalog product.')).toBeVisible();
    await shot('08-detail-myoon-catalog-product');

    await page.goto(`${LIST}/devfx-zari-border-saree`);
    await expect(page.getByText(/MYOON has hidden this product/)).toBeVisible();
    await shot('09-detail-suspended-product');

    await page.goto('/s/devfx-mira-handloom/products');
    await expect(page.getByText(/Catalog changes are paused/)).toBeVisible();
    await shot('10-suspended-store-list');

    await page.goto(LIST);
    await page.getByLabel('Data state').selectOption('empty');
    await expect(page.getByText('No products yet')).toBeVisible();
    await shot('11-list-empty');
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByText('Could not reach MYOON')).toBeVisible();
    await shot('12-list-error');
    await page.getByLabel('Data state').selectOption('ready');
  });

  test('staff product screens', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Counter staff/);
    await page.goto(LIST);
    await expect(page.getByText(/Your role can see products but not change them/)).toBeVisible();
    await shot('13-staff-list-read-only');
    await page.goto(`${LIST}/devfx-handloom-cotton-kurta`);
    await expect(page.getByRole('heading', { level: 1, name: 'Handloom cotton kurta' })).toBeVisible();
    await shot('14-staff-detail-read-only');
  });
});
