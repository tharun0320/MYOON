import { describe, expect, it, vi } from 'vitest';
import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

vi.setConfig({ testTimeout: 15_000 });

const OVERVIEW = '/s/devfx-indigo-loom';
const region = (name: string) => screen.getByRole('region', { name });
const loaded = () => screen.findByRole('heading', { name: 'Order pipeline' });

describe('store overview (approved design)', () => {
  it('shows the four KPIs from the server summary, without invented growth figures', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();
    expect(region('Delivered sales')).toHaveTextContent('₹14,939');
    expect(region('Delivered sales')).toHaveTextContent('From 5 delivered orders');
    expect(region('Orders received')).toHaveTextContent('22');
    expect(region('Orders received')).toHaveTextContent('2 cancelled');
    expect(region('Orders requiring action')).toHaveTextContent('11');
    expect(region('Orders requiring action')).toHaveTextContent('2 cancellation requests');
    expect(region('Listed products')).toHaveTextContent('14 of 24');
    expect(document.body).not.toHaveTextContent(/[+−-]\d+(\.\d+)?%/);
  });

  it('the sales report matches the summary and switches between 7 and 30 days', async () => {
    const user = userEvent.setup();
    const { repositories } = await renderApp(OVERVIEW, { persona: 'owner-multi' });
    const spy = vi.spyOn(repositories.salesReport, 'getReport');
    await loaded();
    const sales = region('Sales report');
    expect(await within(sales).findByText('Delivered in the last 7 days')).toBeInTheDocument();
    expect(sales).toHaveTextContent('₹14,939');
    expect(sales).toHaveTextContent('Average order value₹2,988');
    expect(within(sales).getByRole('button', { name: '7 days' })).toHaveAttribute('aria-pressed', 'true');
    // Screen readers get the daily figures as a table.
    expect(within(sales).getByRole('table', { name: 'Delivered sales per day' }).querySelectorAll('tbody tr')).toHaveLength(7);

    await user.click(within(sales).getByRole('button', { name: '30 days' }));
    expect(await within(sales).findByText('Delivered in the last 30 days')).toBeInTheDocument();
    expect(within(sales).getByRole('button', { name: '30 days' })).toHaveAttribute('aria-pressed', 'true');
    expect(within(sales).getByRole('table', { name: 'Delivered sales per day' }).querySelectorAll('tbody tr')).toHaveLength(30);
    expect(spy).toHaveBeenCalledWith('devfx-indigo-loom', 30);
    // No previous-period sales exist in the fixtures, so no comparison is drawn.
    expect(sales).toHaveTextContent('No sales in the previous 30 days to compare');
  });

  it('says so when sales history is not available, instead of drawing numbers', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    await renderApp(OVERVIEW, { repositories: { ...repositories, salesReport: createNotConfiguredRepositories().salesReport } });
    await loaded();
    expect(await within(region('Sales report')).findByText(/Sales history isn’t available in this build yet/)).toBeInTheDocument();
    expect(within(region('Sales report')).queryByRole('table')).not.toBeInTheDocument();
  });

  it('recent orders: dot and plain text statuses, payment method, order links, no pills', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();
    const orders = region('Recent orders');
    const rows = within(orders).getAllByRole('row').slice(1);
    expect(rows).toHaveLength(5);
    expect(within(rows[0] as HTMLElement).getByRole('link', { name: 'MY-20261112-FX01' })).toHaveAttribute('href', expect.stringMatching(/^\/s\/devfx-indigo-loom\/orders\/[^/]+$/));
    expect(rows[0]).toHaveTextContent('Cash on delivery');
    expect(rows[0]).toHaveTextContent('New');
    expect(orders.querySelectorAll('.ov-dot')).toHaveLength(5);
    expect(orders.querySelector('.badge')).toBeNull();
    expect(within(orders).getByRole('link', { name: /View all orders/ })).toHaveAttribute('href', '/s/devfx-indigo-loom/orders');
  });

  it('stock to check: thumbnails, variant, dot and text, and the inventory link', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();
    const stock = region('Stock to check');
    expect(within(stock).getByText('Handloom cotton kurta')).toBeInTheDocument();
    expect(within(stock).getByText('Indigo / L')).toBeInTheDocument();
    expect(within(stock).getAllByText('Sold out')).toHaveLength(3);
    expect(within(stock).getAllByText('Only 1 left').length).toBeGreaterThan(0);
    await waitFor(() => {
      expect(stock.querySelectorAll('.thumb--placeholder')).toHaveLength(5);
    });
    expect(within(stock).getByRole('link', { name: /View inventory/ })).toHaveAttribute('href', '/s/devfx-indigo-loom/inventory');
  });

  it('the sidebar shows the real count of orders waiting, and Overview is the current section', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();
    const nav = screen.getAllByRole('navigation', { name: 'Store sections' })[0] as HTMLElement;
    expect(within(nav).getByRole('link', { name: 'Overview' })).toHaveAttribute('aria-current', 'page');
    expect(within(nav).getByRole('link', { name: 'Orders' }).parentElement).toHaveTextContent('11');
    expect(within(nav).getByRole('link', { name: 'Payments & settlements' })).toBeInTheDocument();
    expect(within(nav).getByRole('link', { name: 'Analytics' })).toHaveAttribute('href', '/s/devfx-indigo-loom/analytics');
    expect(within(nav).getByRole('link', { name: 'Help & Support' })).toHaveAttribute('href', '/s/devfx-indigo-loom/support');
    expect(within(nav).queryByRole('link', { name: /Returns/ })).not.toBeInTheDocument();
  });

  it('staff: no sales figures or sales report, no inventory link without stock rights', async () => {
    await renderApp(OVERVIEW, { persona: 'staff-single' });
    await loaded();
    expect(screen.queryByRole('region', { name: 'Delivered sales' })).not.toBeInTheDocument();
    expect(screen.queryByRole('region', { name: 'Sales report' })).not.toBeInTheDocument();
    expect(region('Delivered orders')).toHaveTextContent('Sales figures are visible to owners and managers');
  });

  it('a suspended store explains itself and offers no inventory changes', async () => {
    await renderApp('/s/devfx-mira-handloom', { persona: 'owner-multi' });
    await loaded();
    expect(screen.getByText(/Customers cannot see this store/)).toBeInTheDocument();
    expect(within(region('Stock to check')).queryByRole('link', { name: /View inventory/ })).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Switch store/ })).toHaveTextContent('Suspended');
  });

  it('draws the previous-period comparison series when valid comparison sales exist', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const baseReport = await repositories.salesReport.getReport('devfx-indigo-loom' as never, 7);
    const withComparison = {
      ...baseReport,
      previousDays: baseReport.previousDays.map((day, idx) => ({
        ...day,
        deliveredPaise: (idx + 1) * 100_000,
        deliveredOrders: 1,
      })),
    };
    await renderApp(OVERVIEW, {
      repositories: {
        ...repositories,
        salesReport: {
          getReport: () => Promise.resolve(withComparison),
        },
      },
    });
    await loaded();
    const sales = region('Sales report');
    expect(await within(sales).findByText('Previous period')).toBeInTheDocument();
    expect(sales.querySelector('.ov-chart__line--previous')).not.toBeNull();
    expect(sales.querySelectorAll('.ov-chart__point--previous')).toHaveLength(7);
  });

  it('renders pending store without order queues and keeps listed products and stock panel', async () => {
    await renderApp('/s/devfx-sutra-lane', { persona: 'owner-multi' });
    await loaded();
    expect(screen.getByText(/MYOON is reviewing this store/)).toBeInTheDocument();
    expect(region('Order pipeline')).toHaveTextContent('Orders start after approval');
    expect(screen.queryByRole('region', { name: 'Recent orders' })).not.toBeInTheDocument();
    expect(region('Listed products')).toHaveTextContent('0 of 1');
    expect(region('Stock to check')).toHaveTextContent('Stock looks fine');
  });

  it('renders truthful empty states when the store has no orders or products', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi', scenario: 'empty' });
    await loaded();
    expect(region('Delivered sales')).toHaveTextContent('₹0');
    expect(region('Orders received')).toHaveTextContent('0');
    expect(region('Listed products')).toHaveTextContent('0 of 0');
    const sales = region('Sales report');
    expect(await within(sales).findByText('Delivered in the last 7 days')).toBeInTheDocument();
    expect(sales.querySelector('.ov-sales__total')).toHaveTextContent('₹0');
    expect(sales).toHaveTextContent('None yet');
    expect(region('Recent orders')).toHaveTextContent('No orders in the last 7 days');
    expect(region('Stock to check')).toHaveTextContent('Stock looks fine');
  });

  it('provides row action links and dot-plus-text status tones in recent orders', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();
    const orders = region('Recent orders');
    const actionLink = within(orders).getByRole('link', { name: 'View order details (FX01)' });
    expect(actionLink).toHaveAttribute('href', expect.stringMatching(/^\/s\/devfx-indigo-loom\/orders\/[^/]+$/));
    const confirmedRow = within(orders).getByRole('link', { name: 'MY-20261112-FX04' }).closest('tr');
    expect(confirmedRow?.querySelector('.ov-status--teal')).not.toBeNull();
    expect(confirmedRow?.querySelector('.badge')).toBeNull();
  });

  it('restores synthetic product thumbnails in recent orders and stock to check with error fallback', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();

    const orders = region('Recent orders');
    await waitFor(() => {
      expect(orders.querySelectorAll('img.thumb__img')).toHaveLength(5);
    });
    const orderImgs = Array.from(orders.querySelectorAll('img.thumb__img'));
    const firstOrderImg = orderImgs.at(0);
    const secondOrderImg = orderImgs.at(1);
    const fourthOrderImg = orderImgs.at(3);
    const fifthOrderImg = orderImgs.at(4);
    expect(firstOrderImg).toBeDefined();
    expect(secondOrderImg).toBeDefined();
    expect(fourthOrderImg).toBeDefined();
    expect(fifthOrderImg).toBeDefined();
    const fourthOrderSrc = fourthOrderImg?.getAttribute('src');
    const fifthOrderSrc = fifthOrderImg?.getAttribute('src');
    expect(firstOrderImg?.getAttribute('alt')).toMatch(/^Synthetic preview:/);
    expect(firstOrderImg?.getAttribute('src')).toBeTruthy();
    expect(secondOrderImg?.getAttribute('src')).toBeTruthy();
    expect(fourthOrderSrc).toBeTruthy();
    expect(fifthOrderSrc).toBeTruthy();
    expect(firstOrderImg?.getAttribute('src')).not.toBe(secondOrderImg?.getAttribute('src'));
    expect(fourthOrderSrc).not.toBe(firstOrderImg?.getAttribute('src'));

    if (firstOrderImg) {
      fireEvent.error(firstOrderImg);
    }
    await waitFor(() => {
      expect(orders.querySelectorAll('img.thumb__img')).toHaveLength(4);
    });
    expect(orders.querySelectorAll('.thumb--placeholder')).toHaveLength(5);

    const stock = region('Stock to check');
    await waitFor(() => {
      expect(stock.querySelectorAll('img.thumb__img')).toHaveLength(5);
    });
    const stockImgs = Array.from(stock.querySelectorAll('img.thumb__img'));
    expect(stockImgs.at(0)?.getAttribute('alt')).toMatch(/^Synthetic preview:/);
    expect(stockImgs.at(0)?.getAttribute('src')).toBe(fifthOrderSrc);
    expect(stockImgs.at(1)?.getAttribute('src')).toBe(fourthOrderSrc);
    expect(stockImgs.at(0)?.getAttribute('src')).not.toBe(stockImgs.at(1)?.getAttribute('src'));
    expect(stock.querySelectorAll('.thumb--placeholder')).toHaveLength(5);
  });

  it('keeps tinted initial fallback thumbnails when no demo image exists for fixture items', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    const controls = repositories.fixtureControls;
    if (controls === null) {
      throw new Error('Expected fixtureControls');
    }
    await controls.startSession('owner-multi');
    await renderApp(OVERVIEW, {
      repositories: {
        ...repositories,
        fixtureControls: {
          ...controls,
          getDemoThumbnail: () => null,
        },
      },
    });
    await loaded();

    const orders = region('Recent orders');
    const stock = region('Stock to check');
    await waitFor(() => {
      expect(stock.querySelectorAll('.thumb--placeholder')).toHaveLength(5);
    });
    expect(orders.querySelectorAll('img.thumb__img')).toHaveLength(0);
    expect(stock.querySelectorAll('img.thumb__img')).toHaveLength(0);
    expect(orders.querySelectorAll('.thumb--placeholder')).toHaveLength(5);
  });

  it('clarifies delivery-partner collection status as Ready for dispatch in the pipeline', async () => {
    await renderApp(OVERVIEW, { persona: 'owner-multi' });
    await loaded();
    const pipeline = region('Order pipeline');
    expect(pipeline).toHaveTextContent('Ready for dispatch');
    expect(pipeline).toHaveTextContent('3');
    expect(pipeline).not.toHaveTextContent('Ready for pickup');
  });

  it('clarifies delivery-partner collection status as Ready for dispatch in Mira Handloom recent orders', async () => {
    await renderApp('/s/devfx-mira-handloom', { persona: 'owner-multi' });
    await loaded();
    const orders = region('Recent orders');
    await waitFor(() => {
      expect(orders.querySelectorAll('tbody tr')).toHaveLength(2);
    });
    expect(orders).toHaveTextContent('MY-20261112-FX26');
    expect(orders).toHaveTextContent('Ready for dispatch');
    expect(orders).not.toHaveTextContent('Ready for pickup');
  });
});
