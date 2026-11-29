import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

// Screen 5 of seller onboarding (/onboarding/bank), fixture mode. Synthetic values only.
const ACCOUNT = '000000123456';
const IFSC = 'ZZZZ0000001';

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

async function toScreen5(page: Page) {
  await enterAs(page, /New account, no application/);
  await page.waitForURL(/\/apply/);
  await page.goto('/onboarding/location');
  await page.getByRole('textbox', { name: 'Address line 1' }).fill('12, Sample Street');
  await page.getByRole('textbox', { name: 'PIN code' }).fill('600001');
  await page.getByRole('textbox', { name: 'City / Town' }).fill('Chennai');
  await page.getByRole('combobox', { name: 'State', exact: true }).selectOption({ label: 'Tamil Nadu' });
  await page.getByLabel('Monday opening time').fill('09:00');
  await page.getByLabel('Monday closing time').fill('21:00');
  await page.getByRole('button', { name: /Copy Monday/ }).click();
  await page.getByRole('button', { name: 'Save and continue' }).click();
  await expect(page).toHaveURL(/\/onboarding\/bank$/);
  await expect(page.getByRole('heading', { level: 1, name: 'Set up your payout account' })).toBeVisible();
}

test.describe('bank and payouts, Screen 5 (fixture mode)', () => {
  test('from Screen 4, by keyboard: errors, mismatch, then synthetic details and on to Screen 6', async ({ page }) => {
    const consoleText: string[] = [];
    page.on('console', (message) => consoleText.push(message.text()));
    await toScreen5(page);
    await expect(page.getByText('Step 5 of 7')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'empty');

    await page.getByRole('button', { name: 'Save and continue' }).press('Enter');
    await expect(page.getByText('Enter the account holder name.')).toBeVisible();
    await expect(page.getByRole('textbox', { name: 'Account holder name' })).toBeFocused();
    await audit(page, 'empty errors');

    await page.keyboard.type('Sample Threads Private Limited');
    await page.getByLabel('Bank account number', { exact: true }).fill(ACCOUNT);
    await page.getByLabel('Confirm bank account number', { exact: true }).fill('000000123465');
    await page.getByRole('textbox', { name: 'IFSC code' }).fill('zzzz0000001');
    await expect(page.getByRole('textbox', { name: 'IFSC code' })).toHaveValue(IFSC);
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page.getByText('Account numbers do not match.')).toBeVisible();
    await expect(page.getByLabel('Confirm bank account number', { exact: true })).toBeFocused();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'mismatch');

    await page.getByLabel('Confirm bank account number', { exact: true }).fill(ACCOUNT);
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page).toHaveURL(/\/onboarding\/review$/);

    // The number was never written to the URL, browser storage or the console.
    expect(page.url()).not.toContain(ACCOUNT);
    const storage = await page.evaluate(() =>
      [window.sessionStorage, window.localStorage].flatMap((store) => Array.from({ length: store.length }, (_, i) => store.getItem(store.key(i) ?? '') ?? '')).join(' '),
    );
    expect(storage).not.toContain(ACCOUNT);
    expect(consoleText.some((line) => line.includes(ACCOUNT))).toBe(false);
  });

  test('numbers are concealed, Show/Hide works by keyboard, and a pasted confirmation is accepted', async ({ page, context }) => {
    await context.grantPermissions(['clipboard-read', 'clipboard-write']);
    await toScreen5(page);
    const number = page.getByLabel('Bank account number', { exact: true });
    const confirmation = page.getByLabel('Confirm bank account number', { exact: true });
    await expect(number).toHaveAttribute('type', 'password');
    await expect(confirmation).toHaveAttribute('type', 'password');

    await page.getByRole('textbox', { name: 'Account holder name' }).fill('Sample Threads Private Limited');
    await number.fill(ACCOUNT);
    // Tab from the number reaches its Show control, then the confirmation.
    await number.focus();
    await page.keyboard.press('Tab');
    await expect(page.getByRole('button', { name: 'Show bank account number' })).toBeFocused();
    await page.keyboard.press('Enter');
    await expect(number).toHaveAttribute('type', 'text');
    await expect(number).toHaveValue(ACCOUNT);
    await expect(page.getByRole('button', { name: 'Hide bank account number' })).toBeFocused();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'number shown');
    await page.keyboard.press('Space');
    await expect(number).toHaveAttribute('type', 'password');
    await expect(number).toHaveValue(ACCOUNT);
    await page.keyboard.press('Tab');
    await expect(confirmation).toBeFocused();

    await page.evaluate((value) => navigator.clipboard.writeText(value), ACCOUNT);
    await page.keyboard.press('Control+V');
    await expect(confirmation).toHaveValue(ACCOUNT);
    await page.evaluate(() => navigator.clipboard.writeText(''));
    await page.getByRole('textbox', { name: 'IFSC code' }).fill(IFSC);
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page).toHaveURL(/\/onboarding\/review$/);
  });

  test('Back returns to Screen 4 with its address kept', async ({ page }) => {
    await toScreen5(page);
    await page.getByRole('link', { name: 'Back' }).click();
    await expect(page).toHaveURL(/\/onboarding\/location$/);
    await expect(page.getByRole('textbox', { name: 'Address line 1' })).toHaveValue('12, Sample Street');
  });
});
