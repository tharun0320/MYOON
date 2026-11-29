import { expect, type Page } from '@playwright/test';

export async function openFixturePreview(page: Page): Promise<void> {
  const details = page.locator('.signin-dev details');
  const summary = details.locator('summary');
  await expect(summary).toBeVisible();
  if ((await details.getAttribute('open')) === null) {
    await summary.click();
  }
  await expect(details).toHaveAttribute('open', '');
}

export async function enterAs(page: Page, personaLabel: RegExp): Promise<void> {
  await page.goto('/sign-in');
  await openFixturePreview(page);
  await page.getByRole('button', { name: personaLabel }).click();
}

/** Fails if the page scrolls sideways at the current viewport. */
export async function expectNoHorizontalOverflow(page: Page): Promise<void> {
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  expect(overflow, 'page should not scroll horizontally').toBeLessThanOrEqual(0);
}

/**
 * Phones keep list filters behind a "Filters" button (Phase 13). Opens it the way a user would;
 * does nothing where the filters are already inline (768px and wider) or already open.
 */
export async function openFilters(page: Page): Promise<void> {
  // The search form renders with the filter toolbar, so its presence means the toggle state is settled.
  await expect(page.getByRole('main').getByRole('search').first()).toBeVisible();
  const toggle = page.getByRole('main').getByRole('button', { name: /^Filters/ });
  if (!(await toggle.isVisible())) return;
  if ((await toggle.getAttribute('aria-expanded')) === 'false') await toggle.click();
  await expect(toggle).toHaveAttribute('aria-expanded', 'true');
}

export function storeNav(page: Page) {
  return page.getByRole('navigation', { name: 'Store sections' });
}

/** The store overview for `store`: the shell title, and the line under it naming the store and its open state. */
export async function expectOverview(page: Page, store: string) {
  await expect(page.getByRole('heading', { level: 1, name: 'Store overview' })).toBeVisible();
  await expect(page.getByText(new RegExp(`^${store} is (open|closed) now`))).toBeVisible();
}
