import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page } from '@playwright/test';
import { enterAs, expectNoHorizontalOverflow, openFixturePreview, storeNav } from './helpers';

const INDIGO = 'devfx-indigo-loom';
const KORA = 'devfx-kora-threads';
const MIRA = 'devfx-mira-handloom';
const SUTRA = 'devfx-sutra-lane';
const OWNER = /Owner of several stores/;
const STAFF = /Counter staff/;
const FIXTURE_TIME = new Date('2026-11-25T06:30:00Z');

const analyticsPath = (store: string) => `/s/${store}/analytics`;
const report = (page: Page) => page.getByTestId('analytics-report');
const products = (page: Page) => page.getByTestId('analytics-products');
const trend = (page: Page) => page.getByTestId('analytics-trend');
const dates = (page: Page) => page.getByRole('group', { name: 'Date range' });
const kpis = (page: Page) => page.getByRole('region', { name: 'Observed period metrics' });

async function expectKpiValuesToFit(page: Page) {
  const problems = await kpis(page).evaluate((grid) =>
    [...grid.querySelectorAll('.an-kpi__value strong, .an-kpi__previous b')].flatMap((value) => {
      const card = value.closest('.an-kpi')?.getBoundingClientRect();
      const icon = value.parentElement?.querySelector('[aria-hidden]')?.getBoundingClientRect();
      const range = document.createRange();
      range.selectNodeContents(value);
      const rects = [...range.getClientRects()].filter((rect) => rect.width > 0);
      const lines = new Set(rects.map(({ top }) => Math.round(top)));
      const outside = card === undefined || rects.some((rect) => rect.left < card.left - 1 || rect.right > card.right + 1);
      const touchesIcon = icon !== undefined && rects.some((rect) => rect.right > icon.left + 1 &&
        rect.left < icon.right - 1 && rect.bottom > icon.top && rect.top < icon.bottom);
      return lines.size === 1 && !outside && !touchesIcon ? [] : [value.textContent];
    }),
  );
  expect(problems, 'whole KPI values should fit on one line without crossing the card or icon').toEqual([]);
}

async function expectReport(page: Page, store: string) {
  await expect(page).toHaveURL(new RegExp(`${analyticsPath(store)}$`));
  await expect(page.getByRole('heading', { level: 1, name: 'Analytics', exact: true })).toBeVisible();
  await expect(report(page)).toBeVisible();
}

async function openAnalytics(page: Page) {
  const more = storeNav(page).getByRole('button', { name: 'More', exact: true });
  if (await more.isVisible()) {
    await expect(page.locator('.mobile-nav .mobile-nav__link')).toHaveCount(5);
    await expect(storeNav(page).getByRole('link', { name: 'Analytics', exact: true })).toHaveCount(0);
    await more.click();
    await page.getByRole('dialog', { name: 'More sections' }).getByRole('link', { name: 'Analytics', exact: true }).click();
  } else {
    await storeNav(page).getByRole('link', { name: 'Analytics', exact: true }).click();
  }
}

async function expectAnalyticsHidden(page: Page) {
  const more = storeNav(page).getByRole('button', { name: 'More', exact: true });
  if (await more.isVisible()) await more.click();
  await expect(page.getByRole('link', { name: 'Analytics', exact: true })).toHaveCount(0);
  if (await more.isVisible()) await more.click();
}

async function signOut(page: Page) {
  const more = storeNav(page).getByRole('button', { name: 'More', exact: true });
  if (await more.isVisible()) await more.click();
  await page.getByRole('button', { name: 'Sign out', exact: true }).first().click();
  await expect(page).toHaveURL(/\/sign-in$/);
}

async function navigateWithinSession(page: Page, store: string) {
  await page.evaluate((url) => {
    window.history.pushState({}, '', url);
    window.dispatchEvent(new PopStateEvent('popstate'));
  }, analyticsPath(store));
}

async function expectAnalyticsLoading(page: Page) {
  await expect(page.getByRole('main').getByRole('status').filter({ hasText: 'Loading analytics' })).toBeVisible();
  await expect(report(page)).toHaveCount(0);
}

