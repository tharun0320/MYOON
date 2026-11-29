import AxeBuilder from '@axe-core/playwright';
import { execFileSync } from 'node:child_process';
import { expect, test, type Page } from '@playwright/test';

// Step 02B: real browser registration against the LOCAL stack. Synthetic numbers and fixed phone
// codes (config.toml); the business-email code is read from the local Mailpit inbox.
const NEW_SELLER = { mobile: '9000000107', code: '500107' };
const OWNER = { mobile: '9000000101', code: '500101' };
const EMAIL = 'owner.107@boutique.example';
const MAILPIT = 'http://127.0.0.1:54324';
const shots = process.env.SHOTS_DIR;
const sql = (q: string) => execFileSync('docker', ['exec', 'supabase_db_myoon-seller-auth-local', 'psql', '-U', 'postgres', '-tAc', q], { encoding: 'utf8' }).trim();

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  expect(results.violations.map((v) => v.id), `${label} accessibility violations`).toEqual([]);
}

async function latestCode(to: string): Promise<string> {
  for (let i = 0; i < 20; i++) {
    const found = (await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`)).json()) as { messages?: { ID: string }[] };
    const id = found.messages?.[0]?.ID;
    if (id !== undefined) {
      const message = (await (await fetch(`${MAILPIT}/api/v1/message/${id}`)).json()) as { Text: string };
      const code = /\b(\d{6})\b/.exec(message.Text)?.[1];
      if (code !== undefined) return code;
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  throw new Error('no code in Mailpit');
}

test.describe.configure({ mode: 'serial' });

test.beforeAll(async () => {
  sql("delete from auth.users where phone = '919000000107'");
  await fetch(`${MAILPIT}/api/v1/messages`, { method: 'DELETE' });
});

test('new seller: phone, business email from Mailpit, reload resumes, account created, onboarding next', async ({ page }) => {
  await page.goto('/register');
  await expect(page.getByLabel('Mobile number')).toBeEnabled();
  await audit(page, 'register mobile');
  await page.getByLabel('Mobile number').fill(NEW_SELLER.mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await expect(page.getByRole('heading', { level: 1, name: 'Verify your mobile number' })).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/01-register-otp.png` });
  await audit(page, 'register otp');

  await page.getByLabel('6-digit OTP').fill('999999');
  await page.getByRole('button', { name: 'Verify and continue' }).click();
  await expect(page.getByRole('alert')).toContainText('not correct');
  await page.getByLabel('6-digit OTP').fill(NEW_SELLER.code);
  await page.getByRole('button', { name: 'Verify and continue' }).click();

  await expect(page.getByRole('heading', { level: 1, name: 'Add your email address' })).toBeVisible();
  await audit(page, 'register email');
  await page.getByRole('textbox', { name: 'Email address' }).fill(EMAIL);
  if (shots) await page.screenshot({ path: `${shots}/02-register-email.png` });
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page.getByRole('heading', { level: 1, name: 'Verify your email address' })).toBeVisible();
  await expect(page.getByText(EMAIL)).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/03-register-email-code.png` });
  await audit(page, 'register email code');

  // Interrupted: a reload resumes at the email step with the address kept (nothing discarded).
  await page.reload();
  await expect(page.getByRole('heading', { level: 1, name: 'Add your email address' })).toBeVisible();
  await expect(page.getByRole('textbox', { name: 'Email address' })).toHaveValue(EMAIL);
  await expect(page.getByText('+91 90000 00107 verified')).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/04-register-resumed.png` });
  // A new code within 60 s is refused by the server and said so.
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page.getByRole('alert')).toContainText('moment ago');

  // The first code is still valid: wait out the cooldown, ask again, use the newest one.
  await page.waitForTimeout(61_000);
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page.getByRole('heading', { level: 1, name: 'Verify your email address' })).toBeVisible();
  const code = await latestCode(EMAIL);
  await page.getByLabel('6-digit email code').fill(code === '111111' ? '222222' : '111111');
  await page.getByRole('button', { name: 'Verify and continue' }).click();
  await expect(page.getByRole('alert')).toContainText('not correct');
  if (shots) await page.screenshot({ path: `${shots}/05-register-wrong-email-code.png` });
  await page.getByLabel('6-digit email code').fill(code);
  await page.getByRole('button', { name: 'Verify and continue' }).click();

  await expect(page).toHaveURL(/\/onboarding\/business/);
  // Screen 2 is the next step; since Step 03B its backend is connected, so the real form appears.
  await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/06-onboarding-next.png` });
  expect(sql("select a.status || ':' || a.business_email from public.seller_accounts a join auth.users u on u.id = a.user_id where u.phone = '919000000107'")).toBe(`registered:${EMAIL}`);
  expect(sql("select count(*) from public.store_staff s join auth.users u on u.id = s.user_id where u.phone = '919000000107'")).toBe('0');

  // The real email, as it arrived in the local Mailpit inbox.
  if (shots) {
    await page.goto(MAILPIT);
    await page.getByText('Your MYOON business email code').first().click();
    await expect(page.getByText('is your MYOON business email verification code').first()).toBeVisible();
    await page.screenshot({ path: `${shots}/07-mailpit-email.png` });
  }
});

test('registered seller without a store signs in and continues onboarding, with no store access', async ({ page }) => {
  await page.waitForTimeout(61_000); // the number's phone-code cooldown from the previous test
  await page.goto('/sign-in');
  await page.getByLabel('Mobile number').fill(NEW_SELLER.mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await page.getByLabel('6-digit code').fill(NEW_SELLER.code);
  await page.getByRole('button', { name: 'Verify and sign in' }).click();
  await expect(page).toHaveURL(/\/onboarding\/business/);
  await page.goto('/s/local-test-store-a');
  await expect(page.getByText('This store is not available to your account')).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/08-registered-no-store-access.png` });
});

test('existing seller on /register is signed in to the existing account, nothing is created', async ({ page }) => {
  await page.waitForTimeout(61_000); // the owner number may be in its phone-code cooldown from another suite
  const accountsBefore = sql('select count(*) from public.seller_accounts');
  await page.goto('/register');
  await page.getByLabel('Mobile number').fill(OWNER.mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await page.getByLabel('6-digit OTP').fill(OWNER.code);
  await page.getByRole('button', { name: 'Verify and continue' }).click();
  await expect(page).toHaveURL(/\/s\/local-test-store-a/);
  expect(sql('select count(*) from public.seller_accounts')).toBe(accountsBefore);
});
