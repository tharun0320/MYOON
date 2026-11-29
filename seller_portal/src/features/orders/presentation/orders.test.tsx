import { beforeEach, describe, expect, it } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createFixtureBackend } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

const STORE = 'devfx-indigo-loom';
const id = (seq: number) => `00000000-0000-4000-8000-0000000a${String(seq).padStart(4, '0')}`;
const orderPath = (seq: number, store = STORE) => `/s/${store}/orders/${id(seq)}`;

async function backendAs(persona: string) {
  const backend = createFixtureBackend({ latencyMs: 0 });
  await backend.repositories.fixtureControls?.startSession(persona);
  return backend;
}

beforeEach(() => {
  window.sessionStorage.clear();
});

describe('order list', () => {
  it('shows the queue with server counts, status, payment, items and totals', async () => {
    await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    const table = await screen.findByRole('table', { name: 'Orders' });
    expect(within(table).getByRole('link', { name: 'MY-20261112-FX01' })).toHaveAttribute('href', orderPath(1));
    expect(within(table).getAllByText('Cash on delivery').length).toBeGreaterThan(0);
    expect(within(table).getAllByText('Cancel requested').length).toBeGreaterThan(0);
    expect(screen.getByRole('button', { name: /^All\s*22$/ })).toHaveAttribute('aria-pressed', 'true');
    expect(screen.getByText('Showing 20 of 22 orders')).toBeInTheDocument();
  });

  it('loads the next keyset page on request', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    await user.click(await screen.findByRole('button', { name: 'Show more orders' }));
    expect(await screen.findByText('Showing 22 of 22 orders')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Show more orders' })).not.toBeInTheDocument();
    const refs = within(screen.getByRole('table', { name: 'Orders' }))
      .getAllByRole('link')
      .map((link) => link.textContent);
    expect(new Set(refs).size).toBe(22);
  });

  it('filters by status tab, payment and reference', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    await user.click(await screen.findByRole('button', { name: /^Packing/ }));
    await waitFor(() => {
      expect(router.state.location.search).toBe('?status=packing');
    });
    expect(await screen.findByText('Showing 3 of 3 orders')).toBeInTheDocument();

    await user.selectOptions(screen.getByLabelText('Payment'), 'online');
    expect(await screen.findByText('No orders match')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Show all orders' }));

    await user.type(await screen.findByLabelText('Search by order reference'), 'fx07{enter}');
    expect(await screen.findByText('Showing 1 of 1 order')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'MY-20261112-FX07' })).toBeInTheDocument();
  });

  it('staff see the queue; a store awaiting approval does not', async () => {
    await renderApp(`/s/${STORE}/orders`, { persona: 'staff-single' });
    expect(await screen.findByRole('table', { name: 'Orders' })).toBeInTheDocument();
  });

  it('a store awaiting approval has no order access', async () => {
    await renderApp('/s/devfx-sutra-lane/orders', { persona: 'owner-multi' });
    expect(await screen.findByText(/Your role cannot open orders for this store|cannot open/i)).toBeInTheDocument();
  });

  it('a suspended store says what is paused', async () => {
    await renderApp('/s/devfx-mira-handloom/orders', { persona: 'owner-multi' });
    expect(await screen.findByText(/Cancelling orders and reviewing cancellation requests are paused/)).toBeInTheDocument();
  });
});

