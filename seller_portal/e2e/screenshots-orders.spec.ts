import fs from 'node:fs';
import path from 'node:path';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { enterAs } from './helpers';

// S1B-3 review screenshots, written to MYOON/docs/screenshots/s1b3.
const OUT_DIR = path.resolve(import.meta.dirname, '..', '..', 'docs', 'screenshots', 's1b3');
const ORDERS = '/s/devfx-indigo-loom/orders';
const order = (seq: number, store = 'devfx-indigo-loom') =>
  `/s/${store}/orders/00000000-0000-4000-8000-0000000a${String(seq).padStart(4, '0')}`;

function shooter(page: Page, testInfo: TestInfo) {
  return async (name: string) => {
    fs.mkdirSync(OUT_DIR, { recursive: true });
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: path.join(OUT_DIR, `${testInfo.project.name}-${name}.png`), fullPage: true });
  };
}

test.describe('S1B-3 review screenshots', () => {
  test('owner order screens', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Owner of several stores/);

    await page.goto(ORDERS);
    await expect(page.getByText('Showing 20 of 22 orders')).toBeVisible();
    await shot('01-order-queue');

    await page.goto(`${ORDERS}?status=packing`);
    await expect(page.getByText('Showing 3 of 3 orders')).toBeVisible();
    await shot('02-order-queue-packing');

    await page.goto(order(2));
    await expect(page.getByRole('heading', { level: 1, name: 'MY-20261112-FX02' })).toBeVisible();
    await shot('03-order-detail-new');

    await page.getByRole('button', { name: 'Confirm order' }).click();
    await expect(page.getByRole('dialog', { name: 'Confirm order' })).toBeVisible();
    await shot('04-confirm-dialog');
    await page.getByRole('dialog').getByRole('button', { name: 'Confirm order' }).click();
    await expect(page.getByText('MY-20261112-FX02 is now “Confirmed”.')).toBeVisible();
    await shot('05-after-confirm');

    await page.goto(order(6));
    await expect(page.getByRole('heading', { name: 'Cancellation request' })).toBeVisible();
    await shot('06-cancellation-request');

    await page.getByRole('button', { name: 'Cancel order', exact: true }).click();
    await page.getByRole('dialog').getByLabel('Reason for the customer').fill('Agreed with the customer by phone');
    await shot('07-cancel-dialog');
    await page.keyboard.press('Escape');

    await page.goto(order(7));
    await expect(page.getByText(/Fixture Rider A is assigned/)).toBeVisible();
    await shot('08-ready-for-handover');
    await page.getByRole('button', { name: 'Acknowledge handover' }).click();
    await page.getByRole('dialog').getByRole('button', { name: 'Acknowledge handover' }).click();
    await expect(page.getByText(/^Handover recorded/)).toBeVisible();
    await shot('09-handover-waiting-for-rider');

    await page.goto(order(20));
    await expect(page.getByRole('heading', { name: 'Cancellation', exact: true })).toBeVisible();
    await shot('10-cancelled-with-refund');

    await page.goto(order(25, 'devfx-mira-handloom'));
    await expect(page.getByRole('heading', { level: 1, name: 'MY-20261112-FX25' })).toBeVisible();
    await shot('11-suspended-store-order');
  });

  test('staff order screen', async ({ page }, testInfo) => {
    const shot = shooter(page, testInfo);
    await enterAs(page, /Counter staff/);
    await page.goto(order(6));
    await expect(page.getByText('An owner or manager decides cancellation requests.')).toBeVisible();
    await shot('12-staff-order-with-request');
  });
});
