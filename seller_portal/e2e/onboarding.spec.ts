import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFixturePreview } from './helpers';

// Stage S1B-4B-2 seller onboarding, fixture mode. After the first load, navigation stays
// in-app: fixture applications live in memory and a reload would discard them.

const heading = (page: Page, name: string) => page.getByRole('heading', { level: 2, name });

async function next(page: Page, expected: string) {
  await page.getByRole('button', { name: 'Next' }).click();
  await expect(heading(page, expected)).toBeFocused();
  await expectNoHorizontalOverflow(page);
}

test.describe('seller onboarding (fixture mode)', () => {
  test('a new applicant completes the wizard with the keyboard and submits', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await expect(page).toHaveURL(/\/apply$/);
    await expect(heading(page, 'Your boutique')).toBeVisible();
    await expectNoHorizontalOverflow(page);

    // Enter in a field submits the step form: the empty step is refused with a focused summary.
    await page.getByLabel('Boutique name').fill('Fixture Keyboard Boutique');
    await page.getByLabel('Boutique name').press('Enter');
    await expect(page.getByRole('alert')).toBeFocused();
    await expect(page.getByRole('alert')).toContainText('Fix 3 things before continuing');

    await page.getByLabel('Speciality').fill('Linen essentials');
    await page.getByLabel('Womenswear').focus();
    await page.keyboard.press('Space');
    await expect(page.getByLabel('Womenswear')).toBeChecked();
    await page.getByLabel('About your boutique').fill('Everyday linen shirts and dresses, cut and finished in our studio.');
    await next(page, 'Contact and address');

    await page.getByLabel('Contact person').fill('Fixture Newcomer');
    await page.getByLabel('Contact email').fill('newcomer@fixture.invalid');
    await page.getByLabel('Contact phone').fill('+10000000004');
    await page.getByLabel('Shop or building and street').fill('4 Sample Street');
    await page.getByLabel('City').fill('Chennai');
    await page.getByLabel('State', { exact: true }).selectOption({ label: 'Tamil Nadu' });
    await page.getByLabel('PIN code').fill('600004');
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByText(/^Draft saved at/)).toBeVisible();
    await next(page, 'Business and tax');

    await page.getByLabel('Legal business name').fill('Fixture Keyboard Boutique');
    await page.getByLabel('Type of business').selectOption({ label: 'Sole proprietorship' });
    await page.getByLabel('Registered (regular GST)').check();
    await page.getByLabel(/^GSTIN/).fill('33abcde1234f1z7');
    await next(page, 'Logo and cover');
    await next(page, 'Review and submit');

    await expect(page.getByText('33ABCDE1234F1Z7')).toBeVisible();
    await expect(page.getByText('Not verified').first()).toBeVisible();
    await page.getByLabel(/I confirm these details are correct/).check();
    await page.getByRole('button', { name: 'Submit application' }).click();
    await expect(page).toHaveURL(/\/apply\/status$/);
    await expect(page.getByText('Application submitted. The MYOON team will review it.')).toBeVisible();
    await expect(page.getByText('Under review', { exact: true }).first()).toBeVisible();
    await expectNoHorizontalOverflow(page);
  });

  test('an applicant with a saved draft resumes where they stopped', async ({ page }) => {
    await enterAs(page, /Applicant with a saved draft/);
    await expect(page).toHaveURL(/\/apply\/status$/);
    await page.getByRole('link', { name: 'Continue application' }).click();
    await expect(heading(page, 'Contact and address')).toBeVisible();
    await expect(page.getByLabel('Contact email')).toHaveValue('draft.applicant@fixture.invalid');
    await page.getByRole('button', { name: /Your boutique/ }).click();
    await expect(page.getByLabel('Boutique name')).toHaveValue('Thread and Loom Atelier');
  });

  test('changes requested: fix links open the right step with the reviewer’s note', async ({ page }) => {
    await enterAs(page, /Applicant asked for changes/);
    await expect(page.getByText(/Two details need correcting/).first()).toBeVisible();
    await page.getByRole('link', { name: 'Fix legal business name' }).click();
    await expect(heading(page, 'Business and tax')).toBeVisible();
    await expect(page.getByRole('list', { name: 'Corrections asked for on this step' })).toContainText('Use the legal name exactly');
    await expectNoHorizontalOverflow(page);
  });

  test('a pending applicant cannot edit, and can withdraw', async ({ page }) => {
    await enterAs(page, /Applicant awaiting review/);
    await page.getByRole('button', { name: 'Withdraw application' }).click();
    const dialog = page.getByRole('dialog', { name: 'Withdraw this application?' });
    await dialog.getByLabel(/Reason/).fill('Opening later');
    await dialog.getByRole('button', { name: 'Withdraw application' }).click();
    await expect(dialog).toHaveCount(0);
    await expect(page.locator('.badge', { hasText: 'Withdrawn' })).toBeVisible();
    await expect(page.getByRole('link', { name: 'Start a new application' })).toBeVisible();
  });

  test('a rejected applicant sees the reason and may start again', async ({ page }) => {
    await enterAs(page, /Applicant not approved/);
    await expect(page.getByText(/outside the launch area/).first()).toBeVisible();
    await page.getByRole('link', { name: 'Start a new application' }).click();
    await expect(heading(page, 'Your boutique')).toBeVisible();
    await expect(page.getByLabel('Boutique name')).toHaveValue('');
  });

  test('the approved owner lands in the new store, whose store status is separate', async ({ page }) => {
    await enterAs(page, /Newly approved boutique owner/);
    await expect(page).toHaveURL(/\/s\/devfx-kalam-craft-house$/);
    await page.goto('/apply/status');
    await expect(page.locator('.badge', { hasText: 'Application approved' })).toBeVisible();
    await expect(page.getByText('Awaiting approval')).toBeVisible();
    await page.getByRole('link', { name: 'Open Kalam Craft House' }).click();
    await expect(page).toHaveURL(/\/s\/devfx-kalam-craft-house$/);
  });

  test('an existing multi-store owner is not offered an application', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await expect(page).toHaveURL(/\/select-store$/);
    await page.goto('/apply');
    await expect(page.getByText(/This account already manages stores on MYOON/)).toBeVisible();
    await expect(page.getByRole('button', { name: 'Save draft' })).toHaveCount(0);
  });

  test('one account’s draft never appears for the next account', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.getByLabel('Boutique name').fill('Private Draft Boutique');
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByText(/^Draft saved at/)).toBeVisible();
    await page.getByRole('button', { name: 'Sign out' }).click();
    await expect(page).toHaveURL(/\/sign-in/);
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant awaiting review/ }).click();
    await expect(page.getByRole('heading', { name: 'Fixture Weaves' })).toBeVisible();
    await expect(page.getByText('Private Draft Boutique')).toHaveCount(0);
  });

  test('loading errors offer a retry', async ({ page }) => {
    await enterAs(page, /Applicant with a saved draft/);
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByRole('button', { name: 'Try again' }).first()).toBeVisible();
    await page.getByLabel('Data state').selectOption('ready');
    await expect(page.getByRole('heading', { name: 'Thread and Loom Atelier' })).toBeVisible();
  });
});

