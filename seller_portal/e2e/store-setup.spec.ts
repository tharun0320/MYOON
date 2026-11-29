import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

// Screen 3 of seller onboarding (/onboarding/store), fixture mode.
const URL = '/onboarding/store';
// A 1x1 PNG: enough for the preview and the type and size checks.
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

test.describe('store profile, Screen 3 (fixture mode)', () => {
  test('from Screen 2 to Screen 3, filled by keyboard, with two separate images, then on to Screen 4', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.waitForURL(/\/apply/);
    await page.goto('/onboarding/business');
    await page.getByRole('radio', { name: /Yes, my business is GST-registered/ }).check();
    await page.getByRole('textbox', { name: 'GSTIN' }).fill('33ABCDE1234F1Z7');
    await page.getByRole('textbox', { name: 'Legal business name' }).fill('Sample Threads Private Limited');
    await page.getByRole('button', { name: 'Save and continue' }).click();

    await expect(page).toHaveURL(/\/onboarding\/store$/);
    await expect(page.getByRole('heading', { level: 1, name: 'Set up your store' })).toBeVisible();
    await expect(page.getByText('Step 3 of 7')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'empty');

    await page.getByRole('button', { name: 'Save and continue' }).press('Enter');
    await expect(page.getByText('Enter your store name.')).toBeVisible();
    await expect(page.getByRole('textbox', { name: 'Store name' })).toBeFocused();
    await audit(page, 'errors');

    // Keyboard through the fields.
    await page.keyboard.type('Sample Threads');
    await page.getByRole('textbox', { name: 'Store owner name' }).fill('Sample Owner');
    await page.getByRole('combobox', { name: 'Business type' }).selectOption('private_limited');
    await page.getByRole('searchbox', { name: 'Search categories' }).fill('foot');
    await page.getByRole('checkbox', { name: 'Footwear' }).press('Space');
    await expect(page.getByRole('checkbox', { name: 'Footwear' })).toBeChecked();
    await page.getByRole('searchbox', { name: 'Search categories' }).fill('');
    await page.getByRole('checkbox', { name: 'Accessories' }).check();
    await expect(page.getByText('2 selected:')).toBeVisible();

    // Two separate boxes, two separate files.
    const preview = 'Preview only — not uploaded';
    const logoBox = page.getByRole('region', { name: 'Store logo' });
    const storefrontBox = page.getByRole('region', { name: 'Storefront photo' });
    await page.locator('.sp-upload--logo input[type=file]').setInputFiles({ name: 'logo.png', mimeType: 'image/png', buffer: PNG });
    await expect(page.getByAltText('Store logo preview')).toBeVisible();
    await expect(logoBox.getByText(preview)).toBeVisible();
    await expect(storefrontBox.getByText(preview)).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Upload photo' })).toBeVisible();
    await page.locator('.sp-upload--storefront input[type=file]').setInputFiles({ name: 'front.png', mimeType: 'image/png', buffer: PNG });
    await expect(page.getByAltText('Storefront photo preview')).toBeVisible();
    await expect(page.getByAltText('Store logo preview')).toBeVisible();
    await expect(storefrontBox.getByText(preview)).toBeVisible();
    await expect(page.getByText(preview)).toHaveCount(2);
    await expectNoHorizontalOverflow(page);
    await audit(page, 'filled with images');

    await page.getByRole('button', { name: 'Save and continue' }).click();
    // Screen 3 continues to Screen 4.
    await expect(page).toHaveURL(/\/onboarding\/location$/);
  });

  test('a missing category is one quiet message: the search box and the list keep their normal borders', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.waitForURL(/\/apply/);
    await page.goto(URL);
    await page.getByRole('textbox', { name: 'Store name' }).fill('Sample Threads');
    await page.getByRole('textbox', { name: 'Store owner name' }).fill('Sample Owner');
    await page.getByRole('combobox', { name: 'Business type' }).selectOption('other');

    const borders = () =>
      page.evaluate(() => {
        const color = (selector: string) => {
          const element = document.querySelector(selector);
          return element === null ? 'missing' : getComputedStyle(element).borderTopColor;
        };
        return { search: color('#sp-category-search'), list: color('.sp-categories__list') };
      });
    const before = await borders();
    await page.getByRole('button', { name: 'Save and continue' }).click();

    await expect(page.getByText('Choose at least one category.')).toHaveCount(1);
    await expect(page.getByRole('checkbox', { name: 'Fashion and apparel' })).toBeFocused();
    expect(await borders(), 'neither the search box nor the list turns red').toEqual(before);
    await expectNoHorizontalOverflow(page);
    await audit(page, 'category error');

    await page.getByRole('checkbox', { name: 'Footwear' }).check();
    await expect(page.getByText('Choose at least one category.')).toHaveCount(0);
  });

  test('Back returns to Screen 2 with its answers kept', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.waitForURL(/\/apply/);
    await page.goto('/onboarding/business');
    await page.getByRole('radio', { name: /Yes, my business is GST-registered/ }).check();
    await page.getByRole('textbox', { name: 'GSTIN' }).fill('33ABCDE1234F1Z7');
    await page.getByRole('textbox', { name: 'Legal business name' }).fill('Sample Threads Private Limited');
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page).toHaveURL(new RegExp(`${URL}$`));
    await page.getByRole('link', { name: 'Back' }).click();
    await expect(page).toHaveURL(/\/onboarding\/business$/);
    await expect(page.getByRole('textbox', { name: 'GSTIN' })).toHaveValue('33ABCDE1234F1Z7');
  });
});
