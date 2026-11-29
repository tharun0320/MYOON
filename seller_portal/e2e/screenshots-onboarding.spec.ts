import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { enterAs, openFixturePreview } from './helpers';

// S1B-4B-2 review screenshots, written to MYOON/docs/screenshots/s1b4b2.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 's1b4b2');

function shooter(page: Page, testInfo: TestInfo) {
  return async (name: string) => {
    fs.mkdirSync(OUT_DIR, { recursive: true });
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
  };
}

const heading = (page: Page, name: string) => page.getByRole('heading', { level: 2, name });

test.describe('S1B-4B-2 review screenshots', () => {
  test('new applicant wizard', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /New account, no application/);
    await expect(heading(page, 'Your boutique')).toBeVisible();
    await shot('01-wizard-boutique');
    await page.getByRole('button', { name: 'Next' }).click();
    await expect(page.getByRole('alert')).toBeVisible();
    await shot('02-wizard-errors');
    await page.getByLabel('Boutique name').fill('Fixture Newcomer Boutique');
    await page.getByLabel('Speciality').fill('Linen essentials');
    await page.getByLabel('Womenswear').check();
    await page.getByLabel('About your boutique').fill('Everyday linen shirts and dresses, cut and finished in our studio.');
    await page.getByRole('button', { name: 'Next' }).click();
    await expect(heading(page, 'Contact and address')).toBeVisible();
    await shot('03-wizard-contact');
    await page.getByRole('button', { name: /Business and tax/ }).click();
    await expect(heading(page, 'Business and tax')).toBeVisible();
    await shot('04-wizard-business');
    await page.getByRole('button', { name: /Logo and cover/ }).click();
    await page.getByLabel('Teal').first().check();
    await shot('05-wizard-branding');
    await page.getByRole('button', { name: /Review and submit/ }).click();
    await expect(heading(page, 'Review and submit')).toBeVisible();
    await shot('06-wizard-review');
  });

  test('application states', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Applicant with a saved draft/);
    await expect(page.getByRole('link', { name: 'Continue application' })).toBeVisible();
    await shot('07-status-draft');
    await page.getByRole('link', { name: 'Continue application' }).click();
    await expect(heading(page, 'Contact and address')).toBeVisible();
    await shot('08-wizard-resumed-draft');

    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant awaiting review/ }).click();
    await expect(page.getByRole('button', { name: 'Withdraw application' })).toBeVisible();
    await shot('09-status-under-review');

    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant asked for changes/ }).click();
    await expect(page.getByText(/Two details need correcting/).first()).toBeVisible();
    await shot('10-status-changes-requested');
    await page.getByRole('link', { name: 'Fix legal business name' }).click();
    await expect(page.getByRole('list', { name: 'Corrections asked for on this step' })).toBeVisible();
    await shot('11-wizard-corrections');

    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant not approved/ }).click();
    await expect(page.getByText(/outside the launch area/).first()).toBeVisible();
    await shot('12-status-rejected');

    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Newly approved boutique owner/ }).click();
    await page.goto('/apply/status');
    await expect(page.getByRole('link', { name: 'Open Kalam Craft House' })).toBeVisible();
    await shot('13-status-approved-with-store');

    await page.goto('/sign-in');
    await page.goto('/apply');
    await expect(page.getByText(/already manages a store/)).toBeVisible();
    await shot('14-existing-seller-notice');
  });
});