test.describe('Phase 10 seller analytics', () => {
  test('owners and managers get read-only analytics through store navigation; restricted scopes are denied', async ({ page }) => {
    await page.clock.setFixedTime(FIXTURE_TIME);
    await page.goto(analyticsPath(INDIGO));
    await expect(page.getByText('Sign in to open the seller portal')).toBeVisible();
    await expect(report(page)).toHaveCount(0);

    await enterAs(page, OWNER);
    await page.getByRole('link', { name: /Indigo Loom Studio/ }).click();
    await expect(page.getByRole('heading', { level: 1, name: 'Store overview' })).toBeVisible();
    await openAnalytics(page);
    await expectReport(page, INDIGO);
    await expect(products(page).getByText('Block-print shirt', { exact: true })).toBeVisible();

    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await openAnalytics(page);
    await expectReport(page, KORA);
    await expect(products(page).getByText('Khadi Nehru jacket', { exact: true })).toBeVisible();
    await expect(products(page)).not.toContainText('Block-print shirt');
    await page.goto(`/s/${KORA}/payments`);
    await expect(page.getByTestId('payments-role-denied')).toBeVisible();

    await page.goto(analyticsPath(MIRA));
    await expectReport(page, MIRA);
    await expect(page.getByRole('main').getByText(/Store suspended/).first()).toBeVisible();
    await expect(page.getByRole('main')).toContainText(/read.only/i);

    await page.goto(analyticsPath(SUTRA));
    await expect(page.getByTestId('analytics-denied')).toContainText('Analytics is available after your store is approved');
    await expect(report(page)).toHaveCount(0);
    await expectAnalyticsHidden(page);

    await signOut(page);
    await openFixturePreview(page);
    await page.getByRole('button', { name: STAFF }).click();
    await expect(page).toHaveURL(new RegExp(`/s/${INDIGO}$`));
    await navigateWithinSession(page, INDIGO);
    await expect(page.getByTestId('analytics-denied')).toContainText('Your role cannot open analytics for this store');
    await expect(report(page)).toHaveCount(0);
    await expectAnalyticsHidden(page);

    await navigateWithinSession(page, KORA);
    await expect(page.getByText('This store is not available to your account')).toBeVisible();
    await expect(report(page)).toHaveCount(0);
  });

  test('IST date filters preserve observed values, gaps, comparison limits, and empty states', async ({ page }) => {
    await page.clock.setFixedTime(FIXTURE_TIME);
    await enterAs(page, OWNER);
    await page.goto(analyticsPath(INDIGO));
    await expectReport(page, INDIGO);

    const defaultRange = dates(page).getByRole('button', { name: 'Last 7 days', exact: true });
    await expect(defaultRange).toHaveAttribute('aria-pressed', 'true');
    await expect(page.getByRole('main')).toContainText('By order date (IST)');
    await expect(report(page)).toContainText('Observed fixture records');
    await expect(report(page)).toContainText('Partial history');
    await expect(report(page)).toContainText(/First observed[^0-9]*21 Nov/i);
    await expect(report(page)).toContainText(/Last observed[^0-9]*25 Nov/i);
    await expect(report(page)).toContainText(/current statuses|status.*evaluat/i);

    const table = trend(page).getByRole('table', { name: 'Exact trend data' });
    const trendDataButton = trend(page).getByRole('button', { name: 'View trend data', exact: true });
    await trendDataButton.click();
    await expect(table).toBeVisible();
    await expect(table.getByRole('row')).toHaveCount(8);
    await expect(table.getByRole('row', { name: /19 Nov/ })).toContainText('No observation');
    await expect(table.getByRole('row', { name: /25 Nov/ })).toContainText(/₹\s*0(?:\.00)?/);

    await trend(page).getByRole('combobox', { name: 'Trend metric' }).selectOption({ label: 'Total orders' });
    await expect(table.getByRole('row', { name: /21 Nov/ }).getByRole('cell').last()).toHaveText('2');
    await expect(table.getByRole('row', { name: /25 Nov/ }).getByRole('cell').last()).toHaveText('15');

    await page.getByRole('checkbox', { name: 'Compare previous period' }).check();
    await expect(report(page)).toContainText('Percentage change unavailable for partial history.');
    if (!(await table.isVisible())) await trendDataButton.click();
    await expect(table.getByRole('columnheader', { name: 'Previous dates' })).toBeVisible();
    await expect(table.getByRole('row', { name: /19 Nov/ })).toContainText(/12 Nov/);
    await page.getByRole('checkbox', { name: 'Compare previous period' }).uncheck();

    for (const [name, rows] of [['Today', 2], ['Last 30 days', 31], ['Last 90 days', 14]] as const) {
      const choice = dates(page).getByRole('button', { name, exact: true });
      await choice.click();
      await expect(choice).toHaveAttribute('aria-pressed', 'true');
      await expect(report(page)).toBeVisible();
      if (!(await table.isVisible())) await trendDataButton.click();
      await expect(table.getByRole('row')).toHaveCount(rows);
    }

    await dates(page).getByRole('button', { name: 'Custom', exact: true }).click();
    const start = page.getByLabel('Start date', { exact: true });
    const end = page.getByLabel('End date', { exact: true });
    const apply = page.getByRole('button', { name: 'Apply dates', exact: true });
    await start.fill('2026-11-24');
    await end.fill('2026-11-22');
    await apply.click();
    await expect(page.getByText('Choose a valid date range of up to 90 days, ending today or earlier.')).toBeVisible();

    await start.fill('2026-11-24');
    await end.fill('2026-11-25');
    await apply.click();
    await page.getByRole('checkbox', { name: 'Compare previous period' }).check();
    await expect(report(page)).toContainText('Percentage change unavailable for partial history.');
    await trendDataButton.click();
    const alignedRow = table.getByRole('row', { name: /24 Nov/ });
    await expect(alignedRow).toContainText(/₹\s*1,799/);
    await expect(alignedRow).toContainText(/22 Nov/);
    await expect(alignedRow.getByRole('cell').last()).toHaveText(/₹\s*3,299/);
    await page.getByRole('checkbox', { name: 'Compare previous period' }).uncheck();

    await start.fill('2026-11-01');
    await end.fill('2026-11-02');
    await apply.click();
    await expect(page.getByText('No fixture orders recorded in this period.')).toBeVisible();
    await expect(page.getByTestId('analytics-inventory')).toBeVisible();
    await page.getByLabel('Data state').selectOption('empty');
    await expect(page.getByText('No sales history yet.')).toBeVisible();
    await page.getByLabel('Data state').selectOption('error');
    await expect(page.getByRole('main').getByRole('button', { name: 'Try again' })).toBeVisible();
    await expect(report(page)).toHaveCount(0);
    await page.getByLabel('Data state').selectOption('ready');
    await expect(page.getByText('No fixture orders recorded in this period.')).toBeVisible();
  });

  test('chart interaction, product evidence, inventory navigation, finance privacy and axe', async ({ page }, testInfo) => {
    await page.clock.setFixedTime(FIXTURE_TIME);
    await enterAs(page, OWNER);
    await page.goto(analyticsPath(INDIGO));
    await expectReport(page, INDIGO);

    const kpis = report(page).getByRole('region', { name: 'Observed period metrics' });
    for (const [name, value] of [
      ['Delivered order value', /₹\s*14,939(?:\.00)?/],
      ['Total orders', '22'], ['Delivered orders', '5'], ['Delivered units', '10'], ['Cancellation rate', '9.1%'],
    ] as const) {
      const tile = kpis.getByRole('article').filter({ has: page.getByRole('heading', { name, exact: true }) });
      await expect(tile.getByText(value, { exact: true })).toBeVisible();
    }
    await expect(kpis).toContainText('2 of 22 orders cancelled');
    const orders = report(page).locator('section').filter({ has: page.getByRole('heading', { name: 'Order outcomes' }) });
    await expect(orders).toContainText('15 in progress');
    const cancellations = report(page).locator('section').filter({ has: page.getByRole('heading', { name: 'Cancellations', exact: true }) });
    await expect(cancellations).toContainText(/Customer\s*1/);
    await expect(cancellations).toContainText(/Seller\s*1/);
    const chart = trend(page).getByRole('img', { name: /Observed trend for Delivered order value/i });
    await expect(chart).toBeVisible();
    await expect(chart.locator('.an-series--current circle')).toHaveCount(5);
    const inspect = trend(page).getByRole('button', { name: 'Inspect trend values', exact: true });
    const viewTrendData = trend(page).getByRole('button', { name: 'View trend data', exact: true });
    if (testInfo.project.name === 'mobile-360') await inspect.tap();
    else {
      await viewTrendData.focus();
      await page.keyboard.press('Tab');
      await expect(inspect).toBeFocused();
      expect(await inspect.evaluate((button) => {
        const style = getComputedStyle(button);
        return style.boxShadow !== 'none' || style.outlineWidth !== '0px';
      })).toBe(true);
      await inspect.press('Enter');
    }
    const trendDate = trend(page).getByRole('combobox', { name: 'Trend date' });
    await expect(trendDate).toBeVisible();
    await trendDate.selectOption({ label: '19 Nov 2026' });
    await expect(trend(page).getByText('Current:', { exact: false })).toContainText('No observation');
    await viewTrendData.click();
    await expect(trend(page).getByRole('table', { name: 'Exact trend data' })).toBeVisible();

    const product = products(page);
    const categories = page.getByTestId('analytics-categories');
    const variants = page.getByTestId('analytics-variants');
    const inventory = page.getByTestId('analytics-inventory');
    for (const [panel, name] of [
      [product, 'Product performance'],
      [categories, 'Units by current category'],
      [variants, 'Variant performance'],
      [inventory, 'Inventory now'],
    ] as const) {
      await expect(panel.getByRole('heading', { name, exact: true })).toBeVisible();
    }

    const shirt = product.getByRole('row').filter({ hasText: 'Block-print shirt' });
    await expect(shirt.getByRole('cell').nth(-2)).toHaveText('2');
    await expect(shirt.getByRole('cell').last()).toHaveText('1');
    const productLink = shirt.getByRole('link');
    await expect(productLink).toHaveAttribute('href', `/s/${INDIGO}/products/devfx-block-print-shirt`);
    await product.getByRole('combobox', { name: 'Sort products' }).selectOption('name');
    await expect(product.getByRole('row').nth(1)).toContainText('Block-print shirt');
    const categoryTable = categories.getByRole('table', { name: 'Delivered units by current category' });
    await expect(categoryTable.getByRole('row', { name: /Shirts/ }).getByRole('cell').last()).toHaveText('2');
    const categoryUnits = await categoryTable.locator('tbody tr > :last-child').allTextContents();
    expect(categoryUnits.reduce((total, count) => total + Number(count), 0)).toBe(10);
    await variants.getByRole('combobox', { name: 'Product for variant performance' }).selectOption({ label: 'Block-print shirt' });
    const recordedVariant = variants.getByRole('table', { name: 'Recorded product variants' }).getByRole('row').filter({ hasText: 'Rust' });
    await expect(recordedVariant.getByText('S', { exact: true })).toBeVisible();
    await expect(recordedVariant.getByText('devfx-block-print-shirt-v1', { exact: true })).toBeVisible();
    await expect(recordedVariant.getByText('2', { exact: true })).toBeVisible();
    const inventoryLink = inventory.getByRole('link', { name: 'Open Inventory', exact: true });
    await expect(inventoryLink).toHaveAttribute('href', `/s/${INDIGO}/inventory`);
    await expect(inventory).toContainText(/snapshot/i);
    await expect(inventory.locator('time')).toHaveAttribute('datetime', FIXTURE_TIME.toISOString());
    await expect(inventory.getByRole('button', { name: /edit|adjust|save stock/i })).toHaveCount(0);
    await expect(report(page)).not.toContainText(/changed my mind before confirmation|failed our quality check|(?:bank account|net earnings|platform commission|processing charge|settlement amount|profit margin)|MY-20261112-FX/i);

    const audit = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
    const violations = audit.violations.map(({ id, nodes }) => `${id}: ${nodes.map(({ target }) => target.join(' ')).join(', ')}`);
    expect(violations, 'analytics accessibility violations').toEqual([]);

    await productLink.click();
    await expect(page).toHaveURL(new RegExp(`/s/${INDIGO}/products/devfx-block-print-shirt$`));
    await expect(page.getByRole('heading', { level: 1, name: 'Block-print shirt' })).toBeVisible();
    await page.goBack();
    await inventoryLink.click();
    await expect(page.getByRole('heading', { level: 1, name: 'Inventory & pricing', exact: true })).toBeVisible();
  });

  test('isolation discards delayed old store and account results during client-side navigation', async ({ page }) => {
    await page.clock.install({ time: FIXTURE_TIME });
    await enterAs(page, OWNER);
    await page.goto(analyticsPath(INDIGO));
    await expectReport(page, INDIGO);
    await expect(products(page)).toContainText('Block-print shirt');

    await page.getByLabel('Data state').selectOption('slow');
    await dates(page).getByRole('button', { name: 'Last 30 days' }).click();
    await expectAnalyticsLoading(page);
    await page.getByRole('button', { name: /Switch store/ }).click();
    await page.getByRole('link', { name: /Kora Threads/ }).click();
    await expect(page).toHaveURL(new RegExp(`/s/${KORA}$`));
    await expect(report(page)).toHaveCount(0);
    await page.getByLabel('Data state').selectOption('ready');
    await openAnalytics(page);
    await expectReport(page, KORA);
    await page.clock.fastForward(2_600);
    await expect(products(page)).toContainText('Khadi Nehru jacket');
    await expect(products(page)).not.toContainText('Block-print shirt');

    await page.getByLabel('Data state').selectOption('slow');
    await dates(page).getByRole('button', { name: 'Today' }).click();
    await expectAnalyticsLoading(page);
    await signOut(page);
    await openFixturePreview(page);
    await page.getByRole('button', { name: OWNER }).click();
    await expect(page).toHaveURL(/\/select-store$/);
    await navigateWithinSession(page, KORA);
    await expectAnalyticsLoading(page);
    await page.getByLabel('Data state').selectOption('ready');
    await expectReport(page, KORA);
    await page.clock.fastForward(2_600);
    await expect(products(page)).toContainText('Khadi Nehru jacket');
    await expect(dates(page).getByRole('button', { name: 'Last 7 days' })).toHaveAttribute('aria-pressed', 'true');

    await page.getByLabel('Data state').selectOption('slow');
    await dates(page).getByRole('button', { name: 'Last 90 days' }).click();
    await expectAnalyticsLoading(page);
    await signOut(page);
    await openFixturePreview(page);
    await page.getByRole('button', { name: STAFF }).click();
    await expect(page).toHaveURL(new RegExp(`/s/${INDIGO}$`));
    await navigateWithinSession(page, INDIGO);
    await expect(page.getByTestId('analytics-denied')).toBeVisible();
    await page.clock.fastForward(2_600);
    await expect(report(page)).toHaveCount(0);
    await expect(page.getByText('Khadi Nehru jacket', { exact: true })).toHaveCount(0);
  });

  test('chart axes, chart legend, exact data and bottom navigation fit the responsive viewports', async ({ page }, testInfo) => {
    await page.clock.setFixedTime(FIXTURE_TIME);
    await enterAs(page, OWNER);
    await page.goto(analyticsPath(INDIGO));
    await expectReport(page, INDIGO);
    await page.evaluate(() => document.fonts.ready);
    await page.getByRole('checkbox', { name: 'Compare previous period' }).check();
    await expect(report(page)).toBeVisible();
    await trend(page).getByRole('button', { name: 'View trend data', exact: true }).click();

    const matrix = [
      { width: 1920, height: 1080 }, { width: 1440, height: 900 }, { width: 1366, height: 768 },
      { width: 1280, height: 800 }, { width: 1200, height: 800 }, { width: 1100, height: 800 },
      { width: 1024, height: 768 }, { width: 768, height: 1024 }, { width: 390, height: 844 },
      { width: 360, height: 800 },
    ];
    const configuredViewport = page.viewportSize();
    if (configuredViewport === null) throw new Error('Analytics responsive checks require a viewport');
    const viewports = testInfo.project.name === 'desktop-1280' ? matrix : [configuredViewport];
    for (const viewport of viewports) {
      await test.step(`${viewport.width} × ${viewport.height}`, async () => {
        await page.setViewportSize(viewport);
        await expectNoHorizontalOverflow(page);
        await expectKpiValuesToFit(page);

        const chart = trend(page).getByRole('img', { name: /Observed trend for/ });
        await expect(chart).toBeVisible();
        const clippedAxisLabels = await trend(page).evaluate((panel) => {
          const chartBounds = panel.getBoundingClientRect();
          return Array.from(panel.querySelectorAll('.an-trend__scale > span, .an-trend__dates > span')).filter((label) => {
            const bounds = label.getBoundingClientRect();
            if (bounds.width === 0 || bounds.height === 0) return false;
            return bounds.left < chartBounds.left - 1 || bounds.right > chartBounds.right + 1
              || bounds.top < chartBounds.top - 1 || bounds.bottom > chartBounds.bottom + 1;
          }).map((label) => label.textContent);
        });
        expect(clippedAxisLabels, 'chart axis labels should fit inside the trend panel').toEqual([]);

        const legend = trend(page).getByTestId('analytics-trend-legend');
        await expect(legend).toBeVisible();
        const legendOverlaps = await legend.evaluate((node) => {
          const bounds = Array.from(node.children, (child) => child.getBoundingClientRect());
          return bounds.some((a, index) => bounds.slice(index + 1).some((b) => (
            a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top
          )));
        });
        expect(legendOverlaps, 'chart legend items should fit without overlap').toBe(false);

        const table = trend(page).getByRole('table', { name: 'Exact trend data' });
        await expect(table).toBeVisible();
        const tableFits = await table.evaluate((node) => {
          const bounds = node.getBoundingClientRect();
          return bounds.left >= 0 && bounds.right <= window.innerWidth + 1;
        });
        expect(tableFits, 'exact trend table should fit horizontally').toBe(true);

        if (viewport.width < 768) {
          await page.evaluate(() => {
            window.scrollTo(0, document.documentElement.scrollHeight);
          });
          const inventory = page.getByTestId('analytics-inventory');
          const nav = page.locator('.mobile-nav');
          await expect(nav.locator('.mobile-nav__link')).toHaveCount(5);
          await expect.poll(async () => {
            const [inventoryBox, navBox] = await Promise.all([inventory.boundingBox(), nav.boundingBox()]);
            return inventoryBox !== null && navBox !== null && inventoryBox.y + inventoryBox.height <= navBox.y;
          }, { message: 'inventory should clear the fixed bottom navigation' }).toBe(true);
        }
      });
    }

    await page.goto(analyticsPath(MIRA));
    await expectReport(page, MIRA);
    await expect(kpis(page).getByText('Unavailable', { exact: true })).toBeVisible();
    for (const viewport of viewports) {
      await page.setViewportSize(viewport);
      await expectKpiValuesToFit(page);
      await expectNoHorizontalOverflow(page);
    }

    await page.goto(analyticsPath(INDIGO));
    await expectReport(page, INDIGO);
    await page.getByRole('checkbox', { name: 'Compare previous period' }).check();
    const large = '₹9,00,71,99,25,47,409.91';
    const average = kpis(page).locator('article').filter({ has: page.getByRole('heading', { name: 'Average delivered order value', exact: true }) });
    await expect(average.locator('b')).toBeVisible();
    // Stress the renderer only. The unit test exercises the wide markers from a real formatted value.
    await average.evaluate((card, amount) => {
      const current = card.querySelector('strong');
      const previous = card.querySelector('b');
      if (current === null || previous === null || card.parentElement === null) throw new Error('Missing KPI value');
      current.textContent = amount;
      previous.textContent = amount;
      card.setAttribute('data-wide-value', 'true');
      card.parentElement.setAttribute('data-wide-values', 'true');
    }, large);
    await expect(average.getByText(large, { exact: true })).toHaveCount(2);
    for (const viewport of viewports) {
      await page.setViewportSize(viewport);
      await expectKpiValuesToFit(page);
      await expectNoHorizontalOverflow(page);
    }
  });
});
