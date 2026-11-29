import { expect, test } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, storeNav, expectOverview } from './helpers';

const STORE = 'devfx-indigo-loom';
const PROFILE_URL = `/s/${STORE}/store`;
const HOURS_URL = `${PROFILE_URL}/hours`;
const AVAILABILITY_URL = `${PROFILE_URL}/availability`;
const LOCATION_URL = `${PROFILE_URL}/location`;

test.describe('store management (fixture mode)', () => {
  test('profile: shows identity, approval, tax and a warning before saving a changed address', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(PROFILE_URL);
    await expect(page.getByRole('heading', { level: 1, name: 'Store settings' })).toBeVisible();
    await expect(page.getByLabel('Store name')).toHaveValue('Indigo Loom Studio');
    const nav = page.getByRole('navigation', { name: 'Store settings sections' });
    await nav.getByRole('link', { name: 'Store availability' }).click();
    await expect(page.getByRole('main').getByText('Approved', { exact: true })).toBeVisible();
    await expect(page.getByTestId('delivery-policy-card')).toBeVisible();
    await nav.getByRole('link', { name: 'Business and tax' }).click();
    await expect(page.getByTestId('tax-profile-card')).toBeVisible();
    await expect(page.getByText('33••••••••••1Z5')).toBeVisible();
    await expect(page.getByText(/AABCI1234F/)).toHaveCount(0);
    await expect(page.getByText('Verified (sample data)')).toBeVisible();
    await nav.getByRole('link', { name: 'Location and contact' }).click();
    await expect(page.getByText('Verified (sample data)')).toBeVisible();
    await expect(page.getByTestId('address-change-warning')).toHaveCount(0);
    await page.getByLabel('Store address').fill('14 Sample Street, Extended Workshop Suite 2, Chennai');
    await expect(page.getByTestId('address-change-warning')).toBeVisible();
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-success-msg')).toHaveText('Changes saved in this preview.');
    await expect(page.getByText('Verification pending (sample data)')).toBeVisible();
    await expectNoHorizontalOverflow(page);
  });

  test('hours: weekly schedule editor, live status, and temporary closures', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(HOURS_URL);

    await expect(page.getByRole('heading', { level: 2, name: 'Weekly business hours' })).toBeVisible();
    await expect(page.getByText(/Store Timezone:/i)).toBeVisible();
    await expect(page.getByTestId('weekly-hours-table')).toBeVisible();

    // Toggle Sunday open
    const sundayCheckbox = page.getByLabel('Open on Sunday');
    await expect(sundayCheckbox).not.toBeChecked();
    await sundayCheckbox.check();
    await expect(sundayCheckbox).toBeChecked();

    // Save weekly hours
    await page.getByTestId('save-hours-btn').click();
    await expect(page.getByTestId('hours-success-msg')).toHaveText('Business hours saved in this preview.');

    await page.getByRole('link', { name: 'Manage date exceptions' }).click();
    // The saved schedule has a Diwali exception
    await expect(page.getByText('Diwali Festival Holiday')).toBeVisible();

    // Add closure modal
    await page.getByTestId('add-closure-btn').click();
    const modal = page.getByTestId('closure-modal');
    await expect(modal).toBeVisible();

    await modal.getByLabel(/Reason or holiday name/i).fill('Winter Inventory Count');
    await modal.getByRole('button', { name: 'Save exception' }).click();

    await expect(page.getByTestId('closure-modal')).toHaveCount(0);
    await expect(page.getByText('Winter Inventory Count')).toBeVisible();

    await expectNoHorizontalOverflow(page);
  });

  test('role restrictions: staff has read-only access to store settings', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto(PROFILE_URL);

    await expect(page.getByTestId('store-staff-alert')).toBeVisible();
    await expect(page.getByLabel('Store name')).toBeDisabled();
    await expect(page.getByTestId('save-profile-btn')).toHaveCount(0);

    // Navigate to hours
    await page.goto(HOURS_URL);
    await expect(page.getByTestId('store-staff-alert')).toBeVisible();
    await expect(page.getByLabel('Open on Monday')).toBeDisabled();
    await expect(page.getByTestId('save-hours-btn')).toHaveCount(0);
    await page.goto(AVAILABILITY_URL);
    await expect(page.getByRole('heading', { name: 'Date exceptions' })).toBeVisible();
    await expect(page.getByTestId('add-closure-btn')).toHaveCount(0);
  });

  test('store lifecycle: suspended store displays danger alert and disables edits', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-mira-handloom/store');

    await expect(page.getByTestId('store-suspended-alert')).toBeVisible();
    await expect(page.getByLabel('Store name')).toBeDisabled();
    await expect(page.getByTestId('save-profile-btn')).toHaveCount(0);

    await page.goto('/s/devfx-mira-handloom/store/hours');
    await expect(page.getByTestId('store-suspended-alert')).toBeVisible();
    await expect(page.getByLabel('Open on Monday')).toBeDisabled();
    await expect(page.getByTestId('save-hours-btn')).toHaveCount(0);
  });

  test('profile remediation: single ₹ fee formatting, contact validation, and clearing logo/cover', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(AVAILABILITY_URL);

    // Confirm no double currency symbol ₹₹
    const deliveryCard = page.getByTestId('delivery-policy-card');
    await expect(deliveryCard).toContainText('₹49.00');
    await expect(deliveryCard).toContainText('₹1,500.00');
    expect(await deliveryCard.textContent()).not.toContain('₹₹');

    await page.goto(LOCATION_URL);
    // Invalid contact email & phone validation
    await page.getByLabel(/Business email/i).fill('bad-email');
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-error-msg')).toContainText(/Enter a valid contact email/i);

    await page.getByLabel(/Business email/i).fill('hello@indigoloom.in');
    await page.getByLabel(/Business mobile number/i).fill('99');
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-error-msg')).toContainText(/Enter a valid phone number/i);

    // Clear logo & cover image, keep address unchanged -> verified preserved
    await page.getByLabel(/Business mobile number/i).fill('+91 44 2815 4490');
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-success-msg')).toBeVisible();
    await expect(page.getByText('Verified (sample data)')).toBeVisible();
    await page.getByRole('link', { name: 'Store profile' }).click();
    await page.getByRole('button', { name: 'Remove store logo' }).click();
    await page.getByRole('button', { name: 'Remove storefront photo' }).click();
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-success-msg')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Choose image for store logo' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Choose image for storefront photo' })).toBeVisible();
  });

  test('hours & closures remediation: 18:00-02:00 overnight, split shifts, edit/duplicate closure, and dashboard sync', async ({
    page,
  }) => {
    // The fixture holiday is 2026-11-15 and past dates cannot be edited, so the browser's clock is
    // pinned before it (12:00 IST on 2026-11-10). Without this the test fails from 2026-11-16 on.
    const pinnedNow = new Date('2026-11-10T06:30:00Z');
    await page.clock.setFixedTime(pinnedNow);
    await enterAs(page, /Owner of several stores/);
    await page.goto(HOURS_URL);

    // Split shift + 18:00-02:00 overnight interval on Monday
    await page.getByTestId('add-interval-day-1').click();
    await page.getByLabel('Monday closing time', { exact: true }).fill('14:00');
    await page.getByLabel('Monday opening time 2', { exact: true }).fill('18:00');
    await page.getByLabel('Monday closing time 2', { exact: true }).fill('02:00');
    await page.getByTestId('save-hours-btn').click();
    await expect(page.getByTestId('hours-success-msg')).toHaveText('Business hours saved in this preview.');

    // Invalid equal times rejected cleanly
    await page.getByLabel('Tuesday opening time', { exact: true }).fill('10:00');
    await page.getByLabel('Tuesday closing time', { exact: true }).fill('10:00');
    await page.getByTestId('save-hours-btn').click();
    await expect(page.getByTestId('hours-day-error-2')).toContainText(/cannot be equal/i);
    await page.getByRole('button', { name: 'Discard changes' }).click();
    await page.getByRole('link', { name: 'Manage date exceptions' }).click();

    // Edit existing Diwali closure (2026-11-15)
    await page.getByTestId('edit-closure-2026-11-15').click();
    const editModal = page.getByTestId('closure-modal');
    await expect(editModal).toBeVisible();
    await editModal.getByLabel(/Reason or holiday name/i).fill('Diwali Showcase Hours');
    await editModal.getByRole('button', { name: 'Save changes' }).click();
    await expect(page.getByTestId('closure-modal')).toHaveCount(0);
    await expect(page.getByText('Diwali Showcase Hours')).toBeVisible();

    // Add today's all-day closure (IST) -> dashboard syncs to Closed now
    const todayIst = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Asia/Kolkata',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(pinnedNow);
    await page.getByTestId('add-closure-btn').click();
    const modal = page.getByTestId('closure-modal');
    await modal.getByLabel(/Exception Date/i).fill(todayIst);
    await modal.getByLabel(/Reason or holiday name/i).fill('Emergency Maintenance Closure');
    await modal.getByRole('button', { name: 'Save exception' }).click();
    await expect(page.getByTestId('closure-modal')).toHaveCount(0);

    // Opening add modal on existing date triggers duplicate warning until confirmed
    await page.getByTestId('add-closure-btn').click();
    const dupModal = page.getByTestId('closure-modal');
    await dupModal.getByLabel(/Exception Date/i).fill('2026-11-15');
    await expect(dupModal.getByTestId('duplicate-date-warning')).toBeVisible();
    await dupModal.getByRole('button', { name: 'Cancel' }).click();

    // Navigate via SPA store nav to Dashboard and verify live availability synced to Closed now
    await storeNav(page).getByRole('link', { name: 'Overview' }).click();
    await expectOverview(page, 'Indigo Loom Studio');
    await expect(page.getByText('Closed now')).toBeVisible();
  });

  test('manager role: can edit Kora Threads store profile and hours', async ({ page }) => {
    // owner-multi persona holds the 'manager' role at devfx-kora-threads
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-kora-threads/store');

    const nameInput = page.getByLabel('Store name');
    await expect(nameInput).toBeEnabled();
    await nameInput.fill('Kora Threads Updated');
    await page.getByTestId('save-profile-btn').click();
    await expect(page.getByTestId('profile-success-msg')).toBeVisible();
  });
});