describe('order detail', () => {
  it('shows items, server totals, payment, delivery area and history without contact data', async () => {
    const { container } = await renderApp(orderPath(2), { persona: 'owner-multi' });
    expect(await screen.findByRole('heading', { level: 1, name: 'MY-20261112-FX02' })).toBeInTheDocument();
    expect(screen.getByRole('table', { name: 'Items in this order' })).toHaveTextContent('Block-print shirt');
    expect(screen.getByText('Total payable')).toBeInTheDocument();
    expect(screen.getByText('Paid online (UPI)')).toBeInTheDocument();
    expect(screen.getByText('Chennai 600020')).toBeInTheDocument();
    expect(screen.getByText(/not shown in the seller portal/)).toBeInTheDocument();
    expect(screen.getAllByText('Order placed').length).toBeGreaterThan(0);
    const main = container.querySelector('main')?.textContent ?? '';
    expect(main).toContain('MY-20261112-FX02');
    // No Indian mobile number and no e-mail address in the order content.
    expect(main).not.toMatch(/(?<![0-9])[6-9][0-9]{9}(?![0-9])|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/);
  });

  it('confirms, then shows the next step from the re-read order (no optimistic update)', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('owner-multi');
    await renderApp(orderPath(1), { repositories: backend.repositories });
    await user.click(await screen.findByRole('button', { name: 'Confirm order' }));
    const dialog = screen.getByRole('dialog', { name: 'Confirm order' });
    await user.type(within(dialog).getByLabelText(/Note for the order history/), 'Checked the weave');
    await user.click(within(dialog).getByRole('button', { name: 'Confirm order' }));
    expect(await screen.findByText('MY-20261112-FX01 is now “Confirmed”.')).toBeInTheDocument();
    expect(await screen.findByRole('button', { name: 'Start packing' })).toBeInTheDocument();
    expect(screen.getByText('Checked the weave')).toBeInTheDocument();
  });

  it('a colleague’s earlier confirm is reported as already done, not as a new change', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('owner-multi');
    await renderApp(orderPath(1), { repositories: backend.repositories });
    await user.click(await screen.findByRole('button', { name: 'Confirm order' }));
    await backend.repositories.orders.advance(STORE, id(1), 'confirmed', null);
    await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Confirm order' }));
    expect(await screen.findByText(/was already “Confirmed”\. Nothing was changed/)).toBeInTheDocument();
  });

  it('a stale action is refused and the latest status is re-read', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('owner-multi');
    await renderApp(orderPath(1), { repositories: backend.repositories });
    await user.click(await screen.findByRole('button', { name: 'Confirm order' }));
    await backend.repositories.orders.cancel(STORE, id(1), 'Cancelled at the counter');
    await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Confirm order' }));
    expect(await screen.findByText(/This order has been cancelled, so it cannot move forward/)).toBeInTheDocument();
    await waitFor(() => {
      expect(screen.queryByRole('button', { name: 'Confirm order' })).not.toBeInTheDocument();
    });
    expect(screen.getByText('Cancelled at the counter')).toBeInTheDocument();
  });

  it('cancels with a required reason', async () => {
    const user = userEvent.setup();
    await renderApp(orderPath(4), { persona: 'owner-multi' });
    await user.click(await screen.findByRole('button', { name: 'Cancel order' }));
    const dialog = screen.getByRole('dialog', { name: 'Cancel this order' });
    await user.type(within(dialog).getByLabelText('Reason for the customer'), 'no');
    await user.click(within(dialog).getByRole('button', { name: 'Cancel order' }));
    expect(within(dialog).getByRole('alert')).toHaveTextContent('at least 3 characters');
    await user.type(within(dialog).getByLabelText('Reason for the customer'), 't in stock');
    await user.click(within(dialog).getByRole('button', { name: 'Cancel order' }));
    expect(await screen.findByText(/MY-20261112-FX04 is cancelled\. No payment is due from the customer\. The items were returned to your stock\./)).toBeInTheDocument();
  });

  it('reviews a customer request with exactly two actions: approve or send to MYOON', async () => {
    await renderApp(orderPath(6), { persona: 'owner-multi' });
    expect((await screen.findAllByText('Ordered the wrong size by mistake.')).length).toBe(2); // request panel and history
    const panel = screen.getByRole('region', { name: 'Cancellation request' });
    expect(within(panel).getAllByRole('button').map((b) => b.textContent)).toEqual(['Approve and cancel order', 'Send to MYOON']);
    expect(screen.queryByRole('button', { name: /Reject/ })).not.toBeInTheDocument();
    expect(within(panel).getByText(/Only MYOON can decline a customer’s request/)).toBeInTheDocument();
  });

  it('sends a request to MYOON with the seller’s reason and keeps the order on hold', async () => {
    const user = userEvent.setup();
    await renderApp(orderPath(6), { persona: 'owner-multi' });
    expect(await screen.findByText(/Moving the order forward waits/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Send to MYOON' }));
    const dialog = screen.getByRole('dialog', { name: 'Send to the MYOON team' });
    expect(within(dialog).getByText(/It cannot move forward or be handed over/i)).toBeInTheDocument();
    await user.type(within(dialog).getByLabelText(/Why MYOON should review it/), 'Already packed and labelled');
    await user.click(within(dialog).getByRole('button', { name: 'Send to MYOON' }));
    expect(await screen.findByText(/Sent to the MYOON team. MY-20261112-FX06 stays on hold/)).toBeInTheDocument();
    expect(await screen.findByText('With the MYOON team')).toBeInTheDocument();
    expect(screen.getAllByText('Already packed and labelled').length).toBeGreaterThan(0);
    expect(screen.queryByRole('button', { name: 'Mark ready for delivery' })).not.toBeInTheDocument();
  });

  it('an escalated request offers approve only', async () => {
    await renderApp(orderPath(16), { persona: 'owner-multi' });
    expect(await screen.findByText('With the MYOON team')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Approve and cancel order' })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Send to MYOON' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /Reject/ })).not.toBeInTheDocument();
    expect(screen.getByText(/The MYOON team is reviewing this request and will decide/)).toBeInTheDocument();
  });

  it('a request rejected earlier is still shown', async () => {
    await renderApp(orderPath(22), { persona: 'owner-multi' });
    const panel = await screen.findByRole('region', { name: 'Cancellation request' });
    expect(within(panel).getByText('Parcel already packed; kept as ordered.')).toBeInTheDocument();
    expect(within(panel).queryAllByRole('button')).toHaveLength(0);
  });

  it('staff can advance but not cancel or review', async () => {
    await renderApp(orderPath(6), { persona: 'staff-single' });
    expect(await screen.findByText('An owner or manager decides cancellation requests.')).toBeInTheDocument();
    // The page, not the header: the store switcher's name includes the store status (Approved).
    const page = screen.getByRole('main');
    expect(within(page).queryByRole('button', { name: 'Cancel order' })).not.toBeInTheDocument();
    expect(within(page).queryByRole('button', { name: /Approve/ })).not.toBeInTheDocument();
  });

  it('acknowledges a handover and then waits for the rider', async () => {
    const user = userEvent.setup();
    await renderApp(orderPath(7), { persona: 'owner-multi' });
    expect(await screen.findByText(/Fixture Rider A is assigned/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Acknowledge handover' }));
    await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Acknowledge handover' }));
    expect(await screen.findByText(/Handover recorded\. Waiting for Fixture Rider A to confirm pickup/)).toBeInTheDocument();
    expect(await screen.findByText(/^Waiting for Fixture Rider A to confirm pickup before/)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Acknowledge handover' })).not.toBeInTheDocument();
  });

  it('an order of another store is not available', async () => {
    await renderApp(orderPath(14), { persona: 'owner-multi' });
    expect(await screen.findByText('This order is not available')).toBeInTheDocument();
  });

  it('Escape closes an action dialog and returns focus to its button', async () => {
    const user = userEvent.setup();
    await renderApp(orderPath(1), { persona: 'owner-multi' });
    const opener = await screen.findByRole('button', { name: 'Confirm order' });
    await user.click(opener);
    await user.keyboard('{Escape}');
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    expect(opener).toHaveFocus();
  });
});

describe('orders page redesign & thumbnails', () => {
  it('shows all five order summary KPIs from server metrics without invented percentages', async () => {
    await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    await screen.findByRole('table', { name: 'Orders' });

    const kpi = (name: string) => screen.getByRole('region', { name });
    expect(kpi('Total orders')).toHaveTextContent('22');
    expect(kpi('New orders')).toHaveTextContent('5');
    expect(kpi('Orders requiring action')).toHaveTextContent('11');
    expect(kpi('Orders requiring action')).toHaveTextContent('2 cancellation requests');
    expect(kpi('Delivered orders')).toHaveTextContent('5');
    expect(kpi('Cancelled orders')).toHaveTextContent('2');
    expect(document.body).not.toHaveTextContent(/[+−-]\d+(\.\d+)?%/);
  });

  it('shows product names, synthetic thumbnails, and dot-plus-label statuses in the Orders table', async () => {
    await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    const table = await screen.findByRole('table', { name: 'Orders' });

    expect((await within(table).findAllByText('Chanderi dupatta')).length).toBeGreaterThanOrEqual(2);
    expect(within(table).getByText('Block-print shirt')).toBeInTheDocument();
    await waitFor(() => {
      expect(table.querySelectorAll('img.thumb__img').length).toBeGreaterThanOrEqual(11);
    });
    expect(table.querySelectorAll('.ord-dot')).toHaveLength(20);
    expect(table.querySelectorAll('.badge')).toHaveLength(0);
  });

  it('filters by date range, validates invalid search input, and clears active chips', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    await screen.findByRole('table', { name: 'Orders' });

    await user.selectOptions(screen.getByLabelText('Date'), '24h');
    await waitFor(() => {
      expect(router.state.location.search).toBe('?range=24h');
    });
    expect(await screen.findByText(/Showing 15 orders in last 24 hours/)).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Clear all' }));
    expect(await screen.findByText('Showing 20 of 22 orders')).toBeInTheDocument();

    await user.type(screen.getByLabelText('Search by order reference'), 'invalid query!{enter}');
    expect(await screen.findByRole('alert')).toHaveTextContent('Use letters, numbers, and hyphens only');
  });

  it('supports inline order advancement from the Orders table via the confirmation dialog', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${STORE}/orders`, { persona: 'owner-multi' });
    await screen.findByRole('table', { name: 'Orders' });

    const confirmBtn = await screen.findByRole('button', { name: 'Confirm MY-20261112-FX01' });
    await user.click(confirmBtn);
    const dialog = screen.getByRole('dialog', { name: 'Confirm order' });
    await user.type(within(dialog).getByLabelText(/Note for the order history/), 'Quick confirm from list');
    await user.click(within(dialog).getByRole('button', { name: 'Confirm order' }));

    expect(await screen.findByText('MY-20261112-FX01 is now “Confirmed”.')).toBeInTheDocument();
    expect(await screen.findByRole('button', { name: 'Pack MY-20261112-FX01' })).toBeInTheDocument();
  });

  it('renders product thumbnails and fallback tiles cleanly in order detail ItemsPanel', async () => {
    await renderApp(orderPath(2), { persona: 'owner-multi' });
    const itemsTable = await screen.findByRole('table', { name: 'Items in this order' });

    await waitFor(() => {
      expect(itemsTable.querySelectorAll('.thumb--loading')).toHaveLength(0);
    });
    expect(itemsTable.querySelectorAll('img.thumb__img')).toHaveLength(1);
    expect(itemsTable.querySelectorAll('.thumb--placeholder')).toHaveLength(2);
  });
});