test.describe('S1B-4B-2 remediation edge cases', () => {
  test('H1: a rejected applicant reapplies from step 1 to submission without saving in between', async ({ page }) => {
    await enterAs(page, /Applicant not approved/);
    await page.getByRole('link', { name: 'Start a new application' }).click();
    await expect(heading(page, 'Your boutique')).toBeVisible();
    await page.getByLabel('Boutique name').fill('Second Chance Boutique');
    await page.getByLabel('Speciality').fill('Linen essentials');
    await page.getByLabel('Womenswear').check();
    await page.getByLabel('About your boutique').fill('Everyday linen shirts and dresses, cut and finished in our studio.');
    await next(page, 'Contact and address');
    await expect(page).toHaveURL(/new=1/);
    await page.getByRole('button', { name: 'Back' }).click();
    await expect(page.getByLabel('Boutique name')).toHaveValue('Second Chance Boutique');
    await page.getByRole('button', { name: /Contact and address/ }).click();
    await page.getByLabel('Contact person').fill('Fixture Rejected Applicant');
    await page.getByLabel('Contact email').fill('rejected.applicant@fixture.invalid');
    await page.getByLabel('Contact phone').fill('+10000000008');
    await page.getByLabel('Shop or building and street').fill('8 Sample Street');
    await page.getByLabel('City').fill('Chennai');
    await page.getByLabel('State', { exact: true }).selectOption({ label: 'Tamil Nadu' });
    await page.getByLabel('PIN code').fill('600008');
    await next(page, 'Business and tax');
    await page.getByLabel('Legal business name').fill('Second Chance Boutique');
    await page.getByLabel('Type of business').selectOption({ label: 'Sole proprietorship' });
    await page.getByLabel('Not registered for GST').check();
    await next(page, 'Logo and cover');
    await next(page, 'Review and submit');
    await page.getByLabel(/I confirm these details are correct/).check();
    await page.getByRole('button', { name: 'Submit application' }).click();
    await expect(page).toHaveURL(/\/apply\/status$/);
    await expect(page.getByRole('heading', { name: 'Second Chance Boutique' })).toBeVisible();
    await expect(page.locator('.badge', { hasText: 'Under review' })).toBeVisible();
  });

  test('H2 and L1: switching to "not registered" clears the GSTIN; a wrong check digit is refused', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.getByRole('button', { name: /Business and tax/ }).click();
    await page.getByLabel('Registered (regular GST)').check();
    await page.getByLabel(/^GSTIN/).fill('33ABCDE1234F1Z5');
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByRole('alert')).toContainText('does not match its check digit');
    await page.getByLabel('Legal business name').fill('Fixture Newcomer Boutique');
    await page.getByLabel('Type of business').selectOption({ label: 'Sole proprietorship' });
    await page.getByLabel('Not registered for GST').check();
    await expect(page.getByLabel(/^GSTIN/)).toHaveCount(0);
    await next(page, 'Logo and cover');
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByText(/^Draft saved at/)).toBeVisible();
  });

  test('M2: the full address length is shown and an over-long address is refused', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.getByRole('button', { name: /Contact and address/ }).click();
    await page.getByLabel('Shop or building and street').fill('a'.repeat(180));
    await page.getByLabel(/Area or landmark/).fill('b'.repeat(70));
    await expect(page.getByText(/Full store address: 252 of 240 characters/)).toBeVisible();
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByRole('alert')).toContainText('The full address is 252 characters');
    await expectNoHorizontalOverflow(page);
  });

  test('M3: keyboard users reach the failing field from the summary, with its error still shown', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.getByRole('button', { name: /Review and submit/ }).click();
    await page.getByRole('button', { name: 'Submit application' }).click();
    const summary = page.getByRole('alert');
    await expect(summary).toBeFocused();
    await page.keyboard.press('Tab');
    await expect(summary.getByRole('button', { name: /^Boutique name:/ })).toBeFocused();
    await page.keyboard.press('Enter');
    await expect(heading(page, 'Your boutique')).toBeVisible();
    const name = page.getByLabel('Boutique name');
    await expect(name).toBeFocused();
    await expect(name).toHaveAttribute('aria-invalid', 'true');
    await expect(page.locator('.field__error', { hasText: 'Enter your boutique name.' })).toBeVisible();
    await page.keyboard.type('Keyboard Boutique');
    await expect(name).not.toHaveAttribute('aria-invalid', 'true');
  });
});
