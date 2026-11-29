import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { expectNoHorizontalOverflow, openFixturePreview } from './helpers';

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

test.describe('Phase 13B returning seller sign-in (/sign-in)', () => {
  test('matches /register visual language, omits onboarding progress, and navigates cleanly', async ({ page }) => {
    await page.goto('/register');
    await expect(page.getByRole('heading', { level: 1, name: 'Create your seller account' })).toBeVisible();
    const regMetrics = await page.evaluate(() => {
      const header = document.querySelector('.reg-header')?.getBoundingClientRect();
      const card = document.querySelector('.reg__card')?.getBoundingClientRect();
      const reg = document.querySelector('.reg');
      const bg = reg === null ? '' : getComputedStyle(reg).backgroundColor;
      return {
        bg,
        headerHeight: header?.height ?? 0,
        cardX: card?.x ?? 0,
        cardWidth: card?.width ?? 0,
      };
    });

    await page.getByRole('link', { name: 'Sign in' }).click();
    await expect(page).toHaveURL(/\/sign-in$/);
    await expect(page.getByRole('heading', { level: 1, name: 'Sign in to your store' })).toBeVisible();
    await expect(page.getByText('Welcome back, seller.')).toBeVisible();
    await expect(page.getByText(/Step 1 of 7/)).toHaveCount(0);

    const signinMetrics = await page.evaluate(() => {
      const header = document.querySelector('.reg-header')?.getBoundingClientRect();
      const card = document.querySelector('.reg__card')?.getBoundingClientRect();
      const reg = document.querySelector('.reg');
      const bg = reg === null ? '' : getComputedStyle(reg).backgroundColor;
      return {
        bg,
        headerHeight: header?.height ?? 0,
        cardX: card?.x ?? 0,
        cardWidth: card?.width ?? 0,
      };
    });

    expect(signinMetrics.bg).toBe(regMetrics.bg);
    expect(Math.abs(signinMetrics.headerHeight - regMetrics.headerHeight)).toBeLessThanOrEqual(2);
    expect(Math.abs(signinMetrics.cardX - regMetrics.cardX)).toBeLessThanOrEqual(2);
    expect(Math.abs(signinMetrics.cardWidth - regMetrics.cardWidth)).toBeLessThanOrEqual(2);

    // Header "Create an account" is the sole registration link and remains visible/tappable.
    const createLinks = page.getByRole('link', { name: /create/i });
    await expect(createLinks).toHaveCount(1);
    const headerLinkBox = await createLinks.first().boundingBox();
    expect(headerLinkBox?.height ?? 0).toBeGreaterThanOrEqual(40);
    await expect(page.locator('.signin-card').getByRole('link')).toHaveCount(0);

    // Phone-number prefix + input alignment and full-width button parity with /register.
    const controlLayout = await page.evaluate(() => {
      const prefix = document.querySelector('.signin-card .reg-control__prefix')?.getBoundingClientRect();
      const input = document.getElementById('signin-mobile')?.getBoundingClientRect();
      const form = document.querySelector('.signin-form')?.getBoundingClientRect();
      const btn = document.querySelector('.signin-card .reg-btn')?.getBoundingClientRect();
      return {
        prefixWidth: prefix?.width ?? 0,
        prefixRight: prefix?.right ?? 0,
        inputLeft: input?.left ?? 0,
        btnWidth: btn?.width ?? 0,
        formWidth: form?.width ?? 0,
      };
    });
    expect(controlLayout.prefixWidth).toBeGreaterThan(30);
    expect(Math.abs(controlLayout.prefixRight - controlLayout.inputLeft)).toBeLessThanOrEqual(2);
    expect(Math.abs(controlLayout.btnWidth - controlLayout.formWidth)).toBeLessThanOrEqual(2);

    // Header "Create an account" link navigates cleanly to /register.
    await createLinks.first().click();
    await expect(page).toHaveURL(/\/register$/);
    await expect(page.getByRole('heading', { level: 1, name: 'Create your seller account' })).toBeVisible();
  });

  test('separates fixture preview disclosure from the auth card, supports keyboard Escape, and passes Axe', async ({ page }, testInfo) => {
    await page.goto('/sign-in');
    await expect(page.getByRole('heading', { level: 1, name: 'Sign in to your store' })).toBeVisible();

    // Fixture controls start collapsed and stay outside the authentication card.
    const card = page.locator('.signin-card');
    await expect(card.getByRole('button', { name: /^Preview as:/ })).toHaveCount(0);
    await expect(page.locator('.signin-dev details')).not.toHaveAttribute('open', '');
    await audit(page, 'sign-in collapsed');

    // Keyboard open + Escape close returns focus to the summary.
    const summary = page.locator('.signin-dev summary');
    const summaryBox = await summary.boundingBox();
    expect(summaryBox?.height ?? 0).toBeGreaterThanOrEqual(40);
    await summary.focus();
    await page.keyboard.press('Enter');
    await expect(page.locator('.signin-dev details')).toHaveAttribute('open', '');
    await audit(page, 'sign-in fixture disclosure expanded');

    await page.keyboard.press('Escape');
    await expect(page.locator('.signin-dev details')).not.toHaveAttribute('open', '');
    await expect(summary).toBeFocused();

    // Phone view keeps logo, header registration link, card heading, mobile field, and CTA immediately visible.
    if (testInfo.project.name === 'mobile-360') {
      const topLayout = await page.evaluate(() => {
        const regLink = document.querySelector('.reg-header__signin a')?.getBoundingClientRect();
        const heading = document.getElementById('signin-title')?.getBoundingClientRect();
        const mobile = document.getElementById('signin-mobile')?.getBoundingClientRect();
        const btn = document.querySelector('.signin-card .reg-btn')?.getBoundingClientRect();
        return {
          regLinkBottom: regLink?.bottom ?? Infinity,
          headingBottom: heading?.bottom ?? Infinity,
          mobileBottom: mobile?.bottom ?? Infinity,
          btnBottom: btn?.bottom ?? Infinity,
          viewportHeight: window.innerHeight,
        };
      });
      expect(topLayout.regLinkBottom).toBeLessThanOrEqual(topLayout.viewportHeight);
      expect(topLayout.headingBottom).toBeLessThanOrEqual(topLayout.viewportHeight);
      expect(topLayout.mobileBottom).toBeLessThanOrEqual(topLayout.viewportHeight);
      expect(topLayout.btnBottom).toBeLessThanOrEqual(topLayout.viewportHeight);
    }

    // Signing in as multi-store owner via disclosure routes to /select-store and retains Manager & Suspended access.
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Owner of several stores/ }).click();
    await expect(page).toHaveURL(/\/select-store$/);
    await expect(page.getByRole('link', { name: /Kora Threads/ })).toBeVisible();
    await expect(page.getByRole('link', { name: /Mira Handloom/ })).toBeVisible();
  });

  test('passes responsive layout without overflow across all 10 viewports plus 320px reflow', async ({ page }, testInfo) => {
    const viewports: readonly [number, number][] =
      testInfo.project.name === 'desktop-1280'
        ? [
            [1920, 1080],
            [1440, 900],
            [1366, 768],
            [1280, 800],
            [1200, 800],
            [1100, 800],
          ]
        : testInfo.project.name === 'tablet-768'
          ? [
              [1024, 768],
              [768, 1024],
            ]
          : [
              [390, 844],
              [360, 800],
              [320, 720],
            ];

    for (const [width, height] of viewports) {
      await page.setViewportSize({ width, height });
      await page.goto('/sign-in');
      await expect(page.getByRole('heading', { level: 1, name: 'Sign in to your store' })).toBeVisible();
      await expectNoHorizontalOverflow(page);
    }
  });
});
