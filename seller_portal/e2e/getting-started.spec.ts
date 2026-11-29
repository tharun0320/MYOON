import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

// Screen 7 of seller onboarding (/onboarding/status), fixture mode. Each status comes from a
// seeded synthetic persona; nothing here changes an application.

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

const STATES = [
  { persona: /New account, no application/, heading: 'Your application is not submitted yet', progress: 'Application status' },
  { persona: /Applicant with a saved draft/, heading: 'Your application is not submitted yet', progress: 'Application status' },
  { persona: /Applicant awaiting review/, heading: 'Your application is under review', progress: 'Step 7 of 7' },
  { persona: /Applicant asked for changes/, heading: 'Your application needs some updates', progress: 'Step 7 of 7' },
  { persona: /Applicant not approved/, heading: 'Your application was not approved', progress: 'Step 7 of 7' },
  { persona: /Newly approved boutique owner/, heading: 'Your seller application has been approved', progress: 'Step 7 of 7' },
] as const;

test.describe('getting started, Screen 7 (fixture mode)', () => {
  for (const state of STATES) {
    test(`${state.heading} (${state.persona.source})`, async ({ page }) => {
      await enterAs(page, state.persona);
      await page.goto('/onboarding/status');
      await expect(page.getByRole('heading', { level: 1, name: 'Your seller application' })).toBeVisible();
      await expect(page.getByRole('heading', { level: 2, name: state.heading })).toBeVisible();
      await expect(page.getByText(state.progress, { exact: true })).toBeVisible();
      await expectNoHorizontalOverflow(page);
      await audit(page, state.heading);
    });
  }

  test('draft: keyboard reaches Review application, which opens Screen 6 with Submit still disabled', async ({ page }) => {
    await enterAs(page, /Applicant with a saved draft/);
    await page.goto('/onboarding/status');
    const review = page.getByRole('link', { name: 'Review application' });
    await review.focus();
    await expect(review).toBeFocused();
    await page.keyboard.press('Enter');
    await expect(page).toHaveURL(/\/onboarding\/review$/);
    await expect(page.getByRole('button', { name: 'Submit application' })).toBeDisabled();
  });

  test('approved: Go to seller dashboard opens the store through its own guard', async ({ page }) => {
    await enterAs(page, /Newly approved boutique owner/);
    await page.goto('/onboarding/status');
    await page.getByRole('link', { name: 'Go to seller dashboard' }).click();
    await expect(page).toHaveURL(/\/s\/devfx-kalam-craft-house$/);
  });

  test('Copy application ID puts the exact ID on the clipboard and says so', async ({ page, context }) => {
    await context.grantPermissions(['clipboard-read', 'clipboard-write']);
    await enterAs(page, /Applicant awaiting review/);
    await page.goto('/onboarding/status');
    const id = (await page.locator('.gs-id__value').innerText()).trim();
    expect(id).toMatch(/^[0-9a-f-]{36}$/);
    await page.getByRole('button', { name: 'Copy application ID' }).click();
    await expect(page.getByRole('status').filter({ hasText: 'Copied' })).toBeVisible();
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(id);
    await page.evaluate(() => navigator.clipboard.writeText(''));
  });

  test('approved: each store row is one keyboard-reachable link to its store page', async ({ page }) => {
    await enterAs(page, /Newly approved boutique owner/);
    await page.goto('/onboarding/status');
    const row = page.getByRole('link', { name: 'Review your store hours' });
    await row.focus();
    await expect(row).toBeFocused();
    await page.keyboard.press('Enter');
    await expect(page).toHaveURL(/\/s\/devfx-kalam-craft-house\/store\/hours$/);
  });

  test('a seller without a store gets no dashboard link, and a direct store URL is refused', async ({ page }) => {
    await enterAs(page, /Applicant awaiting review/);
    await page.goto('/onboarding/status');
    await expect(page.getByRole('heading', { level: 2, name: 'Your application is under review' })).toBeVisible();
    await expect(page.getByRole('link', { name: /dashboard/i })).toHaveCount(0);
    await page.goto('/s/devfx-kalam-craft-house');
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
  });
});
