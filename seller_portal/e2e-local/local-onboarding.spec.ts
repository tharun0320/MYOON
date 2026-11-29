import AxeBuilder from '@axe-core/playwright';
import { execFileSync } from 'node:child_process';
import { expect, test, type Page } from '@playwright/test';

// Step 03B: a real seller (+91 90000 00111, fixed local code) walks Screens 2-7 against the LOCAL
// stack on the non-GST path (PAN encrypted by the Edge Function). Synthetic data only.
const SELLER = { mobile: '9000000111', code: '500111', id: '0b000000-0000-4000-8000-000000000111' };
const shots = process.env.SHOTS_DIR;
const sql = (q: string) => execFileSync('docker', ['exec', 'supabase_db_myoon-seller-auth-local', 'psql', '-U', 'postgres', '-tAc', q], { encoding: 'utf8' }).trim();

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  expect(results.violations.map((v) => v.id), `${label} accessibility violations`).toEqual([]);
}
const save = (page: Page) => page.getByRole('button', { name: 'Save and continue' }).click();

test.describe.configure({ mode: 'serial' });

test.beforeAll(() => {
  sql(`delete from public.seller_applications where applicant_user_id = '${SELLER.id}'`);
  sql(`delete from seller_private.applicant_tax_identity where user_id = '${SELLER.id}'`);
  sql(`delete from seller_private.application_requests where user_id = '${SELLER.id}'`);
});

