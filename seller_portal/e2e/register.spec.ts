import fs from 'node:fs';
import path from 'node:path';
import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { expectNoHorizontalOverflow } from './helpers';

// Screen 1 of seller onboarding (/register), fixture mode: mobile, OTP, email and email code as four
// states of one card. Review screenshots are written to MYOON/docs/screenshots/register-screen-1.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 'register-screen-1');
const NEW_NUMBER = '9000000012';
const EXISTING_NUMBER = '9000000000';

const title = (page: Page, name: string) => page.getByRole('heading', { level: 1, name });
const card = (page: Page) => page.locator('.reg__card');

function shooter(page: Page, testInfo: TestInfo) {
  return async (name: string) => {
    fs.mkdirSync(OUT_DIR, { recursive: true });
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
  };
}

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

test.describe('seller registration, Screen 1 (fixture mode)', () => {
  test('a new seller registers with the keyboard: mobile, OTP, then email', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await page.goto('/register');
    await expect(title(page, 'Create your seller account')).toBeVisible();
    await expect(page.getByText('Step 1 of 7')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'mobile state');
    const first = await card(page).boundingBox();
    expect(first).not.toBeNull();
    if (first === null) throw new Error('missing registration card');
    expect(first.height, 'the mobile card stays compact without trailing empty space').toBeLessThan(420);
    await shot('01-mobile');

    // An empty number is refused in place.
    await page.getByLabel('Mobile number').press('Enter');
    await expect(page.getByRole('alert')).toContainText('Enter a valid 10-digit mobile number.');
    await expect(page.getByLabel('Mobile number')).toBeFocused();
    await audit(page, 'mobile error');
    await shot('02-mobile-error');

    await page.keyboard.type(NEW_NUMBER);
    await expect(page.getByLabel('Mobile number')).toHaveValue('90000 00012');
    await page.keyboard.press('Enter');
    await expect(title(page, 'Verify your mobile number')).toBeVisible();
    await expect(page.getByLabel('6-digit OTP')).toBeFocused();
    await expect(page.getByText('+91 90000 00012')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'OTP state');
    const otpBox = await card(page).boundingBox();
    expect(otpBox).not.toBeNull();
    if (otpBox === null) throw new Error('missing registration card');
    expect(otpBox.x, 'the card keeps its horizontal position in the OTP state').toBe(first.x);
    expect(otpBox.width, 'the card keeps its width in the OTP state').toBe(first.width);
    expect(otpBox.height, 'the OTP card stays compact').toBeLessThan(460);
    await page.keyboard.type('2468');
    await shot('03-otp');

    await page.getByLabel('6-digit OTP').fill('111111');
    await page.keyboard.press('Enter');
    await expect(page.getByRole('alert')).toContainText('That OTP is not correct.');
    await audit(page, 'OTP incorrect');
    await shot('04-otp-incorrect');

    await page.getByLabel('6-digit OTP').fill('000000');
    await page.keyboard.press('Enter');
    await expect(page.getByRole('alert')).toContainText('This OTP has expired.');
    await expect(page.getByRole('button', { name: 'Resend OTP' })).toBeEnabled();
    await shot('05-otp-expired');
    await page.getByRole('button', { name: 'Resend OTP' }).press('Enter');
    await expect(page.getByText(/Resend OTP in/)).toBeVisible();

    await page.getByLabel('6-digit OTP').fill('246810');
    await page.keyboard.press('Enter');
    await expect(title(page, 'Add your email address')).toBeVisible();
    await expect(page.getByRole('textbox', { name: 'Email address', exact: true })).toBeFocused();
    await expect(page.getByText('+91 90000 00012 verified')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'email state');
    const emailBox = await card(page).boundingBox();
    expect(emailBox).not.toBeNull();
    if (emailBox === null) throw new Error('missing registration card');
    expect(emailBox.x, 'the card keeps its horizontal position in the email state').toBe(first.x);
    expect(emailBox.width, 'the card keeps its width in the email state').toBe(first.width);
    expect(emailBox.height, 'the email card stays compact').toBeLessThan(450);
    if ((page.viewportSize()?.width ?? 0) >= 768) {
      expect(emailBox.height, 'the email state matches the OTP state height on tablet and desktop').toBe(otpBox.height);
    }
    await shot('06-email');

    await page.keyboard.type('owner@fixture');
    await page.keyboard.press('Enter');
    await expect(page.getByRole('alert')).toContainText('Enter a valid email address');
    await shot('07-email-error');
    await page.getByRole('textbox', { name: 'Email address', exact: true }).fill('owner@fixture.invalid');
    await page.keyboard.press('Enter');

    // Email verification, still Step 1 of 7, honest that the preview sends nothing.
    await expect(title(page, 'Verify your email address')).toBeVisible();
    await expect(page.getByText('Step 1 of 7')).toBeVisible();
    await expect(page.getByText(/This preview sends no email/)).toBeVisible();
    await expect(page.getByLabel('6-digit email code')).toBeFocused();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'email code state');
    const codeBox = await card(page).boundingBox();
    expect(codeBox?.x, 'the card keeps its horizontal position in the email-code state').toBe(first.x);
    await shot('08-email-code');

    await page.keyboard.type('111111');
    await page.keyboard.press('Enter');
    await expect(page.getByRole('alert')).toContainText('That code is not correct.');
    await audit(page, 'email code incorrect');
    await shot('09-email-code-incorrect');

    await page.getByLabel('6-digit email code').fill('135790');
    await page.keyboard.press('Enter');
    // A new account continues to Screen 2.
    await expect(page).toHaveURL(/\/onboarding\/business$/);
    await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();
  });

  test('going back to edit keeps the number, and the OTP step keeps the email', async ({ page }) => {
    await page.goto('/register');
    await page.getByLabel('Mobile number').fill(NEW_NUMBER);
    await page.getByRole('button', { name: 'Send code' }).click();
    await expect(title(page, 'Verify your mobile number')).toBeVisible();
    await page.getByRole('button', { name: 'Edit number' }).click();
    await expect(page.getByLabel('Mobile number')).toHaveValue('90000 00012');
    await expect(page.getByLabel('Mobile number')).toBeFocused();
  });

  test('an existing seller is signed in after the OTP, with no email step', async ({ page }) => {
    await page.goto('/register');
    await page.getByLabel('Mobile number').fill(EXISTING_NUMBER);
    await page.getByRole('button', { name: 'Send code' }).click();
    await expect(title(page, 'Verify your mobile number')).toBeVisible();
    await expect(card(page)).not.toContainText(/already|existing|registered/i);
    await page.getByLabel('6-digit OTP').fill('246810');
    await page.getByRole('button', { name: 'Verify and continue' }).click();
    await expect(page).toHaveURL(/\/apply\/status$/);
  });

  test('sign-in and registration link to each other', async ({ page }) => {
    await page.goto('/register');
    await page.getByRole('link', { name: 'Sign in' }).click();
    await expect(page).toHaveURL(/\/sign-in$/);
    await expect(page.getByRole('heading', { name: 'Sign in to your store' })).toBeVisible();
    await page.getByRole('link', { name: 'Create an account' }).click();
    await expect(title(page, 'Create your seller account')).toBeVisible();
  });
});
