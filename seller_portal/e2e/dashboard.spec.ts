import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, expectOverview } from './helpers';

// Store overview (approved design, 2026-11-22), fixture mode.

async function audit(page: Page, label: string) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  const summary = results.violations.map((v) => `${v.id} (${v.impact ?? 'n/a'}): ${v.nodes.map((n) => n.target.join(' ')).slice(0, 3).join(' | ')}`);
  expect(summary, `${label} accessibility violations`).toEqual([]);
}

test.describe('store overview', () => {
  test('owner: KPIs, sales report, pipeline, orders and stock, accessible and without overflow', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    await expectOverview(page, 'Indigo Loom Studio');
    await expect(page.getByRole('region', { name: 'Delivered sales' })).toContainText('₹14,939');
    await expect(page.getByRole('region', { name: 'Sales report' })).toContainText('Delivered in the last 7 days');
    await expect(page.getByRole('region', { name: 'Recent orders' }).getByRole('row')).toHaveCount(6);
    await expect(page.getByRole('region', { name: 'Stock to check' })).toContainText('Sold out');
    await expectNoHorizontalOverflow(page);
    await audit(page, 'overview');
  });

  test('the 7 / 30 days control works by keyboard and changes the report', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    const sales = page.getByRole('region', { name: 'Sales report' });
    await expect(sales).toContainText('Delivered in the last 7 days');
    const thirty = sales.getByRole('button', { name: '30 days' });
    await thirty.focus();
    await page.keyboard.press('Enter');
    await expect(thirty).toHaveAttribute('aria-pressed', 'true');
    await expect(sales).toContainText('Delivered in the last 30 days');
    await expect(sales.getByRole('button', { name: '7 days' })).toHaveAttribute('aria-pressed', 'false');
    await audit(page, '30 days');
  });

  test('links lead to the order, all orders and inventory; the sidebar keeps working', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    await page.getByRole('region', { name: 'Recent orders' }).getByRole('link', { name: 'MY-20261112-FX01' }).click();
    await expect(page).toHaveURL(/\/s\/devfx-indigo-loom\/orders\/[^/]+$/);
    await page.getByRole('navigation', { name: 'Store sections' }).first().getByRole('link', { name: 'Overview' }).click();
    await expectOverview(page, 'Indigo Loom Studio');
    await page.getByRole('region', { name: 'Stock to check' }).getByRole('link', { name: /View inventory/ }).click();
    await expect(page).toHaveURL(/\/s\/devfx-indigo-loom\/inventory$/);
  });

  test('switching store shows that store’s overview', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    await expectOverview(page, 'Indigo Loom Studio');
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await expectOverview(page, 'Kora Threads');
  });

  test('staff: no sales figures', async ({ page }) => {
    await enterAs(page, /Counter staff/);
    await page.goto('/s/devfx-indigo-loom');
    await expectOverview(page, 'Indigo Loom Studio');
    await expect(page.getByRole('region', { name: 'Sales report' })).toHaveCount(0);
    await expect(page.getByRole('region', { name: 'Delivered orders' })).toContainText('Sales figures are visible to owners and managers');
    await audit(page, 'staff overview');
  });

  test('pending, suspended and empty store states remain accessible without overflow', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);

    await page.goto('/s/devfx-sutra-lane');
    await expectOverview(page, 'Sutra Lane');
    await expect(page.getByRole('region', { name: 'Order pipeline' })).toContainText('Orders start after approval');
    await expectNoHorizontalOverflow(page);
    await audit(page, 'pending store overview');

    await page.goto('/s/devfx-mira-handloom');
    await expectOverview(page, 'Mira Handloom');
    await expect(page.getByText(/Customers cannot see this store/)).toBeVisible();
    await expectNoHorizontalOverflow(page);
    await audit(page, 'suspended store overview');

    await page.goto('/s/devfx-indigo-loom');
    await expectOverview(page, 'Indigo Loom Studio');
    await page.getByLabel('Data state').selectOption('empty');
    await expect(page.getByText('No orders in the last 7 days')).toBeVisible();
    await expect(page.getByRole('region', { name: 'Stock to check' })).toContainText('Stock looks fine');
    await expectNoHorizontalOverflow(page);
    await audit(page, 'empty store overview');
  });

  test('status dots (no pills), KPI icons on desktop, and non-overlapping chart axis labels', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    await expectOverview(page, 'Indigo Loom Studio');
    await expect(page.getByRole('region', { name: 'Sales report' }).locator('.ov-chart__line')).toBeVisible();

    await expect(page.getByRole('region', { name: 'Recent orders' }).locator('.badge')).toHaveCount(0);
    await expect(page.getByRole('region', { name: 'Stock to check' }).locator('.badge')).toHaveCount(0);
    await expect(page.getByRole('region', { name: 'Recent orders' }).locator('.ov-dot')).toHaveCount(5);

    const viewport = page.viewportSize();
    if (viewport !== null && viewport.width >= 1280) {
      const visibleIcons = await page.locator('.ov-kpi__icon').evaluateAll(
        (els) => els.filter((el) => getComputedStyle(el).display !== 'none' && el.getBoundingClientRect().width > 0).length,
      );
      expect(visibleIcons).toBe(4);
    }

    const boxes = await page.locator('.ov-chart__x span').evaluateAll((els) =>
      els
        .filter((el) => el.textContent.trim().length > 0)
        .map((el) => {
          const r = el.getBoundingClientRect();
          return { text: el.textContent, left: r.left, right: r.right };
        }),
    );
    expect(boxes.length).toBe(7);
    for (let i = 0; i < boxes.length - 1; i += 1) {
      const current = boxes.at(i);
      const next = boxes.at(i + 1);
      if (current !== undefined && next !== undefined) {
        expect(current.right, `"${current.text}" overlaps "${next.text}"`).toBeLessThanOrEqual(next.left + 1);
      }
    }
  });

  test('loaded product thumbnails, Ready for dispatch status, and mobile bottom-nav clearance', async ({ page }) => {
    await enterAs(page, /Owner of several stores/);
    await page.goto('/s/devfx-indigo-loom');
    await expectOverview(page, 'Indigo Loom Studio');

    const pipeline = page.getByRole('region', { name: 'Order pipeline' });
    await expect(pipeline).toContainText('Ready for dispatch');
    await expect(pipeline).not.toContainText('Ready for pickup');

    const ordersRegion = page.getByRole('region', { name: 'Recent orders' });
    const stockRegion = page.getByRole('region', { name: 'Stock to check' });
    const ordersImgs = ordersRegion.locator('img.thumb__img');
    const stockImgs = stockRegion.locator('img.thumb__img');
    await expect(ordersImgs).toHaveCount(5);
    await expect(stockImgs).toHaveCount(5);

    // Thumbnails use loading="lazy"; scroll lower panels into view on compact viewports before asserting decode state.
    await ordersRegion.scrollIntoViewIfNeeded();
    await stockRegion.scrollIntoViewIfNeeded();
    await page.waitForFunction(() => {
      const imgs = Array.from(document.querySelectorAll('img.thumb__img'));
      return imgs.length === 10 && imgs.every((img) => img instanceof HTMLImageElement && img.complete && img.naturalWidth > 0);
    });

    const inspectImgs = async (locator: typeof ordersImgs) =>
      locator.evaluateAll((els) =>
        els.map((el) => ({
          isImg: el instanceof HTMLImageElement,
          complete: el instanceof HTMLImageElement ? el.complete : false,
          naturalWidth: el instanceof HTMLImageElement ? el.naturalWidth : 0,
          objectFit: getComputedStyle(el).objectFit,
          alt: el.getAttribute('alt') ?? '',
        })),
      );

    for (const metrics of [...(await inspectImgs(ordersImgs)), ...(await inspectImgs(stockImgs))]) {
      expect(metrics.isImg).toBe(true);
      expect(metrics.complete).toBe(true);
      expect(metrics.naturalWidth).toBeGreaterThan(0);
      expect(metrics.objectFit).toBe('cover');
      expect(metrics.alt).toMatch(/^Synthetic preview:/);
    }

    const viewport = page.viewportSize();
    if (viewport !== null && viewport.width < 768) {
      const mobileNav = page.locator('.mobile-nav');
      await expect(mobileNav).toBeVisible();
      const navItems = mobileNav.locator('.mobile-nav__link');
      await expect(navItems).toHaveCount(5);
      await expect(mobileNav.getByRole('link', { name: 'Overview' })).toHaveAttribute('aria-current', 'page');

      const boxes = await navItems.evaluateAll((els) =>
        els.map((el) => {
          const r = el.getBoundingClientRect();
          return { width: r.width, height: r.height };
        }),
      );
      for (const box of boxes) {
        expect(box.height).toBeGreaterThanOrEqual(44);
        expect(box.width).toBeGreaterThanOrEqual(44);
      }

      // Focus the final link in main content and Tab once to reach the active mobile-nav item.
      await page.getByRole('link', { name: 'View inventory' }).focus();
      await page.keyboard.press('Tab');
      const focusedStyle = await page.evaluate(() => {
        const active = document.activeElement;
        if (!(active instanceof HTMLElement)) {
          return { insideMobileNav: false, outlineStyle: 'none', outlineWidth: 0 };
        }
        const cs = getComputedStyle(active);
        return {
          insideMobileNav: active.closest('.mobile-nav') !== null,
          outlineStyle: cs.outlineStyle,
          outlineWidth: parseFloat(cs.outlineWidth),
        };
      });
      expect(focusedStyle.insideMobileNav).toBe(true);
      expect(focusedStyle.outlineStyle).not.toBe('none');
      expect(focusedStyle.outlineWidth).toBeGreaterThanOrEqual(2);

      // Scroll all the way down and confirm the final inventory row, link, and footer clear the bottom nav.
      await page.evaluate(() => {
        window.scrollTo(0, document.documentElement.scrollHeight);
      });
      const navBox = await mobileNav.boundingBox();
      const lastStockBox = await page.getByRole('region', { name: 'Stock to check' }).locator('li').last().boundingBox();
      const viewInventoryBox = await page.getByRole('link', { name: 'View inventory' }).boundingBox();
      const footerBox = await page.locator('.ov-updated').boundingBox();
      expect(navBox).not.toBeNull();
      expect(lastStockBox).not.toBeNull();
      expect(viewInventoryBox).not.toBeNull();
      expect(footerBox).not.toBeNull();
      if (navBox !== null && lastStockBox !== null && viewInventoryBox !== null && footerBox !== null) {
        expect(lastStockBox.y + lastStockBox.height).toBeLessThanOrEqual(navBox.y);
        expect(viewInventoryBox.y + viewInventoryBox.height).toBeLessThanOrEqual(navBox.y);
        expect(footerBox.y + footerBox.height).toBeLessThanOrEqual(navBox.y);
      }

      await mobileNav.getByRole('button', { name: 'More' }).click();
      await expect(page.getByRole('link', { name: 'Store settings', exact: true }).first()).toBeVisible();
      await expect(page.getByRole('link', { name: 'Team', exact: true }).first()).toBeVisible();
      await expect(page.getByRole('link', { name: 'All stores', exact: true }).first()).toBeVisible();
      await expect(page.getByRole('button', { name: 'Sign out', exact: true }).first()).toBeVisible();
    }
  });
});
