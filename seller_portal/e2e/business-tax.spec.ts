import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

// Screen 2 of seller onboarding (/onboarding/business), fixture mode.
const URL = '/onboarding/business';

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

async function open(page: Page) {
  await enterAs(page, /New account, no application/);
  await page.waitForURL(/\/apply/);
  await page.goto(URL);
  await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();
}

test.describe('business and tax, Screen 2 (fixture mode)', () => {
  test('a GST-registered business, by keyboard: answer, GSTIN, legal name, then on to /apply', async ({ page }) => {
    await open(page);
    await expect(page.getByText('Step 2 of 7')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'question');

    await page.getByRole('button', { name: 'Save and continue' }).press('Enter');
    await expect(page.getByText('Choose whether your business has a GSTIN.')).toBeVisible();
    await expect(page.getByRole('radio', { name: /Yes, my business is GST-registered/ })).toBeFocused();
    await audit(page, 'no answer');

    await page.keyboard.press('Space');
    await expect(page.getByRole('radio', { name: /Yes, my business is GST-registered/ })).toBeChecked();
    const gstin = page.getByRole('textbox', { name: 'GSTIN' });
    await gstin.fill('33abcde1234f1z5');
    await expect(gstin).toHaveValue('33ABCDE1234F1Z5');
    await expect(page.getByText(/does not match its check digit/)).toBeVisible();
    await expect(page.getByText('GSTIN format is correct')).toHaveCount(0);
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page.getByText(/does not match its check digit/)).toBeVisible();
    await expect(gstin).toBeFocused();
    await audit(page, 'GST errors');

    await gstin.fill('33ABCDE1234F1Z7');
    await expect(page.getByText('GSTIN format is correct')).toBeVisible();
    await expect(page.getByText('MYOON will review your GST details after submission.')).toBeVisible();
    await expect(page.locator('.bt-readout')).toContainText('Tamil Nadu');
    await page.getByRole('textbox', { name: 'Legal business name' }).fill('Sample Threads Private Limited');
    await expectNoHorizontalOverflow(page);
    await audit(page, 'GST filled');
    await page.getByRole('textbox', { name: 'Legal business name' }).press('Enter');
    // Screen 2 continues to Screen 3.
    await expect(page).toHaveURL(/\/onboarding\/store$/);
  });

  test('a business without GST: a real-looking PAN is refused, a synthetic one is kept', async ({ page }) => {
    await open(page);
    await page.getByRole('radio', { name: /No, my business is not GST-registered/ }).check();
    await expect(page.getByText('Selling without a GSTIN')).toBeVisible();
    await page.getByRole('textbox', { name: 'Name as per PAN' }).fill('Sample Owner');
    const pan = page.getByRole('textbox', { name: 'PAN', exact: true });
    await pan.fill('ABCPE1234F');
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page.getByText(/accepts only synthetic test PANs/)).toBeVisible();
    await expect(pan).toBeFocused();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'PAN refused');

    await pan.fill('ABCZE1234F');
    await page.getByRole('textbox', { name: /GST Enrolment ID/ }).fill('TEST0000000001');
    await audit(page, 'PAN filled');
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page).toHaveURL(/\/onboarding\/store$/);

    // Back on Screen 2 in the same session (in-app navigation: the fixture backend lives in this
    // page's memory, and PAN details are deliberately forgotten on reload), the answer is
    // remembered and only a masked PAN is shown.
    await page.evaluate((url) => {
      window.history.pushState({}, '', url);
      window.dispatchEvent(new PopStateEvent('popstate'));
    }, URL);
    await expect(page.getByRole('radio', { name: /No, my business is not GST-registered/ })).toBeChecked();
    await expect(page.getByText('Saved: ••••••234F. Leave blank to keep it.')).toBeVisible();
    await expect(pan).toHaveValue('');
  });
});
