import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';

// Synthetic local numbers and fixed codes (local-dev/seller-auth/supabase/config.toml). No SMS.
const OWNER = { mobile: '9000000101', code: '500101' };
const CUSTOMER = { mobile: '9000000104', code: '500104' };
const UNKNOWN = { mobile: '9000000105', code: '500105' };
const shots = process.env.SHOTS_DIR;

// Same rules as e2e/a11y.spec.ts (WCAG 2.1 A and AA).
async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  expect(results.violations.map((v) => v.id), `${label} accessibility violations`).toEqual([]);
}

async function requestCode(page: Page, mobile: string) {
  await page.goto('/sign-in');
  await page.getByLabel('Mobile number').fill(mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await expect(page.getByRole('heading', { level: 1, name: 'Sign in to your store' })).toBeVisible();
  await expect(page.getByLabel('6-digit code')).toBeFocused();
}

async function enterCode(page: Page, code: string) {
  await page.getByLabel('6-digit code').fill(code);
  await page.getByRole('button', { name: 'Verify and sign in' }).click();
}

test.describe.configure({ mode: 'serial' });

test('owner: wrong code is refused, right code lands in the owner store, survives reload, signs out', async ({ page }) => {
  await page.goto('/sign-in');
  await expect(page.getByLabel('Mobile number')).toBeEnabled();
  if (shots) await page.screenshot({ path: `${shots}/01-sign-in-mobile.png` });
  await audit(page, 'sign-in mobile step');

  await requestCode(page, OWNER.mobile);
  await expect(page.getByText('+91 ••••• •0101')).toBeVisible();
  await expect(page.getByText('Simulated verification preview. No SMS was sent.')).toBeVisible();
  await expect(page.getByText(/Resend code in \d:\d\d/)).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/02-sign-in-otp.png` });
  await audit(page, 'sign-in code step');

  await enterCode(page, '999999');
  await expect(page.getByRole('alert')).toContainText('That code is not correct or has expired.');
  if (shots) await page.screenshot({ path: `${shots}/03-sign-in-wrong-code.png` });

  await enterCode(page, OWNER.code);
  await expect(page).toHaveURL(/\/s\/local-test-store-a/);
  if (shots) await page.screenshot({ path: `${shots}/04-owner-store.png` });

  // Session restoration: a full reload keeps the seller signed in.
  await page.reload();
  await expect(page).toHaveURL(/\/s\/local-test-store-a/);
  await expect(page.getByText('Checking your session')).toHaveCount(0);

  // Cross-store isolation in the UI: another store's URL looks like a store that does not exist.
  await page.goto('/s/local-test-store-b');
  await expect(page.getByText('This store is not available to your account')).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/05-other-store-refused.png` });

  // Sign out through the app: the stored session is gone and a protected page asks to sign in.
  await page.goto('/s/local-test-store-a');
  expect(await page.evaluate(() => localStorage.getItem('myoon-seller-local-auth'))).not.toBeNull();
  await page.getByRole('button', { name: 'Sign out' }).first().click();
  await expect(page).toHaveURL(/\/sign-in/);
  expect(await page.evaluate(() => localStorage.getItem('myoon-seller-local-auth'))).toBeNull();
  await page.goto('/s/local-test-store-a');
  await expect(page.getByText('Sign in to open the seller portal')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Go to sign-in' })).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/05b-signed-out.png` });
});

test('customer: verified number without seller access is signed out and told so', async ({ page }) => {
  await requestCode(page, CUSTOMER.mobile);
  await enterCode(page, CUSTOMER.code);
  await expect(page.getByRole('alert')).toContainText('This mobile number does not have seller access.');
  await expect(page.getByLabel('Mobile number')).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem('myoon-seller-local-auth'))).toBeNull();
  if (shots) await page.screenshot({ path: `${shots}/06-customer-no-seller-access.png` });
});

test('unknown number: same OTP screen as a registered one, then the code is refused', async ({ page }) => {
  await requestCode(page, UNKNOWN.mobile);
  await expect(page.getByText('+91 ••••• •0105')).toBeVisible();
  await enterCode(page, UNKNOWN.code);
  await expect(page.getByRole('alert')).toContainText('That code is not correct or has expired.');
  expect(await page.evaluate(() => localStorage.getItem('myoon-seller-local-auth'))).toBeNull();
});
