import { expect, test } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFilters } from './helpers';

const INVENTORY = '/s/devfx-indigo-loom/inventory';

test.describe('inventory & pricing management (fixture mode)', () => {
  test('lists inventory items as cards on mobile/tablet and a table on desktop', async ({ page }, testInfo) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(INVENTORY);

    await expect(page.getByRole('heading', { level: 1, name: /Inventory & pricing/i })).toBeVisible();
    await expect(page.getByText('Manage stock availability and selling prices for your products.')).toBeVisible();

    if (testInfo.project.name !== 'desktop-1280') {
      await expect(page.getByRole('list', { name: 'Inventory items' })).toBeVisible();
      await expect(page.getByRole('table')).toHaveCount(0);
    } else {
      await expect(page.getByRole('table', { name: 'Inventory items' })).toBeVisible();
    }
    await expectNoHorizontalOverflow(page);
  });

  test('filters inventory by stock status and search keyword', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(INVENTORY);

    // Search
    const searchInput = page.getByLabel(/Search inventory/i);
    await searchInput.fill('kurta');
    await page.getByRole('button', { name: /^Search$/i }).click();
    await expect(page).toHaveURL(/q=kurta/);
    await expect(page.getByText(/Handloom cotton kurta/i).first()).toBeVisible();

    // Filter by low stock
    await openFilters(page);
    await page.getByLabel(/Filter by stock status/i).selectOption('low_stock');
    await expect(page).toHaveURL(/status=low_stock/);

    // Filter by sold out
    await page.getByLabel(/Filter by stock status/i).selectOption('sold_out');
    await expect(page).toHaveURL(/status=sold_out/);

    // Clear filters
    await page.getByLabel(/Filter by stock status/i).selectOption('all');
    await expect(page).not.toHaveURL(/status=sold_out/);
  });

  test('owner updates stock count via set quantity and sees ledger entry', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(INVENTORY);

    const adjustButtons = page.getByRole('button', { name: /Adjust stock/i });
    await expect(adjustButtons.first()).toBeVisible();
    await adjustButtons.first().click();

    const dialog = page.getByRole('dialog', { name: /Update Stock/i });
    await expect(dialog).toBeVisible();

    // Verify item details and tabs
    await expect(dialog.getByRole('tab', { name: /Set exact count/i })).toBeVisible();
    await expect(dialog.getByRole('tab', { name: /Adjust by amount/i })).toBeVisible();

    // Set stock to 25
    const quantityInput = dialog.getByLabel(/New stock count/i);
    await quantityInput.fill('25');
    await dialog.getByRole('button', { name: /Save stock/i }).click();

    // Dialog closes
    await expect(dialog).not.toBeVisible();
    await expectNoHorizontalOverflow(page);

    // Reopen dialog to verify ledger history entry
    await adjustButtons.first().click();
    const reopenDialog = page.getByRole('dialog', { name: /Update Stock/i });
    await expect(reopenDialog).toBeVisible();

    // Expand ledger history
    await reopenDialog.getByRole('button', { name: /View adjustment ledger/i }).click();
    await expect(reopenDialog.getByText(/Exact count: Exact stock count recorded/i).first()).toBeVisible();
    await expect(reopenDialog.getByText(/By Fixture Owner/).first()).toBeVisible();
    await expect(reopenDialog.getByText(/→ 25/).first()).toBeVisible();

    await reopenDialog.getByRole('button', { name: /Close/i }).click();
    await expect(reopenDialog).not.toBeVisible();
  });

  test('owner adjusts stock with signed delta and mandatory reason', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    // A row whose stock is known: signed adjustments need an exact count first (D4).
    await page.goto(`${INVENTORY}?q=Chanderi`);

    const adjustButtons = page.getByRole('button', { name: /Adjust stock/i });
    await adjustButtons.first().click();

    const dialog = page.getByRole('dialog', { name: /Update Stock/i });
    await expect(dialog).toBeVisible();

    await dialog.getByRole('tab', { name: /Adjust by amount/i }).click();

    const deltaInput = dialog.getByLabel(/Change in stock/i);
    await deltaInput.fill('4');

    const reasonSelect = dialog.getByLabel(/Reason for adjustment/i);
    await reasonSelect.selectOption('Restock from workshop');

    await dialog.getByRole('button', { name: /Apply adjustment/i }).click();
    await expect(dialog).not.toBeVisible();
  });

  test('owner edits price with 2-stage review confirmation and discount validation', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(INVENTORY);

    const priceButtons = page.getByRole('button', { name: /Edit price/i });
    await priceButtons.first().click();

    const dialog = page.getByRole('dialog');
    await expect(dialog).toBeVisible();

    // Validation: original price less than selling price
    const sellingInput = dialog.getByLabel(/Selling price/i);
    const originalInput = dialog.getByLabel(/Original price/i);

    await sellingInput.fill('3000');
    await originalInput.fill('2000');
    await dialog.getByRole('button', { name: /Review price change/i }).click();

    await expect(dialog.getByText(/Original price must be higher than the selling price/i)).toBeVisible();

    // Fix discount
    await originalInput.fill('3500');
    await dialog.getByRole('button', { name: /Review price change/i }).click();

    // Now in confirm stage
    await expect(dialog.getByRole('heading', { name: /Confirm Price Update/i })).toBeVisible();
    await expect(dialog.getByText(/Proposed Selling Price/i)).toBeVisible();
    await expect(dialog.getByText(/₹3,000/i).first()).toBeVisible();

    await dialog.getByRole('button', { name: /Confirm & apply/i }).click();
    await expect(dialog).not.toBeVisible();
  });

  test('staff has stock adjustment permissions but cannot edit price or listing availability', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto(INVENTORY);

    await expect(page.getByText(/Staff access: You can view stock counts and submit adjustments with a reason/i)).toBeVisible();

    // Adjust stock is enabled
    const adjustButtons = page.getByRole('button', { name: /Adjust stock/i });
    await expect(adjustButtons.first()).toBeEnabled();

    // Edit price is disabled
    const priceButtons = page.getByRole('button', { name: /Edit price/i });
    for (const btn of await priceButtons.all()) {
      await expect(btn).toBeDisabled();
    }

    // Availability switches are disabled
    const switches = page.getByRole('switch');
    for (const sw of await switches.all()) {
      await expect(sw).toBeDisabled();
    }
  });

  test('suspended store has read-only inventory with all actions disabled', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-mira-handloom/inventory');

    await expect(page.getByText(/Store suspended: Inventory counts, pricing, and availability are in read-only mode/i)).toBeVisible();

    // Adjust buttons disabled
    const adjustButtons = page.getByRole('button', { name: /Adjust stock/i });
    for (const btn of await adjustButtons.all()) {
      await expect(btn).toBeDisabled();
    }

    // Price buttons disabled
    const priceButtons = page.getByRole('button', { name: /Edit price/i });
    for (const btn of await priceButtons.all()) {
      await expect(btn).toBeDisabled();
    }

    // Switches disabled
    const switches = page.getByRole('switch');
    for (const sw of await switches.all()) {
      await expect(sw).toBeDisabled();
    }
  });

  test('Phase 5: variant isolation, collapsible groups, category & dot status filters, history modal, and responsive breakpoint', async ({
    page,
  }) => {
    const errors: string[] = [];
    page.on('console', (msg) => {
      if (msg.type() === 'error') errors.push(msg.text());
    });
    page.on('pageerror', (err) => {
      errors.push(err.message);
    });

    await enterAs(page, /Owner of several stores/);
    await page.setViewportSize({ width: 1280, height: 800 });
    await page.goto(INVENTORY);

    // Desktop table at > 1200px keeps full 14px font and dot+text stock & review statuses without pill badges
    const table = page.getByRole('table', { name: 'Inventory items' });
    await expect(table).toBeVisible();
    expect(await table.evaluate((el) => getComputedStyle(el).fontSize)).toBe('14px');
    await expect(table.locator('.inv-status .badge')).toHaveCount(0);
    await expect(page.locator('.inv .prd-tag')).toHaveCount(0);
    const reviewStatusStyle = await table.locator('.inv-review-status').first().evaluate((el) => {
      const cs = getComputedStyle(el);
      return { bg: cs.backgroundColor, borderWidth: cs.borderTopWidth };
    });
    expect(reviewStatusStyle.borderWidth).toBe('0px');
    expect(reviewStatusStyle.bg).toBe('rgba(0, 0, 0, 0)');
    await expectNoHorizontalOverflow(page);

    // Responsive transitions: 1200/1100/1024 -> 2-column cards, 390/360 -> 1-column cards
    for (const width of [1200, 1100, 1024]) {
      await page.setViewportSize({ width, height: 800 });
      const cards = page.getByRole('list', { name: 'Inventory items' });
      await expect(cards).toBeVisible();
      await expect(page.getByRole('table')).toHaveCount(0);
      expect(await cards.evaluate((el) => getComputedStyle(el).gridTemplateColumns.trim().split(/\s+/).length)).toBe(2);
      await expectNoHorizontalOverflow(page);
    }

    await page.setViewportSize({ width: 390, height: 844 });
    const mobileCards = page.getByRole('list', { name: 'Inventory items' });
    await expect(mobileCards).toBeVisible();
    expect(await mobileCards.evaluate((el) => getComputedStyle(el).gridTemplateColumns.trim().split(/\s+/).length)).toBe(1);
    await expectNoHorizontalOverflow(page);

    // Variant-level isolation & collapsible group at desktop
    await page.setViewportSize({ width: 1280, height: 800 });
    await page.getByRole('searchbox', { name: 'Search inventory' }).fill('Handloom cotton kurta');
    await page.getByRole('button', { name: /^Search$/ }).click();
    await expect(page.getByText('Ajrakh wrap skirt')).toHaveCount(0);
    await expect(page.getByText('S • Indigo')).toBeVisible();
    await expect(page.getByText('M • Indigo')).toBeVisible();
    await expect(page.getByText('L • Indigo')).toBeVisible();

    // product_asc sorts sizes alphabetically: rows(0) = L • Indigo (0), rows(1) = M • Indigo (2), rows(2) = S • Indigo (6)
    await page.getByRole('button', { name: 'Adjust stock' }).first().click();
    const dialog = page.getByRole('dialog', { name: /Update Stock/i });
    await dialog.getByLabel('New stock count').fill('9');
    const reviewBox = dialog.getByLabel('Stock quantity review');
    await expect(reviewBox).toContainText('Current stock');
    await expect(reviewBox).toContainText('Adjustment');
    await expect(reviewBox).toContainText('Resulting stock');
    await expect(reviewBox).toContainText('+9');
    await expect(reviewBox).toContainText('9 units');
    await dialog.getByRole('button', { name: 'Save stock' }).click();
    await expect(dialog).toHaveCount(0);

    // Other variants remain isolated (L = 9 In stock, M = 2 Low stock, S = 6 In stock)
    const rows = page.locator('.inv-table tbody tr');
    await expect(rows.nth(0)).toContainText('9');
    await expect(rows.nth(0)).toContainText('In stock');
    await expect(rows.nth(1)).toContainText('2');
    await expect(rows.nth(1)).toContainText('Low stock');
    await expect(rows.nth(2)).toContainText('6');
    await expect(rows.nth(2)).toContainText('In stock');

    // Open standalone Stock History modal for first variant
    await page.getByRole('button', { name: 'View stock history for Handloom cotton kurta, L • Indigo' }).click();
    const historyDialog = page.getByRole('dialog', { name: /Stock Adjustment History/i });
    await expect(historyDialog).toBeVisible();
    await expect(historyDialog).toContainText('0 → 9');
    await historyDialog.getByRole('button', { name: 'Done' }).click();

    // Collapse and re-expand the multi-variant product group
    await page.getByRole('button', { name: /Collapse 3 options/ }).click();
    await expect(page.getByText('3 options collapsed')).toBeVisible();
    await page.getByRole('button', { name: /Expand 3 options/ }).click();
    await expect(page.getByText('M • Indigo')).toBeVisible();

    // Category filter & Reset filters work cleanly
    await page.getByRole('button', { name: 'Reset filters' }).click();
    await page.getByLabel('Category').selectOption('devfx-dupattas');
    await expect(page.getByText('Chanderi dupatta').first()).toBeVisible();
    await expect(page.getByText('Handloom cotton kurta')).toHaveCount(0);
    await page.getByRole('button', { name: 'Reset filters' }).click();
    await expectNoHorizontalOverflow(page);
    expect(errors).toEqual([]);
  });
});
