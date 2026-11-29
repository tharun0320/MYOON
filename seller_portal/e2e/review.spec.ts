import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow } from './helpers';

// Screen 6 of seller onboarding (/onboarding/review), fixture mode. Synthetic values only.
const ACCOUNT = '000000123456';

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

async function newcomer(page: Page) {
  await enterAs(page, /New account, no application/);
  await page.waitForURL(/\/apply/);
}

test.describe('agreement and review, Screen 6 (fixture mode)', () => {
  test('with nothing saved: truthful gaps, Edit links, no submission', async ({ page }) => {
    await newcomer(page);
    await page.goto('/onboarding/review');
    await expect(page.getByRole('heading', { level: 1, name: 'Review your application' })).toBeVisible();
    await expect(page.getByText('Step 6 of 7')).toBeVisible();
    await expect(page.getByText(/Some details are missing/)).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'empty review');

    const submit = page.getByRole('button', { name: 'Submit application' });
    await expect(submit).toBeDisabled();
    await expect(page.getByText('Submission opens once the seller agreement and fees are published.')).toBeVisible();
    // force: dispatch the click anyway; a disabled button must ignore it.
    await submit.click({ force: true });
    await expect(page.getByRole('alert')).toHaveCount(0);
    await expect(page).toHaveURL(/\/onboarding\/review$/);

    await page.getByRole('link', { name: 'Edit location and hours' }).click();
    await expect(page).toHaveURL(/\/onboarding\/location$/);
  });

  test('from Screen 5 save: masked summary, keyboard confirmation, still nothing sent, Back keeps details', async ({ page }) => {
    await newcomer(page);
    await page.goto('/onboarding/location');
    await page.getByRole('textbox', { name: 'Address line 1' }).fill('12, Sample Street');
    await page.getByRole('textbox', { name: 'PIN code' }).fill('600001');
    await page.getByRole('textbox', { name: 'City / Town' }).fill('Chennai');
    await page.getByRole('combobox', { name: 'State', exact: true }).selectOption({ label: 'Tamil Nadu' });
    await page.getByLabel('Monday opening time').fill('18:00');
    await page.getByLabel('Monday closing time').fill('02:00');
    await page.getByRole('button', { name: /Copy Monday/ }).click();
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page).toHaveURL(/\/onboarding\/bank$/);
    await page.getByRole('textbox', { name: 'Account holder name' }).fill('Sample Threads Private Limited');
    await page.getByLabel('Bank account number', { exact: true }).fill(ACCOUNT);
    await page.getByLabel('Confirm bank account number', { exact: true }).fill(ACCOUNT);
    await page.getByRole('textbox', { name: 'IFSC code' }).fill('ZZZZ0000001');
    await page.getByRole('button', { name: 'Save and continue' }).click();
    await expect(page).toHaveURL(/\/onboarding\/review$/);

    const bank = page.getByRole('region', { name: 'Bank and payouts' });
    await expect(bank).toContainText('•••• 3456');
    await expect(page.getByRole('region', { name: 'Location and hours' })).toContainText('18:00–02:00 (next day)');
    await expect(page.locator('body')).not.toContainText(ACCOUNT);
    await expectNoHorizontalOverflow(page);

    const checkbox = page.getByRole('checkbox', { name: 'I confirm that the information I provided is accurate.' });
    await checkbox.focus();
    await page.keyboard.press('Space');
    await expect(checkbox).toBeChecked();
    // Keyboard skips the disabled Submit and reaches Back; nothing is sent.
    await page.keyboard.press('Enter');
    await page.keyboard.press('Tab');
    await expect(page.getByRole('button', { name: 'Submit application' })).toBeDisabled();
    await expect(page.getByRole('link', { name: 'Back' })).toBeFocused();
    await expect(page).toHaveURL(/\/onboarding\/review$/);
    await expect(page.getByText(/Nothing has been sent/)).toHaveCount(0);
    await audit(page, 'filled review');

    expect(page.url()).not.toContain(ACCOUNT);
    const storage = await page.evaluate(() =>
      [window.sessionStorage, window.localStorage].flatMap((store) => Array.from({ length: store.length }, (_, i) => store.getItem(store.key(i) ?? '') ?? '')).join(' '),
    );
    expect(storage).not.toContain(ACCOUNT);

    await page.getByRole('link', { name: 'Back' }).click();
    await expect(page).toHaveURL(/\/onboarding\/bank$/);
    await expect(page.getByRole('textbox', { name: 'Account holder name' })).toHaveValue('Sample Threads Private Limited');
  });
});