test('registered seller without GST completes Screens 2-7 and submits; nothing opens a store', async ({ page }) => {
  const storesBefore = sql('select (select count(*) from public.stores) || \'/\' || (select count(*) from public.store_staff)');
  await page.waitForTimeout(61_000); // the number may be in its 60 s phone-code cooldown from an earlier run
  await page.goto('/sign-in');
  await page.getByLabel('Mobile number').fill(SELLER.mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await page.getByLabel('6-digit code').fill(SELLER.code);
  await page.getByRole('button', { name: 'Verify and sign in' }).click();

  // Screen 2: no GST, so PAN details (synthetic) go to the encryption function.
  await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();
  await page.getByRole('radio', { name: /No, my business is not GST-registered/ }).check();
  await page.getByRole('textbox', { name: 'Name as per PAN' }).fill('Test Owner');
  await page.getByRole('textbox', { name: 'PAN', exact: true }).fill('ABCZE1234F');
  await page.getByRole('textbox', { name: 'GST Enrolment ID' }).fill('TEST0000000001');
  // Step 03D: the eligibility declaration (provisional local wording) must be ticked.
  await save(page);
  await expect(page.getByText('Confirm the declaration to continue without a GSTIN.')).toBeVisible();
  await page.getByRole('checkbox', { name: /I confirm my business is not required to register for GST/ }).check();
  await audit(page, 'screen 2');
  if (shots) await page.screenshot({ path: `${shots}/01-business-no-gst.png`, fullPage: true });
  await save(page);

  // Screen 3: photos stay unavailable (deferred); categories go into the same application save.
  await expect(page.getByRole('heading', { level: 1, name: 'Set up your store' })).toBeVisible();
  await expect(page.getByText('Photo uploads are not available yet. You can add them once they are.').first()).toBeVisible();
  await page.getByRole('textbox', { name: 'Store name' }).fill('Synthetic Threads');
  await page.getByRole('textbox', { name: 'Store owner name' }).fill('Test Owner');
  await page.getByRole('combobox', { name: 'Business type' }).selectOption('sole_proprietorship');
  await page.getByRole('checkbox', { name: 'Footwear' }).check();
  await audit(page, 'screen 3');
  await save(page);

  // Screen 4
  await expect(page.getByRole('heading', { level: 1, name: 'Where is your store located?' })).toBeVisible();
  await page.getByRole('textbox', { name: 'Address line 1' }).fill('1 Test Street');
  await page.getByRole('textbox', { name: 'Landmark' }).fill('Near Test Park');
  await page.getByRole('textbox', { name: 'PIN code' }).fill('600001');
  await page.getByRole('textbox', { name: 'City / Town' }).fill('Chennai');
  await page.getByRole('combobox', { name: 'State', exact: true }).selectOption({ label: 'Tamil Nadu' });
  await page.getByLabel('Monday opening time').fill('09:00');
  await page.getByLabel('Monday closing time').fill('21:00');
  await page.getByRole('button', { name: /Copy Monday/ }).click();
  await page.getByRole('switch', { name: 'Open on Sunday' }).press('Space');
  await audit(page, 'screen 4');
  await save(page);

  // Screen 5: bank details are not collected now.
  await expect(page.getByRole('heading', { level: 1, name: 'Set up your payout account' })).toBeVisible();
  await expect(page.getByText('Bank details will be collected after your business is approved. Nothing is saved on this screen.')).toBeVisible();
  for (const label of ['Account holder name', 'Bank account number', 'Confirm bank account number', 'IFSC code']) await expect(page.getByRole('textbox', { name: label, exact: true })).toBeDisabled();
  await audit(page, 'screen 5');
  if (shots) await page.screenshot({ path: `${shots}/02-bank-after-approval.png`, fullPage: true });
  await page.getByRole('button', { name: 'Continue' }).click();

  // Screen 6: everything saved comes back from the server; PAN masked; agreement must be accepted.
  await expect(page.getByRole('heading', { level: 1, name: 'Review your application' })).toBeVisible();
  await expect(page.getByText('••••••234F')).toBeVisible();
  await expect(page.getByText('TEST0000000001')).toBeVisible(); // Step 03D: Enrolment ID row on Screen 6
  await expect(page.getByText('+919000000111')).toBeVisible();
  await expect(page.getByText('seller.111@boutique.example')).toBeVisible();
  await expect(page.getByText('Details missing')).toHaveCount(0);
  await expect(page.getByText('Temporary test agreement')).toBeVisible();
  const submit = page.getByRole('button', { name: 'Submit application' });
  await expect(submit).toBeDisabled();
  await page.getByLabel('I confirm that the information I provided is accurate.').check();
  await expect(submit).toBeDisabled();
  await page.getByLabel('I have read and accept the seller agreement (version LOCAL-DRAFT-0).').check();
  await expect(submit).toBeEnabled();
  await audit(page, 'screen 6');
  if (shots) await page.screenshot({ path: `${shots}/03-review-agreement.png`, fullPage: true });

  // Progress survives closing the website: a fresh page load still has every answer.
  await page.reload();
  await expect(page.getByText('Synthetic Threads')).toBeVisible();
  await expect(page.getByText('Near Test Park')).toBeVisible();
  await page.getByLabel('I confirm that the information I provided is accurate.').check();
  await page.getByLabel('I have read and accept the seller agreement (version LOCAL-DRAFT-0).').check();
  await page.getByRole('button', { name: 'Submit application' }).click();

  // Screen 7
  await expect(page).toHaveURL(/\/onboarding\/status/);
  await expect(page.getByText('Your application is under review')).toBeVisible();
  // Step 03D: the stale "submission isn't available yet" line is gone once an agreement exists.
  await expect(page.getByText(/Submission isn.t available yet/)).toHaveCount(0);
  await audit(page, 'screen 7');
  if (shots) await page.screenshot({ path: `${shots}/04-status-under-review.png`, fullPage: true });

  // Server-side truth: submitted with the agreement, PAN only encrypted, and no store or membership.
  expect(sql(`select status || ':' || agreement_version from public.seller_applications where applicant_user_id = '${SELLER.id}'`)).toBe('submitted:LOCAL-DRAFT-0');
  expect(sql(`select (row_to_json(t)::text like '%ABCZE1234F%')::text from seller_private.applicant_tax_identity t where user_id = '${SELLER.id}'`)).toBe('false');
  expect(sql('select (select count(*) from public.stores) || \'/\' || (select count(*) from public.store_staff)')).toBe(storesBefore);
  expect(await page.evaluate(() => JSON.stringify(localStorage) + JSON.stringify(sessionStorage))).not.toContain('ABCZE1234F');

  // Signing in again lands on the status screen, and store pages stay closed.
  await page.goto('/');
  await expect(page).toHaveURL(/\/onboarding\/status/);
  await page.goto('/s/local-test-store-a');
  await expect(page.getByText('This store is not available to your account')).toBeVisible();
});

test('a GST-registered seller completes the same screens without any PAN step', async ({ page }) => {
  sql(`delete from public.seller_applications where applicant_user_id = '${SELLER.id}'`);
  sql(`delete from seller_private.applicant_tax_identity where user_id = '${SELLER.id}'`);
  sql(`delete from seller_private.application_requests where user_id = '${SELLER.id}'`);
  await page.waitForTimeout(61_000); // phone-code cooldown from the previous test
  await page.goto('/sign-in');
  await page.getByLabel('Mobile number').fill(SELLER.mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await page.getByLabel('6-digit code').fill(SELLER.code);
  await page.getByRole('button', { name: 'Verify and sign in' }).click();

  await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();
  await page.getByRole('radio', { name: /Yes, my business is GST-registered/ }).check();
  // Synthetic GSTIN (6th character Z, valid check digit): Tamil Nadu state code 33.
  await page.getByRole('textbox', { name: 'GSTIN' }).fill('33ABCZE1234F1ZY');
  await expect(page.getByText('GSTIN format is correct')).toBeVisible();
  await page.getByRole('textbox', { name: 'Legal business name' }).fill('Synthetic Threads LLP');
  if (shots) await page.screenshot({ path: `${shots}/05-business-gst.png`, fullPage: true });
  await save(page);
  await page.getByRole('textbox', { name: 'Store name' }).fill('Synthetic Threads');
  await page.getByRole('textbox', { name: 'Store owner name' }).fill('Test Owner');
  await page.getByRole('combobox', { name: 'Business type' }).selectOption('llp');
  await page.getByRole('checkbox', { name: 'Accessories' }).check();
  await save(page);
  await page.getByRole('textbox', { name: 'Address line 1' }).fill('1 Test Street');
  await page.getByRole('textbox', { name: 'PIN code' }).fill('600001');
  await page.getByRole('textbox', { name: 'City / Town' }).fill('Chennai');
  await page.getByRole('combobox', { name: 'State', exact: true }).selectOption({ label: 'Tamil Nadu' });
  await page.getByLabel('Monday opening time').fill('10:00');
  await page.getByLabel('Monday closing time').fill('20:00');
  await page.getByRole('button', { name: /Copy Monday/ }).click();
  await save(page);
  await expect(page.getByRole('heading', { level: 1, name: 'Set up your payout account' })).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/02-bank-after-approval.png`, fullPage: true });
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page.getByText('Details missing')).toHaveCount(0);
  await page.getByLabel('I confirm that the information I provided is accurate.').check();
  await page.getByLabel('I have read and accept the seller agreement (version LOCAL-DRAFT-0).').check();
  await page.getByRole('button', { name: 'Submit application' }).click();
  await expect(page.getByText('Your application is under review')).toBeVisible();
  expect(sql(`select status || ':' || gstin || ':' || (select count(*) from seller_private.applicant_tax_identity t where t.user_id = '${SELLER.id}') from public.seller_applications where applicant_user_id = '${SELLER.id}'`)).toBe('submitted:33ABCZE1234F1ZY:0');
});

// Step 03D: rejection, reapplication and withdrawal, on the same seller (history kept throughout).
test('a rejected seller starts a new application, withdraws it after confirming, and can start again', async ({ page }) => {
  const rejectedId = sql(`select id from public.seller_applications where applicant_user_id = '${SELLER.id}' and status = 'submitted'`);
  expect(rejectedId).not.toBe('');
  // Simulated reviewer (database owner, TEST ONLY): there is no admin panel yet.
  sql(`update public.seller_applications set status = 'rejected', decided_at = now(), feedback_decision = 'rejected', feedback_message = 'Outside the launch area for now.', feedback_field_issues = '[]'::jsonb where id = '${rejectedId}'`);
  sql(`insert into public.seller_application_events (application_id, from_status, to_status, actor, note) values ('${rejectedId}', 'submitted', 'rejected', 'myoon_reviewer', 'Simulated reviewer (test)')`);
  await page.waitForTimeout(61_000); // phone-code cooldown from the previous test
  await page.goto('/sign-in');
  await page.getByLabel('Mobile number').fill(SELLER.mobile);
  await page.getByRole('button', { name: 'Send code' }).click();
  await page.getByLabel('6-digit code').fill(SELLER.code);
  await page.getByRole('button', { name: 'Verify and sign in' }).click();

  await expect(page).toHaveURL(/\/onboarding\/status/);
  await expect(page.getByText('Your application was not approved')).toBeVisible();
  await expect(page.getByText('Outside the launch area for now.')).toBeVisible();
  await expect(page.getByRole('button', { name: 'Withdraw application' })).toHaveCount(0);
  await audit(page, 'screen 7 rejected');
  if (shots) await page.screenshot({ path: `${shots}/06-status-rejected-start-new.png`, fullPage: true });
  await page.getByRole('link', { name: 'Start a new application' }).click();

  // A fresh Screen 2, not the locked card.
  await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();
  await expect(page.getByText(/can no longer be changed here/)).toHaveCount(0);
  await expect(page.getByRole('radio', { name: /Yes, my business is GST-registered/ })).not.toBeChecked();
  await page.getByRole('radio', { name: /Yes, my business is GST-registered/ }).check();
  await page.getByRole('textbox', { name: 'GSTIN' }).fill('33ABCZE1234F1ZY');
  await page.getByRole('textbox', { name: 'Legal business name' }).fill('Synthetic Threads Again LLP');
  await save(page);
  await expect(page.getByRole('heading', { level: 1, name: 'Set up your store' })).toBeVisible();
  await expect(page.getByRole('textbox', { name: 'Store name' })).toHaveValue('');

  await page.goto('/onboarding/status');
  await expect(page.getByText('Your application is not submitted yet')).toBeVisible();
  await page.getByRole('button', { name: 'Withdraw application' }).click();
  const dialog = page.getByRole('dialog', { name: 'Withdraw this application?' });
  await expect(dialog).toBeVisible();
  await audit(page, 'withdraw dialog');
  if (shots) await page.screenshot({ path: `${shots}/07-withdraw-confirm.png`, fullPage: true });
  await dialog.getByRole('button', { name: 'Keep application' }).click();
  await expect(dialog).toHaveCount(0);
  expect(sql(`select string_agg(status, ',' order by created_at) from public.seller_applications where applicant_user_id = '${SELLER.id}'`)).toBe('rejected,draft');

  await page.getByRole('button', { name: 'Withdraw application' }).click();
  await dialog.getByRole('button', { name: 'Withdraw application' }).click();
  await expect(page.getByText('You withdrew your application')).toBeVisible();
  if (shots) await page.screenshot({ path: `${shots}/08-status-withdrawn.png`, fullPage: true });
  await page.getByRole('link', { name: 'Start a new application' }).click();
  await expect(page.getByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeVisible();

  // History is kept: both earlier applications and every status change are still there.
  expect(sql(`select string_agg(status, ',' order by created_at) from public.seller_applications where applicant_user_id = '${SELLER.id}'`)).toBe('rejected,withdrawn');
  expect(Number(sql(`select count(*) from public.seller_application_events e join public.seller_applications a on a.id = e.application_id where a.applicant_user_id = '${SELLER.id}'`))).toBeGreaterThanOrEqual(5);
});
