import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

// Screen 4 of seller onboarding (/onboarding/location), fixture mode.
const URL = '/onboarding/location';

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

async function toScreen4(page: Page) {
  await enterAs(page, /New account, no application/);
  await page.waitForURL(/\/apply/);
  await page.goto('/onboarding/store');
  await page.getByRole('textbox', { name: 'Store name' }).fill('Sample Threads');
  await page.getByRole('textbox', { name: 'Store owner name' }).fill('Sample Owner');
  await page.getByRole('combobox', { name: 'Business type' }).selectOption('other');
  await page.getByRole('checkbox', { name: 'Footwear' }).check();
  await page.getByRole('button', { name: 'Save and continue' }).click();
  await expect(page).toHaveURL(new RegExp(`${URL}$`));
  await expect(page.getByRole('heading', { level: 1, name: 'Where is your store located?' })).toBeVisible();
}

test.describe('location and hours, Screen 4 (fixture mode)', () => {
  test('from Screen 3: address, a week with an overnight close, then on to Screen 5', async ({ page }) => {
    await toScreen4(page);
    await expect(page.getByText('Step 4 of 7')).toBeVisible();
    // No customer pickup option: the location section is followed directly by the hours.
    await expect(page.getByRole('heading', { level: 2 })).toHaveText(['Store address', 'Store location', 'Business hours']);
    await expect(page.getByText(/pickup/i)).toHaveCount(0);
    await expect(page.getByText('Map selection isn’t available yet. Your store address will be used during application review.')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Confirm location' })).toHaveCount(0);
    // The rail stays beside the top of the card even after scrolling to the bottom of this long form.
    await page.evaluate(() => {
      window.scrollTo(0, document.documentElement.scrollHeight);
    });
    if ((page.viewportSize()?.width ?? 0) >= 1024) {
      const tops = await page.evaluate(() => [document.querySelector('.bt-rail'), document.querySelector('.bt-card')].map((el) => Math.round((el?.getBoundingClientRect().top ?? 0) + window.scrollY)));
      expect(tops[0], 'rail top equals card top').toBe(tops[1]);
    }
    await page.evaluate(() => {
      window.scrollTo(0, 0);
    });
    await expectNoHorizontalOverflow(page);
    await audit(page, 'empty');

    await page.getByRole('textbox', { name: 'PIN code' }).fill('6001');
    await page.getByRole('button', { name: 'Save and continue' }).press('Enter');
    await expect(page.getByText('Enter a 6-digit PIN code.')).toBeVisible();
    await expect(page.getByText(/Add opening and closing times/)).toHaveCount(1);
    await expect(page.getByRole('textbox', { name: 'Address line 1' })).toBeFocused();
    await audit(page, 'errors');

    await page.keyboard.type('12, Sample Street');
    await page.getByRole('textbox', { name: 'PIN code' }).fill('600001');
    await page.getByRole('textbox', { name: 'City / Town' }).fill('Chennai');
    await page.getByRole('combobox', { name: 'State', exact: true }).selectOption({ label: 'Tamil Nadu' });

    await page.getByLabel('Monday opening time').fill('09:00');
    await page.getByLabel('Monday closing time').fill('21:00');
    await page.getByRole('button', { name: /Copy Monday/ }).click();
    await expect(page.getByLabel('Saturday closing time')).toHaveValue('21:00');
    await page.getByRole('switch', { name: 'Open on Sunday' }).press('Space');
    await expect(page.getByRole('switch', { name: 'Open on Sunday' })).not.toBeChecked();
    await page.getByLabel('Friday closing time').fill('01:00');
    await expect(page.getByText('Closes next day')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'filled');

    await page.getByRole('button', { name: 'Save and continue' }).click();
    // Screen 4 continues to Screen 5.
    await expect(page).toHaveURL(/\/onboarding\/bank$/);
  });

  test('Back returns to Screen 3 with its answers kept', async ({ page }) => {
    await toScreen4(page);
    await page.getByRole('link', { name: 'Back' }).click();
    await expect(page).toHaveURL(/\/onboarding\/store$/);
    await expect(page.getByRole('textbox', { name: 'Store name' })).toHaveValue('Sample Threads');
  });
});
