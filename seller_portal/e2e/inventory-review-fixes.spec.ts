import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFixturePreview, storeNav } from './helpers';

// Regression coverage for the S1B-2 independent acceptance review (defects D1–D13).
// Navigation after the first page load stays in-app: the fixture catalog lives in
// memory, so a full reload would discard the change being checked.

const INVENTORY = '/s/devfx-indigo-loom/inventory';

async function openSection(page: Page, name: string) {
  await storeNav(page).getByRole('link', { name, exact: true }).click();
}

test.describe('S1B-2 review fixes', () => {
  test('D1: a price change held for review leaves the live price and shows as pending', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${INVENTORY}?q=Chanderi`);
    await page.getByRole('button', { name: 'Edit price' }).click();
    const dialog = page.getByRole('dialog', { name: 'Edit Price' });
    await dialog.getByLabel('Selling price (₹)').fill('3897');
    await dialog.getByRole('button', { name: 'Review price change' }).click();
    await page.getByRole('button', { name: 'Confirm & apply' }).click();

    const held = page.getByRole('dialog', { name: 'Price change pending review' });
    await expect(held.getByRole('status')).toContainText('Customers still pay ₹1,299.00');
    await expect(held.getByRole('status')).toContainText('₹3,897.00 goes live only if MYOON approves it');
    await held.getByRole('button', { name: 'Done' }).click();

    await expect(page.getByText('Price change pending review')).toBeVisible();
    await expect(page.getByText('Requested ₹3,897.00')).toBeVisible();
    await expect(page.getByText('₹1,299.00', { exact: true })).toBeVisible();
    await expectNoHorizontalOverflow(page);
  });

  test('D2, D4 and D8: a draft cannot be listed, unknown stock cannot be adjusted, and no price is not ₹0.00', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${INVENTORY}?q=Cotton%20lounge`);
    const toggle = page.getByRole('switch', { name: /Cotton lounge set/ });
    await expect(toggle).toBeDisabled();
    await expect(toggle).toHaveAccessibleDescription(/Only approved products can be listed/);
    await expect(page.getByText('Price not set')).toBeVisible();
    await expect(page.getByText('₹0.00')).toHaveCount(0);

    await page.getByRole('button', { name: 'Adjust stock' }).click();
    const dialog = page.getByRole('dialog', { name: 'Update Stock' });
    await expect(dialog.getByRole('tab', { name: /Adjust by amount/ })).toHaveAttribute('aria-disabled', 'true');
    await expect(dialog.getByText(/Record an exact count first/)).toBeVisible();
  });

  test('D2: a store that is not approved yet cannot list products', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-sutra-lane/inventory');
    const unlisted = page.getByRole('switch', { checked: false });
    await expect(unlisted.first()).toBeVisible();
    for (const toggle of await unlisted.all()) {
      await expect(toggle).toBeDisabled();
      await expect(toggle).toHaveAccessibleDescription(/after MYOON approves the store/);
    }
  });

  test('D3 and cache: a stock change reaches Products and Dashboard, and the ledger names the actor', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${INVENTORY}?q=Chanderi`);
    await page.getByRole('button', { name: 'Adjust stock' }).click();
    const dialog = page.getByRole('dialog', { name: 'Update Stock' });
    await dialog.getByLabel('New stock count').fill('0');
    await dialog.getByRole('button', { name: 'Save stock' }).click();
    await expect(dialog).toHaveCount(0);
    await expect(page.getByText('Sold out').first()).toBeVisible();

    await page.getByRole('button', { name: 'Adjust stock' }).click();
    await dialog.getByRole('button', { name: 'View adjustment ledger' }).click();
    await expect(dialog.getByText('By Fixture Owner')).toBeVisible();
    await expect(dialog.getByText('11 → 0')).toBeVisible();
    await dialog.getByRole('button', { name: 'Close' }).click();

    await openSection(page, 'Products');
    await expect(page.getByRole('heading', { level: 1, name: 'Products' })).toBeVisible();
    await page.getByRole('searchbox').first().fill('Chanderi');
    await page.getByRole('button', { name: /^Search$/ }).click();
    await expect(page.getByText('Sold out', { exact: true }).first()).toBeVisible();

    await openSection(page, 'Overview');
    await expect(page.getByText('Chanderi dupatta').first()).toBeVisible();
  });

  test('store switching shows only the new store inventory', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(INVENTORY);
    await expect(page.getByText('Chanderi dupatta').first()).toBeVisible();
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await openSection(page, 'Inventory');
    await expect(page).toHaveURL(/kora-threads\/inventory/);
    await expect(page.getByText('Silk-blend stole').first()).toBeVisible();
    await expect(page.getByText('Chanderi dupatta')).toHaveCount(0);
  });

  test('account switching never shows the previous account data', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-kora-threads/inventory');
    await expect(page.getByText('Silk-blend stole').first()).toBeVisible();
    const more = storeNav(page).getByRole('button', { name: 'More' });
    if (await more.isVisible()) await more.click();
    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Counter staff/ }).click();
    await expect(page).toHaveURL(/indigo-loom/);

    // Client-side navigation (no reload) to the store only the owner belongs to.
    await page.evaluate(() => {
      window.history.pushState({}, '', '/s/devfx-kora-threads/inventory');
      window.dispatchEvent(new PopStateEvent('popstate'));
    });
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
    await expect(page.getByText('Silk-blend stole')).toHaveCount(0);
  });

  test('D9: switching the fixture data state refreshes the inventory page', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(INVENTORY);
    await expect(page.getByText('Chanderi dupatta').first()).toBeVisible();
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByRole('button', { name: 'Try again' })).toBeVisible();
    await page.getByLabel('Data state').selectOption('ready');
    await expect(page.getByText('Chanderi dupatta').first()).toBeVisible();
  });

  test('D12: an out-of-range page offers a way back', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${INVENTORY}?page=99&pageSize=500`);
    await expect(page.getByText('This page is empty')).toBeVisible();
    await page.getByRole('button', { name: 'Go to page 1' }).click();
    await expect(page.getByText('Chanderi dupatta').first()).toBeVisible();
  });

  test('D13: dialogs trap focus, close on Escape and return focus to the opener', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${INVENTORY}?q=Chanderi`);
    const opener = page.getByRole('button', { name: 'Adjust stock' });
    await opener.click();
    const dialog = page.getByRole('dialog', { name: 'Update Stock' });
    await expect(dialog.getByLabel('New stock count')).toBeFocused();

    for (let i = 0; i < 12; i += 1) {
      await page.keyboard.press('Tab');
      const inside = await dialog.evaluate((node) => node.contains(document.activeElement));
      expect(inside, 'focus stays inside the dialog').toBe(true);
    }
    await page.keyboard.press('Escape');
    await expect(dialog).toHaveCount(0);
    await expect(opener).toBeFocused();
  });
});
