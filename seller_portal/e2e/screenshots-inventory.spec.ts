import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { enterAs } from './helpers';

// S1B-2 review screenshots, written to MYOON/docs/screenshots/s1b2.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 's1b2');
const INVENTORY = '/s/devfx-indigo-loom/inventory';

function shooter(page: Page, testInfo: TestInfo) {
  return async (name: string) => {
    fs.mkdirSync(OUT_DIR, { recursive: true });
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
  };
}

test.describe('S1B-2 review screenshots', () => {
  test('owner inventory and pricing management screens', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Owner of several stores/);

    // 01: Main Inventory screen
    await page.goto(INVENTORY);
    await expect(page.getByRole('heading', { level: 1, name: /Inventory & Pricing/i })).toBeVisible();
    await shot('01-inventory-list');

    // 02: Low stock filter
    await page.goto(`${INVENTORY}?status=low_stock`);
    await expect(page).toHaveURL(/status=low_stock/);
    await shot('02-inventory-low-stock');

    // 03: Stock dialog on a row with known stock, with the ledger open
    await page.goto(INVENTORY + '?q=Chanderi');
    await page.getByRole('button', { name: /Adjust stock/i }).first().click();
    const stockDialog = page.getByRole('dialog', { name: /Update Stock/i });
    await expect(stockDialog).toBeVisible();
    await stockDialog.getByRole('button', { name: /View adjustment ledger/i }).click();
    await shot('03-stock-modal');

    await stockDialog.getByRole('tab', { name: /Adjust by amount/i }).click();
    await shot('04-stock-modal-adjust-tab');
    await stockDialog.getByRole('button', { name: /Close/i }).click();

    // 04b: Stock never entered: only an exact count is offered (D4)
    await page.goto(INVENTORY + '?q=Cotton%20lounge');
    await page.getByRole('button', { name: /Adjust stock/i }).first().click();
    await expect(page.getByText(/Record an exact count first/)).toBeVisible();
    await shot('04b-stock-modal-not-entered');
    await page.getByRole('button', { name: /Close/i }).click();

    // 05: Price dialog, edit step
    await page.goto(INVENTORY + '?q=Chanderi');
    await page.getByRole('button', { name: /Edit price/i }).first().click();
    const priceDialog = page.getByRole('dialog');
    await expect(priceDialog).toBeVisible();
    await shot('05-price-modal-edit');

    // 06: Confirm step (the browser does not predict whether review is needed)
    await priceDialog.getByLabel(/Selling price/i).fill('3897');
    await priceDialog.getByRole('button', { name: /Review price change/i }).click();
    await expect(priceDialog.getByRole('heading', { name: /Confirm Price Update/i })).toBeVisible();
    await shot('06-price-modal-confirm');

    // 06b: The fixture server held the change for review (D1)
    await priceDialog.getByRole('button', { name: /Confirm & apply/i }).click();
    await expect(page.getByRole('heading', { name: 'Price change pending review' })).toBeVisible();
    await shot('06b-price-held-for-review');
    await page.getByRole('button', { name: 'Done' }).click();

    // 06c: The list keeps the live price and marks the pending change
    await expect(page.getByText('Requested ₹3,897.00')).toBeVisible();
    await shot('06c-inventory-pending-price');

    // 07: Suspended store perspective
    await page.goto('/s/devfx-mira-handloom/inventory');
    await expect(page.getByText(/Store suspended: Inventory counts, pricing, and availability are in read-only mode/i)).toBeVisible();
    await shot('07-suspended-store-inventory');
  });

  test('staff inventory screens', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Counter staff/);
    await page.goto(INVENTORY);
    await expect(page.getByText(/Staff access: You can view stock counts and submit adjustments with a reason/i)).toBeVisible();
    await shot('08-staff-inventory');
  });
});
