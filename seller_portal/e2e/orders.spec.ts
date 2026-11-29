import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFilters, openFixturePreview, storeNav } from './helpers';

// Stage S1B-3 seller orders, fixture mode. After the first load, navigation stays
// in-app: fixture orders live in memory and a reload would discard the change under test.

const ORDERS = '/s/devfx-indigo-loom/orders';
const order = (seq: number, store = 'devfx-indigo-loom') =>
  `/s/${store}/orders/00000000-0000-4000-8000-0000000a${String(seq).padStart(4, '0')}`;

async function openOrderFromList(page: Page, reference: string) {
  await page.getByRole('link', { name: reference }).first().click();
  await expect(page.getByRole('heading', { level: 1, name: reference })).toBeVisible();
}

async function confirmDialog(page: Page, button: string) {
  const dialog = page.getByRole('dialog');
  await dialog.getByRole('button', { name: button }).click();
  await expect(dialog).toHaveCount(0);
}

test.describe('seller orders (fixture mode)', () => {
  test('queue: table on desktop, cards below 1024px, tabs, filters and keyset paging', async ({ page }, testInfo) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(ORDERS);
    await expect(page.getByRole('heading', { level: 1, name: 'Orders' })).toBeVisible();
    if (testInfo.project.name === 'desktop-1280') {
      await expect(page.getByRole('table', { name: 'Orders' })).toBeVisible();
    } else {
      await expect(page.getByRole('list', { name: 'Order list' })).toBeVisible();
      await expect(page.getByRole('table')).toHaveCount(0);
    }
    await expect(page.getByText('Showing 20 of 22 orders')).toBeVisible();
    await page.getByRole('button', { name: 'Show more orders' }).click();
    await expect(page.getByText('Showing 22 of 22 orders')).toBeVisible();

    await page.getByRole('button', { name: /^Packing/ }).click();
    await expect(page).toHaveURL(/status=packing/);
    await expect(page.getByText('Showing 3 of 3 orders')).toBeVisible();
    await openFilters(page);
    await page.locator('main').getByLabel('Payment').selectOption('online');
    await expect(page.getByText('No orders match')).toBeVisible();
    await page.getByRole('button', { name: 'Show all orders' }).click();
    await page.getByLabel('Search by order reference').fill('FX07');
    await page.getByRole('button', { name: /^Search$/ }).click();
    await expect(page.getByText('Showing 1 of 1 order')).toBeVisible();
    await expectNoHorizontalOverflow(page);
  });

  test('fulfilment: confirm, pack and mark ready, each from the server answer', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(`${ORDERS}?q=FX01`);
    await openOrderFromList(page, 'MY-20261112-FX01');

    await page.getByRole('button', { name: 'Confirm order' }).click();
    await page.getByRole('dialog').getByLabel(/Note for the order history/).fill('Weave checked');
    await confirmDialog(page, 'Confirm order');
    await expect(page.getByText('MY-20261112-FX01 is now “Confirmed”.')).toBeVisible();

    await page.getByRole('button', { name: 'Start packing' }).click();
    await confirmDialog(page, 'Start packing');
    await expect(page.getByText('MY-20261112-FX01 is now “Packing”.')).toBeVisible();

    await page.getByRole('button', { name: 'Mark ready for delivery' }).click();
    await confirmDialog(page, 'Mark ready for delivery');
    await expect(page.getByText('MY-20261112-FX01 is now “Ready for dispatch”.')).toBeVisible();
    await expect(page.getByText('Weave checked')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Cancel order', exact: true })).toHaveCount(0);
    await expectNoHorizontalOverflow(page);

    await page.getByRole('link', { name: '← All orders' }).click();
    await page.getByRole('button', { name: /^Ready for dispatch/ }).click();
    await expect(page.getByRole('link', { name: 'MY-20261112-FX01' }).first()).toBeVisible();
  });

  test('cancellation: a seller cancels with a reason; stock returns to inventory', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(order(4));
    await page.getByRole('button', { name: 'Cancel order', exact: true }).click();
    await page.getByRole('dialog').getByLabel('Reason for the customer').fill('Fabric flaw found at packing');
    await confirmDialog(page, 'Cancel order');
    await expect(page.getByText(/MY-20261112-FX04 is cancelled\./)).toBeVisible();
    await expect(page.getByText('Fabric flaw found at packing').first()).toBeVisible();
    await expect(page.getByRole('button', { name: 'Cancel order', exact: true })).toHaveCount(0);
  });

  test('cancellation request: two actions only; sending to MYOON keeps the order on hold', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(order(6));
    await expect(page.getByText(/Moving the order forward waits/)).toBeVisible();
    const panel = page.getByRole('region', { name: 'Cancellation request' });
    await expect(panel.getByRole('button')).toHaveText(['Approve and cancel order', 'Send to MYOON']);
    await expect(page.getByRole('button', { name: /Reject/ })).toHaveCount(0);
    await page.getByRole('button', { name: 'Send to MYOON' }).click();
    await page.getByRole('dialog').getByLabel(/Why MYOON should review it/).fill('Already packed and labelled');
    await confirmDialog(page, 'Send to MYOON');
    await expect(page.getByText(/Sent to the MYOON team./)).toBeVisible();
    await expect(panel.getByRole('button')).toHaveText(['Approve and cancel order']);
    await expect(page.getByRole('button', { name: 'Mark ready for delivery' })).toHaveCount(0);
  });

  test('handover: acknowledge, then wait for the rider', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(order(7));
    await expect(page.getByText(/Fixture Rider A is assigned/)).toBeVisible();
    await page.getByRole('button', { name: 'Acknowledge handover' }).click();
    await confirmDialog(page, 'Acknowledge handover');
    await expect(page.getByText(/^Handover recorded\. Waiting for Fixture Rider A/)).toBeVisible();
    await expect(page.getByRole('button', { name: 'Acknowledge handover' })).toHaveCount(0);
  });

  test('staff advance orders but cannot cancel or review', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto(order(6));
    await expect(page.getByText('An owner or manager decides cancellation requests.')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Cancel order', exact: true })).toHaveCount(0);
    await page.goto(order(1));
    await page.getByRole('button', { name: 'Confirm order' }).click();
    await confirmDialog(page, 'Confirm order');
    await expect(page.getByText('MY-20261112-FX01 is now “Confirmed”.')).toBeVisible();
  });

  test('a suspended store finishes orders in progress but cannot cancel', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(order(25, 'devfx-mira-handloom'));
    await expect(page.getByRole('button', { name: 'Cancel order', exact: true })).toHaveCount(0);
    await page.getByRole('button', { name: 'Mark ready for delivery' }).click();
    await confirmDialog(page, 'Mark ready for delivery');
    await expect(page.getByText(/is now “Ready for dispatch”/)).toBeVisible();
  });

  test('an order of another store is not available, even to an owner of both', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(order(14));
    await expect(page.getByText('This order is not available')).toBeVisible();
  });

  test('a store the account does not belong to is not available', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto(order(14, 'devfx-kora-threads'));
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
  });

  test('store and account switching never show stale orders', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(ORDERS);
    await expect(page.getByRole('link', { name: 'MY-20261112-FX01' }).first()).toBeVisible();
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await storeNav(page).getByRole('link', { name: 'Orders', exact: true }).click();
    await expect(page).toHaveURL(/kora-threads\/orders/);
    await expect(page.getByRole('link', { name: 'MY-20261112-FX14' }).first()).toBeVisible();
    await expect(page.getByRole('link', { name: 'MY-20261112-FX01' })).toHaveCount(0);

    const more = storeNav(page).getByRole('button', { name: 'More' });
    if (await more.isVisible()) await more.click();
    await page.getByRole('button', { name: 'Sign out' }).first().click();
    await openFixturePreview(page);
    await page.getByRole('button', { name: /Counter staff/ }).click();
    await expect(page).toHaveURL(/indigo-loom/);
    await page.evaluate(() => {
      window.history.pushState({}, '', '/s/devfx-kora-threads/orders');
      window.dispatchEvent(new PopStateEvent('popstate'));
    });
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
    await expect(page.getByRole('link', { name: 'MY-20261112-FX14' })).toHaveCount(0);
  });

  test('KPI summary, product thumbnails, dot statuses, date filter, inline advance, and mobile clearance', async ({ page }, testInfo) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto(ORDERS);
    await expect(page.getByRole('heading', { level: 1, name: 'Orders' })).toBeVisible();

    await expect(page.getByRole('region', { name: 'Total orders' })).toContainText('22');
    await expect(page.getByRole('region', { name: 'New orders' })).toContainText('5');
    await expect(page.getByRole('region', { name: 'Orders requiring action' })).toContainText('11');
    await expect(page.getByRole('region', { name: 'Delivered orders' })).toContainText('5');
    await expect(page.getByRole('region', { name: 'Cancelled orders' })).toContainText('2');

    const ordersPanel = page.getByRole('region', { name: 'Orders' });
    await expect(ordersPanel.locator('.badge')).toHaveCount(0);
    await expect(ordersPanel.locator('.ord-dot')).toHaveCount(20);
    await page.waitForFunction(() => document.querySelectorAll('.thumb--loading').length === 0);

    // Scroll lower cards/rows into view on compact screens so lazy thumbnails decode cleanly.
    const thumbs = ordersPanel.locator('img.thumb__img');
    const thumbCount = await thumbs.count();
    expect(thumbCount).toBeGreaterThanOrEqual(11);
    for (let i = 0; i < thumbCount; i += 1) {
      await thumbs.nth(i).scrollIntoViewIfNeeded();
    }
    await page.waitForFunction(() => {
      const imgs = Array.from(document.querySelectorAll('img.thumb__img'));
      return imgs.length > 0 && imgs.every((img) => img instanceof HTMLImageElement && img.complete && img.naturalWidth > 0);
    });
    const metrics = await thumbs.evaluateAll((els) =>
      els.map((el) => ({
        isImg: el instanceof HTMLImageElement,
        complete: el instanceof HTMLImageElement ? el.complete : false,
        naturalWidth: el instanceof HTMLImageElement ? el.naturalWidth : 0,
        objectFit: getComputedStyle(el).objectFit,
      })),
    );
    for (const m of metrics) {
      expect(m.isImg).toBe(true);
      expect(m.complete).toBe(true);
      expect(m.naturalWidth).toBeGreaterThan(0);
      expect(m.objectFit).toBe('cover');
    }

    await openFilters(page);
    await page.getByLabel('Date').selectOption('24h');
    await expect(page).toHaveURL(/range=24h/);
    await expect(page.getByText(/Showing 15 orders in last 24 hours/)).toBeVisible();
    await page.getByRole('button', { name: 'Clear all' }).click();
    await expect(page.getByText('Showing 20 of 22 orders')).toBeVisible();

    await page.getByRole('button', { name: 'Confirm MY-20261112-FX02' }).click();
    await confirmDialog(page, 'Confirm order');
    await expect(page.getByText('MY-20261112-FX02 is now “Confirmed”.')).toBeVisible();
    await expectNoHorizontalOverflow(page);

    if (testInfo.project.name === 'mobile-360') {
      await page.evaluate(() => {
        window.scrollTo(0, document.documentElement.scrollHeight);
      });
      const navBox = await page.locator('.mobile-nav').boundingBox();
      const footerBox = await page.locator('.ord-footer').boundingBox();
      expect(navBox).not.toBeNull();
      expect(footerBox).not.toBeNull();
      if (navBox !== null && footerBox !== null) {
        expect(footerBox.y + footerBox.height).toBeLessThanOrEqual(navBox.y);
      }
    }
  });
});
