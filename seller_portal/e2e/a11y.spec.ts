import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, openFixturePreview } from './helpers';

/**
 * Basic automated accessibility checks (axe-core, WCAG 2.1 A and AA rules).
 * Automated rules catch a subset of problems; they do not replace a manual review.
 */
async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

test.describe('accessibility (axe, WCAG 2.1 AA rules)', () => {
  test('sign-in and store picker', async ({ page }) => {
    await page.goto('/sign-in');
    await expect(page.getByRole('heading', { name: 'Sign in to your store' })).toBeVisible();
    await audit(page, 'sign-in');
    await openFixturePreview(page);
    await audit(page, 'sign-in fixture preview open');
    await page.getByRole('button', { name: /Owner of several stores/ }).click();
    await expect(page.getByRole('heading', { name: 'Choose a store' })).toBeVisible();
    await audit(page, 'select-store');
  });

  test('dashboard and products', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    await expect(page.getByRole('list', { name: 'Orders by fulfilment step' })).toBeVisible();
    await audit(page, 'dashboard');
    await page.goto('/s/devfx-indigo-loom/products');
    await expect(page.getByText('Showing 1–10 of 24')).toBeVisible();
    await audit(page, 'product list');
    await page.goto('/s/devfx-indigo-loom/products/devfx-bandhani-stole');
    await expect(page.getByText(/Note from the MYOON review/)).toBeVisible();
    await audit(page, 'product detail');
  });

  test('product editor, including the error summary', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/products/devfx-ajrakh-wrap-skirt/edit');
    await expect(page.getByLabel('Product name')).toBeVisible();
    await audit(page, 'editor');
    await page.getByLabel('Product name').fill('');
    await page.getByRole('button', { name: 'Submit for review' }).click();
    await expect(page.getByRole('alert')).toBeVisible();
    await audit(page, 'editor with errors');
  });

  test('inventory list and stock/pricing modals (Stage S1B-2)', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/inventory');
    await expect(page.getByRole('heading', { level: 1, name: /Inventory & Pricing/i })).toBeVisible();
    await audit(page, 'inventory list');

    // Open stock modal and audit
    const adjustButtons = page.getByRole('button', { name: /Adjust stock/i });
    await adjustButtons.first().click();
    const stockDialog = page.getByRole('dialog', { name: /Update Stock/i });
    await expect(stockDialog).toBeVisible();
    await audit(page, 'stock update modal');
    await stockDialog.getByRole('button', { name: /Close/i }).click();

    // Open price modal and audit
    const priceButtons = page.getByRole('button', { name: /Edit price/i });
    await priceButtons.first().click();
    const priceDialog = page.getByRole('dialog', { name: /Edit Price/i });
    await expect(priceDialog).toBeVisible();
    await audit(page, 'price edit modal');
    await priceDialog.getByRole('button', { name: /Cancel/i }).click();
  });

  test('S1B-2 review fixes: held price, pending badge, alerts and blocked switches', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/inventory?q=Chanderi');
    await page.getByRole('button', { name: 'Edit price' }).click();
    await page.getByLabel('Selling price (₹)').fill('3897');
    await page.getByRole('button', { name: 'Review price change' }).click();
    await page.getByRole('button', { name: 'Confirm & apply' }).click();
    await expect(page.getByRole('dialog', { name: 'Price change pending review' })).toBeVisible();
    await audit(page, 'price held for review');
    await page.getByRole('button', { name: 'Done' }).click();
    await expect(page.getByText('Price change pending review')).toBeVisible();
    await audit(page, 'pending price badge');

    await page.goto('/s/devfx-indigo-loom/inventory?q=Cotton%20lounge');
    await expect(page.getByRole('switch', { name: /Cotton lounge set/ })).toBeDisabled();
    await audit(page, 'draft with blocked listing switch');

    await page.goto('/s/devfx-mira-handloom/inventory');
    await expect(page.getByText(/Store suspended:/)).toBeVisible();
    await audit(page, 'suspended store alert');

    await page.goto('/s/devfx-sutra-lane/inventory');
    await expect(page.getByRole('switch').first()).toBeVisible();
    await audit(page, 'pending store inventory');
  });

  test('S1B-3 orders: queue, request review, dialogs, handover and cancelled order', async ({ page }) => {
    const order = (seq: number) => '/s/devfx-indigo-loom/orders/00000000-0000-4000-8000-0000000a' + String(seq).padStart(4, '0');
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/orders');
    await expect(page.getByText('Showing 20 of 22 orders')).toBeVisible();
    await audit(page, 'order queue');
    await page.goto(order(6));
    await expect(page.getByRole('heading', { name: 'Cancellation request' })).toBeVisible();
    await audit(page, 'order with cancellation request');
    await page.getByRole('button', { name: 'Cancel order', exact: true }).click();
    await expect(page.getByRole('dialog', { name: 'Cancel this order' })).toBeVisible();
    await audit(page, 'cancel dialog');
    await page.keyboard.press('Escape');
    await page.goto(order(7));
    await page.getByRole('button', { name: 'Acknowledge handover' }).click();
    await page.getByRole('dialog').getByRole('button', { name: 'Acknowledge handover' }).click();
    await expect(page.getByText(/^Handover recorded/)).toBeVisible();
    await audit(page, 'handover waiting for rider');
    await page.goto(order(13));
    await expect(page.getByRole('heading', { name: 'Cancellation', exact: true })).toBeVisible();
    await audit(page, 'cancelled order');
  });

  test('read-only and restricted states', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto('/s/devfx-indigo-loom/products');
    await expect(page.getByText(/Your role can see products/)).toBeVisible();
    await audit(page, 'staff product list');
    await page.goto('/s/devfx-indigo-loom/team');
    await expect(page.getByText('Your role cannot open team management')).toBeVisible();
    await audit(page, 'permission denied');
  });

  test('S1B-4A store management: profile, hours, closures and modal', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/store');
    await expect(page.getByRole('heading', { level: 1, name: 'Store settings' })).toBeVisible();
    await audit(page, 'store profile');

    await page.goto('/s/devfx-indigo-loom/store/hours');
    await expect(page.getByRole('heading', { level: 2, name: 'Weekly business hours' })).toBeVisible();
    await audit(page, 'store hours');

    for (const [path, name] of [['location', 'Location and contact'], ['business', 'Business and tax'], ['availability', 'Store availability']] as const) {
      await page.goto(`/s/devfx-indigo-loom/store/${path}`);
      await expect(page.getByRole('link', { name, exact: true })).toHaveAttribute('aria-current', 'page');
      await expect(page.locator('.settings-section').first()).toBeVisible();
      await audit(page, name);
    }

    await page.getByTestId('add-closure-btn').click();
    await expect(page.getByTestId('closure-modal')).toBeVisible();
    await audit(page, 'store closure modal');
    await page.keyboard.press('Escape');

    await page.clock.setFixedTime(new Date('2026-11-10T06:30:00Z'));
    for (const [storeId, availability] of [
      ['devfx-mira-handloom', 'Unavailable to customers'],
      ['devfx-sutra-lane', 'Availability unconfirmed'],
    ] as const) {
      await page.goto('/s/' + storeId + '/store/availability');
      const summary = page.getByRole('region', { name: 'Store availability', exact: true });
      await expect(summary.getByText('Within opening hours', { exact: true })).toBeVisible();
      await expect(summary.getByText(availability, { exact: true })).toBeVisible();
      await audit(page, 'store availability for ' + storeId);
    }
  });

  test('S1B-4B-1 team management: list, roles matrix, invite/role/revoke modals, and read-only views', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/team');
    await expect(page.getByRole('heading', { level: 1, name: 'Team management' })).toBeVisible();
    await expect(page.getByTestId('team-members-panel')).toBeVisible();
    await expect(page.getByTestId('team-roles-panel')).toBeVisible();
    await audit(page, 'team owner view');

    await page.getByTestId('invite-member-btn').click();
    await expect(page.getByTestId('invite-member-modal')).toBeVisible();
    await audit(page, 'team invite modal');
    await page.keyboard.press('Escape');

    await page.getByRole('button', { name: 'Change role for Asha Nair' }).click();
    await expect(page.getByTestId('role-change-modal')).toBeVisible();
    await audit(page, 'team role change modal');
    await page.keyboard.press('Escape');

    await page.getByRole('button', { name: 'Revoke access for Karthik Menon' }).click();
    await expect(page.getByTestId('revoke-member-modal')).toBeVisible();
    await audit(page, 'team revoke member modal');
    await page.keyboard.press('Escape');

    await page.goto('/s/devfx-kora-threads/team');
    await expect(page.getByTestId('team-manager-readonly-alert')).toBeVisible();
    await audit(page, 'team manager read-only view');

    await page.goto('/s/devfx-mira-handloom/team');
    await expect(page.getByTestId('team-suspended-alert')).toBeVisible();
    await audit(page, 'team suspended view');
  });

  test('S1B-4B-2 onboarding: every wizard step, errors, review, status states and withdraw dialog', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await expect(page.getByRole('heading', { level: 2, name: 'Your boutique' })).toBeVisible();
    await audit(page, 'wizard: boutique');
    await page.getByRole('button', { name: 'Next' }).click();
    await expect(page.getByRole('alert')).toBeVisible();
    await audit(page, 'wizard: error summary');
    for (const [step, title] of [
      ['contact', 'Contact and address'],
      ['business', 'Business and tax'],
      ['branding', 'Logo and cover'],
      ['review', 'Review and submit'],
    ] as const) {
      await page.getByRole('button', { name: new RegExp(title) }).click();
      await expect(page.getByRole('heading', { level: 2, name: title })).toBeVisible();
      await audit(page, `wizard: ${step}`);
    }
    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant asked for changes/ }).click();
    await expect(page.getByText(/Two details need correcting/).first()).toBeVisible();
    await audit(page, 'status: changes requested');
    await page.getByRole('link', { name: 'Fix legal business name' }).click();
    await expect(page.getByRole('list', { name: 'Corrections asked for on this step' })).toBeVisible();
    await audit(page, 'wizard: corrections');
    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant awaiting review/ }).click();
    await page.getByRole('button', { name: 'Withdraw application' }).click();
    await expect(page.getByRole('dialog')).toBeVisible();
    await audit(page, 'status: withdraw dialog');
    await page.keyboard.press('Escape');
    await page.getByRole('button', { name: 'Sign out' }).click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Applicant not approved/ }).click();
    await expect(page.getByText(/outside the launch area/).first()).toBeVisible();
    await audit(page, 'status: rejected');
    await page.goto('/sign-in');
  });

  test('S1B-4B-2 remediation: error-link destination, address length and GSTIN check-digit states', async ({ page }) => {
    await enterAs(page, /New account, no application/);
    await page.getByRole('button', { name: /Review and submit/ }).click();
    await page.getByRole('button', { name: 'Submit application' }).click();
    await page.getByRole('alert').getByRole('button', { name: /^Boutique name:/ }).click();
    await expect(page.getByLabel('Boutique name')).toHaveAttribute('aria-invalid', 'true');
    await audit(page, 'field reached from the error summary');
    await page.getByRole('button', { name: /Contact and address/ }).click();
    await page.getByLabel('Shop or building and street').fill('a'.repeat(180));
    await page.getByLabel(/Area or landmark/).fill('b'.repeat(70));
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByRole('alert')).toContainText('The full address is');
    await audit(page, 'address too long');
    await page.getByLabel(/Area or landmark/).fill('');
    await page.getByRole('button', { name: /Business and tax/ }).click();
    await page.getByLabel('Registered (regular GST)').check();
    await page.getByLabel(/^GSTIN/).fill('33ABCDE1234F1Z5');
    await page.getByRole('button', { name: 'Save draft' }).click();
    await expect(page.getByRole('alert')).toContainText('check digit');
    await audit(page, 'GSTIN check digit');
  });

  test('Phase 9 payments and settlements: owner overview, breakdown dialog, settlements detail, and restricted views', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom/payments');
    await expect(page.getByRole('heading', { level: 1, name: 'Payments & settlements' })).toBeVisible();
    await expect(page.getByTestId('payout-bank-card')).toBeVisible();
    await audit(page, 'payments overview and transactions');

    await page.getByRole('button', { name: 'View breakdown' }).first().click();
    const breakdownDialog = page.getByTestId('transaction-breakdown-dialog');
    await expect(breakdownDialog).toBeVisible();
    await audit(page, 'transaction breakdown dialog');
    await page.keyboard.press('Escape');

    await page.getByRole('tab', { name: 'Settlements' }).click();
    await expect(page.getByText('STL-FX-INDIGO-OPEN')).toBeVisible();
    await audit(page, 'settlements tab');

    await page.getByRole('link', { name: 'View statement' }).first().click();
    await expect(page.getByRole('heading', { level: 1, name: 'STL-FX-INDIGO-OPEN' })).toBeVisible();
    await audit(page, 'settlement detail page');

    await page.goto('/s/devfx-mira-handloom/payments');
    await expect(page.getByTestId('payments-suspended-alert')).toBeVisible();
    await audit(page, 'payments suspended store');

    await page.goto('/s/devfx-kora-threads/payments');
    await expect(page.getByTestId('payments-role-denied')).toBeVisible();
    await audit(page, 'payments manager denied');

    await page.goto('/s/devfx-sutra-lane/payments');
    await expect(page.getByTestId('payments-preapproval-state')).toBeVisible();
    await audit(page, 'payments pending store denied');
  });
});
