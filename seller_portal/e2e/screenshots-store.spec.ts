import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

const OUT = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 'store-settings');
const BASE = '/s/devfx-indigo-loom/store';
const VIEWPORTS: Record<string, readonly (readonly [number, number])[]> = {
  'desktop-1280': [[1920, 1080], [1440, 900], [1366, 768], [1280, 800], [1200, 800], [1100, 800], [1024, 768]],
  'tablet-768': [[768, 1024]],
  'mobile-360': [[390, 844], [360, 800]],
};
const SECTIONS = [
  ['', 'Store profile'],
  ['/location', 'Store location'],
  ['/hours', 'Weekly business hours'],
  ['/availability', 'Date exceptions'],
  ['/business', 'Business and tax'],
] as const;

async function prepareScreenshot(page: Page) {
  fs.mkdirSync(OUT, { recursive: true });
  await page.evaluate(() => document.fonts.ready);
  await page.evaluate(async () => {
    const images = [...document.querySelectorAll<HTMLImageElement>('.settings-media img')];
    if (images.length === 0) return;
    await Promise.race([
      Promise.allSettled(images.map((image) => image.decode())),
      new Promise((resolve) => { setTimeout(resolve, 2200); }),
    ]);
  });
}

async function shot(page: Page, name: string) {
  await prepareScreenshot(page);
  await page.screenshot({ path: path.join(OUT, `${name}.png`), animations: 'disabled' });
}

test.describe('Phase 6 visual verification', () => {
  test('all settings sections fit the requested viewports', async ({ page }, testInfo) => {
    test.setTimeout(120_000);
    await page.clock.setFixedTime(new Date('2026-11-10T06:30:00Z'));
    await enterAs(page, /Owner of several stores/);

    for (const [width, height] of VIEWPORTS[testInfo.project.name] ?? []) {
      await page.setViewportSize({ width, height });
      for (const [suffix, title] of SECTIONS) {
        await page.goto(BASE + suffix);
        await expect(page.getByRole('heading', { level: 2, name: title, exact: true })).toBeVisible();
        await expectNoHorizontalOverflow(page);
        const outside = await page.locator('.settings-panel').evaluate((panel) => {
          const bounds = panel.getBoundingClientRect();
          return [...panel.querySelectorAll('input:not([hidden]), button, textarea, .settings-nav a')]
            .map((control) => control.getBoundingClientRect())
            .filter((rect) => rect.width > 0 && (rect.left < bounds.left || rect.right > bounds.right)).length;
        });
        expect(outside, `${title} controls at ${width} pixels`).toBe(0);
        if (suffix === '' || [1440, 768, 390].includes(width)) await shot(page, `after-${width}-${suffix.slice(1) || 'profile'}`);
      }
    }
  });

  test('branding layouts, date exception dialog and address feedback', async ({ page }, { project }) => {
    await page.clock.setFixedTime(new Date('2026-11-10T06:30:00Z'));
    await enterAs(page, /Owner of several stores/);
    await page.goto(BASE);
    const branding = page.getByRole('region', { name: 'Store branding' });
    await expect(branding.getByRole('heading', { name: 'Store logo' })).toBeVisible();
    await expect(branding.getByRole('heading', { name: 'Storefront photo' })).toBeVisible();
    await prepareScreenshot(page);
    await branding.screenshot({ path: path.join(OUT, `after-${project.name}-branding.png`), animations: 'disabled' });

    await page.getByRole('link', { name: 'Location and contact' }).click();
    await page.getByLabel('Store address').fill('14 Sample Street, Suite 4B, Chennai');
    await expect(page.getByTestId('address-change-warning')).toBeVisible();
    await shot(page, `after-${project.name}-address-warning`);
    await page.getByTestId('save-profile-btn').scrollIntoViewIfNeeded();
    await shot(page, `after-${project.name}-save-actions`);
    await page.getByRole('button', { name: 'Discard changes' }).click();
    await page.getByRole('link', { name: 'Store availability' }).click();
    await page.getByTestId('add-closure-btn').click();
    await page.getByText('Special opening hours', { exact: true }).click();
    await expect(page.getByTestId('closure-modal')).toBeVisible();
    await shot(page, `after-${project.name}-date-exception`);
    await page.keyboard.press('Escape');
    await expect(page.getByTestId('add-closure-btn')).toBeFocused();
  });

  test('staff and suspended-store visuals', async ({ page }, { project }) => {
    await enterAs(page, /Counter staff/);
    await page.goto(BASE);
    await expect(page.getByTestId('store-staff-alert')).toBeVisible();
    await shot(page, `after-${project.name}-staff`);
    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-mira-handloom/store/availability');
    await expect(page.getByTestId('store-suspended-alert')).toBeVisible();
    await shot(page, `after-${project.name}-suspended`);
  });
});
