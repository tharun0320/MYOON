import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFilters, storeNav } from './helpers';

const SHOTS_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 'payments-settlements');
const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const SUTRA = 'devfx-sutra-lane';
const MIRA = 'devfx-mira-handloom';

async function saveShot(page: Page, filename: string, fullPage = true) {
  fs.mkdirSync(SHOTS_DIR, { recursive: true });
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: path.join(SHOTS_DIR, filename), fullPage });
}

test.describe('Phase 9 Payments & Settlements (owner-only, option-A policies)', () => {
  test('owner workflow: desktop sidebar, transactions, breakdown dialog, settlements detail, masked bank and policy labels', async ({
    page,
  }, testInfo) => {
    const isPhone = testInfo.project.name === 'mobile-360';
    const isDesktop = testInfo.project.name === 'desktop-1280';

    await enterAs(page, /Owner of several stores/);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expect(page.getByRole('heading', { level: 1, name: 'Store overview' })).toBeVisible();

    if (isPhone) {
      // Mobile preserves the 5-tab bottom bar and puts Payments & settlements inside More
      const navLinks = page.locator('.mobile-nav .mobile-nav__link');
      await expect(navLinks).toHaveCount(5);
      await storeNav(page).getByRole('button', { name: 'More' }).click();
      await expect(page.getByRole('dialog', { name: 'More sections' })).toBeVisible();
      await expect(page.getByRole('link', { name: /Returns/ })).toHaveCount(0);
      if (testInfo.project.name === 'mobile-360') {
        await saveShot(page, 'mobile-360-more-menu.png', false);
      }
      await page.getByRole('link', { name: 'Payments & settlements' }).first().click();
    } else {
      await expect(storeNav(page).getByRole('link', { name: 'Payments & settlements', exact: true })).toBeVisible();
      await expect(storeNav(page).getByRole('link', { name: /Returns/ })).toHaveCount(0);
      await storeNav(page).getByRole('link', { name: 'Payments & settlements', exact: true }).click();
    }

    await expect(page).toHaveURL(new RegExp(`/s/${INDIGO}/payments$`));
    await expect(page.getByRole('heading', { level: 1, name: 'Payments & settlements' })).toBeVisible();
    await expect(page.getByTestId('payments-summary-cards')).toContainText('Pending MYOON policy');
    await expect(page.getByTestId('payout-bank-card')).toContainText('•••• 3456');
    await expect(
      page.locator('[data-testid="transactions-desktop-table"], [data-testid="transactions-card-list"]'),
    ).toBeVisible();
    await expect(page.locator('body')).not.toContainText('10%');
    await expect(page.getByRole('button', { name: /Withdraw money|Request payout|Change bank|Verify bank/i })).toHaveCount(0);
    await expectNoHorizontalOverflow(page);

    if (isDesktop) {
      const tableClipped = await page.evaluate(() => {
        const wrap = document.querySelector<HTMLElement>('.pay-table-wrap');
        return wrap === null ? false : wrap.scrollWidth > wrap.clientWidth + 1;
      });
      expect(tableClipped, 'desktop 1280px transactions table should fit without internal horizontal scroll').toBe(false);
      await saveShot(page, 'desktop-1280-overview-transactions.png', true);
    } else if (testInfo.project.name === 'tablet-768') {
      await saveShot(page, 'tablet-768-payments.png', true);
    } else if (isPhone) {
      await saveShot(page, 'mobile-360-payments.png', true);
    }

    // Filter to cancellation refund row & inspect TransactionBreakdownDialog
    await openFilters(page);
    await page.getByLabel('Type').selectOption('cancellation_refund');
    await expect(page.getByText('Cancellation refund').last()).toBeVisible();
    await page.getByRole('button', { name: 'View breakdown' }).first().click();
    const dialog = page.getByTestId('transaction-breakdown-dialog');
    await expect(dialog).toBeVisible();
    await expect(dialog).toContainText('Pending MYOON policy');
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-breakdown-dialog.png', false);
    }
    await dialog.getByRole('button', { name: 'Close', exact: true }).click();
    await expect(dialog).toHaveCount(0);

    // Switch to Settlements tab & navigate to Statement Detail
    await page.getByRole('tab', { name: 'Settlements' }).click();
    await expect(page.getByText('STL-FX-INDIGO-OPEN')).toBeVisible();
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-settlements-tab.png', true);
    }
    await page.getByRole('link', { name: 'View statement' }).first().click();
    await expect(page.getByRole('heading', { level: 1, name: 'STL-FX-INDIGO-OPEN' })).toBeVisible();
    await expect(page.getByText('Uncalculated — Pending MYOON policy')).toBeVisible();
    await expectNoHorizontalOverflow(page);
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-settlement-detail.png', true);
    }
  });

  test('owner-only authorization, suspended read-only view, pending store block, and cross-store isolation', async ({
    page,
  }, testInfo) => {
    const isDesktop = testInfo.project.name === 'desktop-1280';
    await enterAs(page, /Owner of several stores/);

    // Suspended Mira Handloom: Owner retains read-only historical view
    await page.goto(`/s/${MIRA}/payments`);
    await expect(page.getByTestId('payments-suspended-alert')).toBeVisible();
    await expect(page.getByTestId('payout-bank-card')).toContainText('•••• 7821');
    await expect(page.getByTestId('payout-bank-card')).not.toContainText('•••• 3456');
    await expect(
      page.locator('[data-testid="transactions-desktop-table"], [data-testid="transactions-card-list"]'),
    ).toBeVisible();
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-suspended-store.png', true);
    }

    // Cross-store settlement probe from Indigo Loom targeting Mira statement fails closed
    await page.goto(`/s/${INDIGO}/payments/settlements/stl-fx-mira-hold`);
    await expect(page.getByText('This settlement statement is not available')).toBeVisible();

    // Manager on Kora Threads: denied Payments, hidden nav, Delivered sales preserved on Dashboard
    await page.goto(`/s/${KORA}/payments`);
    await expect(page.getByTestId('payments-role-denied')).toBeVisible();
    await expect(storeNav(page).getByRole('link', { name: /Payments/ })).toHaveCount(0);
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-manager-denied.png', false);
    }
    await page.goto(`/s/${KORA}`);
    await expect(page.getByRole('region', { name: 'Delivered sales' })).toBeVisible();

    // Pending Sutra Lane: blocked pre-approval
    await page.goto(`/s/${SUTRA}/payments`);
    await expect(page.getByTestId('payments-preapproval-state')).toBeVisible();
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-pending-store-blocked.png', false);
    }

    // Rapid store switch back to Indigo Loom -> Manager/Pending -> Suspended -> Indigo Loom (isolation verification)
    await page.goto(`/s/${INDIGO}/payments`);
    await expect(page.getByTestId('payout-bank-card')).toContainText('•••• 3456');
    await page.goto(`/s/${MIRA}/payments`);
    await expect(page.getByTestId('payout-bank-card')).toContainText('•••• 7821');
    await page.goto(`/s/${KORA}/payments`);
    await expect(page.getByTestId('payments-role-denied')).toBeVisible();

    // Counter Staff on Indigo Loom: denied Payments, hidden nav
    await page.evaluate(() => {
      window.sessionStorage.clear();
    });
    await enterAs(page, /Counter staff/);
    await page.goto(`/s/${INDIGO}/payments`);
    await expect(page.getByTestId('payments-role-denied')).toBeVisible();
    await expect(storeNav(page).getByRole('link', { name: /Payments/ })).toHaveCount(0);
    if (isDesktop) {
      await saveShot(page, 'desktop-1280-staff-denied.png', false);
    }
  });

  test('responsive matrix across all 10 viewports with bottom-nav clearance', async ({ page }, testInfo) => {
    test.skip(testInfo.project.name !== 'desktop-1280', 'Runs explicit multi-viewport sweeps once');
    await enterAs(page, /Owner of several stores/);

    const viewports: readonly { width: number; height: number; shot?: string }[] = [
      { width: 1920, height: 1080, shot: 'desktop-1920-payments.png' },
      { width: 1440, height: 900, shot: 'desktop-1440-payments.png' },
      { width: 1366, height: 768 },
      { width: 1280, height: 800 },
      { width: 1200, height: 800 },
      { width: 1100, height: 800 },
      { width: 1024, height: 768, shot: 'tablet-1024-payments.png' },
      { width: 768, height: 1024 },
      { width: 390, height: 844, shot: 'mobile-390-payments.png' },
      { width: 360, height: 800 },
    ];

    for (const vp of viewports) {
      await page.setViewportSize({ width: vp.width, height: vp.height });
      await page.goto(`/s/${INDIGO}/payments`);
      await expect(page.getByRole('heading', { level: 1, name: 'Payments & settlements' })).toBeVisible();
      await expect(
        page.locator('[data-testid="transactions-desktop-table"], [data-testid="transactions-card-list"]'),
      ).toBeVisible();
      await expectNoHorizontalOverflow(page);

      if (vp.width <= 680) {
        await page.evaluate(() => {
          window.scrollTo(0, document.documentElement.scrollHeight);
        });
        const navBox = await page.locator('.mobile-nav').boundingBox();
        const bottomEl = page.locator('.pay-pagination');
        const bottomBox = await bottomEl.boundingBox();
        expect(navBox).not.toBeNull();
        expect(bottomBox).not.toBeNull();
        if (navBox !== null && bottomBox !== null) {
          expect(bottomBox.y + bottomBox.height).toBeLessThanOrEqual(navBox.y);
        }
      }

      if (vp.shot !== undefined) {
        await page.evaluate(() => {
          window.scrollTo(0, 0);
        });
        await saveShot(page, vp.shot, true);
      }
    }
  });
});
