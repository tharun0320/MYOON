import path from 'node:path';
import { expect, test } from '@playwright/test';
import { enterAs, openFixturePreview, storeNav, expectOverview } from './helpers';

// Review screenshots for the owner, written to MYOON/docs/screenshots/s1a.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 's1a');

test.describe('S1A review screenshots', () => {
  test('capture key screens', async ({ page }, testInfo) => {
    const shot = async (name: string) => {
      await page.evaluate(() => document.fonts.ready);
      await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
    };

    await page.goto('/sign-in');
    await expect(page.getByRole('heading', { name: 'Sign in to your store' })).toBeVisible();
    await shot('01-sign-in');

    await openFixturePreview(page);
    await page.getByRole('button', { name: /Owner of several stores/ }).click();
    await expect(page.getByRole('heading', { name: 'Choose a store' })).toBeVisible();
    await shot('02-select-store');

    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expect(page.getByRole('list', { name: 'Orders by fulfilment step' })).toBeVisible();
    await shot('03-dashboard-owner');
    // Full-page captures paint fixed bars mid-page; also keep the first screen as a person sees it.
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-03b-dashboard-owner-first-screen.png`) });

    await storeNav(page).getByRole('link', { name: 'Orders', exact: true }).click();
    await expect(page.getByRole('heading', { level: 1, name: 'Orders' })).toBeVisible();
    await shot('04-orders-placeholder');

    await page.goto('/s/devfx-sutra-lane');
    await expectOverview(page, 'Sutra Lane');
    await shot('05-dashboard-pending-store');

    const more = storeNav(page).getByRole('button', { name: 'More' });
    if (await more.isVisible()) {
      await more.click();
      await shot('06-mobile-more-sheet');
    }
  });

  test('capture staff and edge states', async ({ page }, testInfo) => {
    const shot = async (name: string) => {
      await page.evaluate(() => document.fonts.ready);
      await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
    };
    await page.goto('/s/devfx-indigo-loom');
    await expect(page.getByText('Sign in to open the seller portal')).toBeVisible();
    await shot('07-auth-required');

    await enterAs(page, /Counter staff/);
    await expectOverview(page, 'Indigo Loom Studio');
    await shot('08-dashboard-staff');

    await page.goto('/s/devfx-indigo-loom/team');
    await expect(page.getByText('Your role cannot open team management')).toBeVisible();
    await shot('09-permission-denied');

    await page.goto('/s/devfx-indigo-loom');
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByText('Could not reach MYOON')).toBeVisible();
    await shot('10-error-state');

    await page.getByLabel('Data state').selectOption('empty');
    await expect(page.getByText('No orders in the last 7 days')).toBeVisible();
    await shot('11-empty-state');
    await page.getByLabel('Data state').selectOption('ready');
  });
});
