import { expect, test } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, storeNav, expectOverview } from './helpers';

test.describe('seller portal navigation (fixture mode, no Supabase configuration)', () => {
  test('stays on its own origin and never calls Supabase', async ({ page, baseURL }) => {
    const foreign: string[] = [];
    page.on('request', (request) => {
      const url = request.url();
      if (!url.startsWith(baseURL ?? 'http://localhost:4174') && !url.startsWith('data:')) foreign.push(url);
    });
    await enterAs(page, /Owner of several stores/);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expectOverview(page, 'Indigo Loom Studio');
    expect(foreign).toEqual([]);
  });

  test('sign-in shows the fixture notice and a disabled real form', async ({ page }) => {
    await page.goto('/sign-in');
    await expect(page.getByTestId('fixture-banner')).toBeVisible();
    await expect(page.getByLabel('Mobile number')).toBeDisabled();
    await expectNoHorizontalOverflow(page);
  });

  test('owner moves through every store section and signs out', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await expect(page).toHaveURL(/\/select-store$/);
    await expectNoHorizontalOverflow(page);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expect(page).toHaveURL(/\/s\/devfx-indigo-loom$/);
    await expect(page.getByRole('list', { name: 'Orders by fulfilment step' })).toBeVisible();
    await expectNoHorizontalOverflow(page);

    const sections: [string, string, RegExp][] = [
      ['Orders', 'Orders', /\/orders$/],
      ['Products', 'Products', /\/products$/],
      ['Inventory', 'Inventory', /\/inventory$/],
    ];
    for (const [link, heading, url] of sections) {
      await storeNav(page).getByRole('link', { name: link, exact: true }).click();
      await expect(page).toHaveURL(url);
      await expect(page.getByRole('heading', { level: 1, name: heading })).toBeVisible();
      await expectNoHorizontalOverflow(page);
    }

    // Store settings and Team sit under "More" on phones.
    for (const [link, url] of [
      ['Store settings', /\/store$/],
      ['Team', /\/team$/],
    ] as const) {
      const more = storeNav(page).getByRole('button', { name: 'More' });
      if (await more.isVisible()) await more.click();
      await page.getByRole('link', { name: link, exact: true }).first().click();
      await expect(page).toHaveURL(url);
      await expectNoHorizontalOverflow(page);
    }

    await storeNav(page).getByRole('link', { name: 'Overview', exact: true }).click();
    await expectOverview(page, 'Indigo Loom Studio');

    const more = storeNav(page).getByRole('button', { name: 'More' });
    if (await more.isVisible()) await more.click();
    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await expect(page).toHaveURL(/\/sign-in$/);
    await page.goto('/s/devfx-indigo-loom');
    await expect(page.getByText('Sign in to open the seller portal')).toBeVisible();
  });

  test('store switcher moves between stores', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await expectOverview(page, 'Kora Threads');
    await expect(page.getByText('Closed today for stock-taking')).toBeVisible();
  });

  test('staff cannot open team management and sees no revenue', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await expect(page).toHaveURL(/\/s\/devfx-indigo-loom$/);
    await expect(page.getByText('Sales figures are visible to owners and managers')).toBeVisible();
    await page.goto('/s/devfx-indigo-loom/team');
    await expect(page.getByText('Your role cannot open team management')).toBeVisible();
    await page.goto('/s/devfx-kora-threads');
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
  });

  test('applicant lands on application status', async ({ page }) => {
    await enterAs(page, /Applicant awaiting review/);
    await expect(page).toHaveURL(/\/apply\/status$/);
    await expect(page.getByText('Under review').first()).toBeVisible(); // badge and history (S1B-4B-2)
    await expectNoHorizontalOverflow(page);
  });

  test('data-state switch drives loading, empty and error states', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await expectOverview(page, 'Indigo Loom Studio');
    await page.getByLabel('Data state').selectOption('empty');
    await expect(page.getByText('No orders in the last 7 days')).toBeVisible();
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByText('Could not reach MYOON')).toBeVisible();
    await page.getByLabel('Data state').selectOption('ready');
    await expectOverview(page, 'Indigo Loom Studio');
  });
});
