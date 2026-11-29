import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFixturePreview } from './helpers';

const BASE = '/s/devfx-indigo-loom/store';
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a7AsAAAAASUVORK5CYII=', 'base64');

async function openSettings(page: Page) {
  const more = page.getByRole('button', { name: 'More', exact: true });
  if (await more.isVisible()) await more.click();
  await page.getByRole('link', { name: 'Store settings', exact: true }).click();
}

test.describe('Phase 6 store settings', () => {
  test('branding files are validated and local previews stay out of saved settings', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(BASE);
    const logo = page.getByLabel('Choose store logo file');
    await logo.setInputFiles({ name: 'disallowed.gif', mimeType: 'image/gif', buffer: Buffer.from('GIF') });
    await expect(page.getByRole('alert')).toContainText('Choose a JPG, PNG or WebP image.');
    await logo.setInputFiles({ name: 'oversize.png', mimeType: 'image/png', buffer: Buffer.alloc(5 * 1024 * 1024 + 1) });
    await expect(page.getByRole('alert')).toContainText('Choose an image of 5 MB or less.');
    await logo.setInputFiles({ name: 'preview-logo.png', mimeType: 'image/png', buffer: PNG });
    await page.getByLabel('Choose storefront photo file').setInputFiles({ name: 'preview-photo.png', mimeType: 'image/png', buffer: PNG });
    await expect(page.getByText('Local preview only. This image stays in this tab.')).toHaveCount(2);
    await expect(page.getByRole('img', { name: 'Store logo preview' })).toHaveAttribute('src', /^blob:/);
    await expect(page.getByTestId('save-profile-btn')).toBeDisabled();
    await page.getByRole('button', { name: 'Clear preview store logo' }).click();
    await expect(page.getByText('preview-logo.png')).toHaveCount(0);
    await expect(page.getByText('preview-photo.png')).toBeVisible();
    await page.getByLabel('Store description').fill('Fixture description update');
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-success-msg')).toBeVisible();
    await page.getByRole('link', { name: 'Location and contact' }).click();
    await page.getByRole('link', { name: 'Store profile' }).click();
    await expect(page.getByText('preview-photo.png')).toHaveCount(0);
    await expect(page.getByLabel('Store description')).toHaveValue('Fixture description update');
  });

  test('pending and suspended stores have distinct permissions, with no tax details for staff', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-sutra-lane/store');
    await expect(page.getByRole('note')).toContainText('Awaiting approval');
    await expect(page.getByLabel('Store name')).toBeEnabled();
    await expect(page.getByText('No image')).toBeVisible();
    await page.goto('/s/devfx-mira-handloom/store/availability');
    await expect(page.getByTestId('store-suspended-alert')).toBeVisible();
    await expect(page.getByTestId('add-closure-btn')).toHaveCount(0);

    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Counter staff/ }).click();
    await page.goto(`${BASE}/business`);
    await expect(page.getByText('Business and tax details are limited to owners and managers')).toBeVisible();
    await expect(page.getByText('Indigo Loom Handlooms LLP')).toHaveCount(0);
    await expect(page.getByTestId('tax-profile-card')).toHaveCount(0);
    await expect(page.getByRole('link', { name: 'Business and tax' })).toHaveCount(0);
  });

  test('store switching shows only the active store tax profile and handles read failures', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${BASE}/business`);
    await expect(page.getByText('Indigo Loom Handlooms LLP')).toBeVisible();

    await page.getByLabel('Data state').selectOption('slow');
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await expect(page.getByText('Indigo Loom Handlooms LLP')).toHaveCount(0);
    await openSettings(page);
    await page.getByRole('link', { name: 'Business and tax' }).click();
    await expect(page.getByText('Indigo Loom Handlooms LLP')).toHaveCount(0);
    await expect(page.getByText('Kora Threads Private Limited')).toBeVisible();

    await page.getByLabel('Data state').selectOption('error');
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Sutra Lane/ }).click();
    await openSettings(page);
    await expect(page.getByRole('main').getByRole('button', { name: 'Try again' })).toBeVisible({ timeout: 12_000 });
    await expect(page.getByText('Kora Threads Private Limited')).toHaveCount(0);
    await expect(page.getByText('Indigo Loom Handlooms LLP')).toHaveCount(0);
    await page.getByLabel('Data state').selectOption('ready');
    await expect(page.getByLabel('Store name')).toHaveValue('Sutra Lane');
  });

  test('suspension keeps the store unavailable both within and outside scheduled hours', async ({ page }) => {
    await page.clock.setFixedTime(new Date('2026-11-10T06:30:00Z'));
    await enterAs(page, /Owner of several stores/);
    const route = '/s/devfx-mira-handloom/store/availability';
    await page.goto(route);
    const summary = page.getByRole('region', { name: 'Store availability', exact: true });
    await expect(summary.getByText('Within opening hours', { exact: true })).toBeVisible();
    await expect(summary.getByText('Suspended', { exact: true })).toBeVisible();
    await expect(summary.getByText('Unavailable to customers', { exact: true })).toBeVisible();
    await expect(summary.getByText("Your scheduled business hours do not override MYOON's suspension.")).toBeVisible();
    await expect(summary.getByText(/^(Open now|Available to customers|Accepting orders)$/i)).toHaveCount(0);
    await expect(page.getByTestId('add-closure-btn')).toHaveCount(0);

    await page.clock.setFixedTime(new Date('2026-11-10T16:30:00Z'));
    await page.goto(route);
    await expect(summary.getByText('Outside opening hours', { exact: true })).toBeVisible();
    await expect(summary.getByText('Unavailable to customers', { exact: true })).toBeVisible();
    await expect(summary.getByText('Suspended', { exact: true })).toBeVisible();
  });

  test('date exceptions can be removed with a keyboard-accessible confirmation', async ({ page }) => {
    await page.clock.setFixedTime(new Date('2026-11-10T06:30:00Z'));
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${BASE}/availability`);
    const remove = page.getByRole('button', { name: 'Remove closure on 2026-11-15' });
    await remove.click();
    const dialog = page.getByRole('alertdialog', { name: 'Remove date exception?' });
    await expect(dialog.getByRole('button', { name: 'Cancel' })).toBeFocused();
    await page.keyboard.press('Escape');
    await expect(remove).toBeFocused();
    await remove.click();
    await dialog.getByRole('button', { name: 'Remove exception' }).click();
    await expect(page.getByText('Diwali Festival Holiday')).toHaveCount(0);
    await expect(page.getByText('Exception removed in this preview.')).toBeVisible();
  });

  test('save and discard remain reachable above the bottom navigation', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(BASE);
    await page.getByLabel('Store name').fill('Indigo sample edit');
    const save = page.getByTestId('save-profile-btn');
    await save.scrollIntoViewIfNeeded();
    await expect(save).toBeEnabled();
    const bottom = page.locator('.mobile-nav');
    if (await bottom.isVisible()) {
      const saveBox = await save.boundingBox();
      const bottomBox = await bottom.boundingBox();
      expect(saveBox && bottomBox && saveBox.y + saveBox.height <= bottomBox.y).toBe(true);
    }
    await expectNoHorizontalOverflow(page);
    await page.getByRole('button', { name: 'Discard changes' }).click();
    await expect(page.getByLabel('Store name')).toHaveValue('Indigo Loom Studio');
    await expect(save).toBeDisabled();
  });
});
