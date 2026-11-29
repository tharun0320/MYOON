import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createFixtureRepositories } from '../../fixtures';
import { renderApp } from '../../test/render-app';

describe('Phase 9 Payments & Settlements UI (/s/:storeId/payments)', () => {
  it('renders Owner summary cards, Option A Pending MYOON policy labels, masked bank summary, and zero rounded status pills', async () => {
    const user = userEvent.setup();
    const { container } = await renderApp('/s/devfx-indigo-loom/payments', { persona: 'owner-multi' });

    expect(await screen.findByRole('heading', { level: 1, name: 'Payments & settlements' })).toBeInTheDocument();
    expect(screen.getByTestId('payments-fixture-note')).toBeInTheDocument();
    expect(await screen.findByTestId('payments-summary-cards')).toHaveTextContent('Pending MYOON policy');
    expect(screen.getByTestId('payout-bank-card')).toHaveTextContent('•••• 3456');

    // Never display 10% commission or payout action controls
    expect(document.body.textContent).not.toContain('10%');
    expect(screen.queryByRole('button', { name: /Withdraw money|Request payout|Change bank account|Verify bank/i })).not.toBeInTheDocument();
    expect(container.querySelectorAll('.badge')).toHaveLength(0);

    // Filter to cancellation refunds and inspect TransactionBreakdownDialog
    await user.selectOptions(screen.getByLabelText('Type'), 'cancellation_refund');
    const table = await screen.findByTestId('transactions-desktop-table');
    expect(within(table).getByText('Cancellation refund')).toBeInTheDocument();

    const breakdownButtons = within(table).getAllByRole('button', { name: 'View breakdown' });
    const firstBtn = breakdownButtons[0];
    if (firstBtn === undefined) throw new Error('Expected View breakdown button');
    await user.click(firstBtn);

    const dialog = await screen.findByTestId('transaction-breakdown-dialog');
    expect(within(dialog).getAllByText('Pending MYOON policy', { exact: false }).length).toBeGreaterThanOrEqual(5);
    expect(within(dialog).getByText(/Cancellation-related refund/)).toBeInTheDocument();
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await waitFor(() => {
      expect(screen.queryByTestId('transaction-breakdown-dialog')).not.toBeInTheDocument();
    });
  });

  it('navigates between Settlements tab and SettlementDetailPage showing full §8 breakdown', async () => {
    const user = userEvent.setup();
    await renderApp('/s/devfx-indigo-loom/payments', { persona: 'owner-multi' });

    await user.click(await screen.findByRole('tab', { name: 'Settlements' }));
    const stlTable = await screen.findByTestId('settlements-desktop-table');
    expect(within(stlTable).getByText('STL-FX-INDIGO-OPEN')).toBeInTheDocument();

    const [firstLink] = within(stlTable).getAllByRole('link', { name: 'View statement' });
    if (firstLink === undefined) throw new Error('Expected View statement link');
    await user.click(firstLink);

    expect(await screen.findByRole('heading', { level: 1, name: 'STL-FX-INDIGO-OPEN' })).toBeInTheDocument();
    expect(screen.getByText('Uncalculated — Pending MYOON policy')).toBeInTheDocument();
    expect(screen.getByText(/•••• 3456/)).toBeInTheDocument();
    expect(screen.getByRole('heading', { level: 2, name: 'Financial breakdown' })).toBeInTheDocument();
  });

  it('denies Manager and Staff direct access, hides nav item, and preserves Manager dashboard Delivered sales', async () => {
    // Manager on devfx-kora-threads
    const manager = await renderApp('/s/devfx-kora-threads/payments', { persona: 'owner-multi' });
    expect(await screen.findByTestId('payments-role-denied')).toBeInTheDocument();
    expect(screen.getByText('Your role cannot open payments and settlements for this store')).toBeInTheDocument();
    const mgrNav = screen.getAllByRole('navigation', { name: 'Store sections' })[0];
    if (mgrNav === undefined) throw new Error('missing nav');
    expect(within(mgrNav).queryByRole('link', { name: /Payments/ })).not.toBeInTheDocument();
    // Preserves Manager dashboard Delivered sales
    await manager.router.navigate('/s/devfx-kora-threads');
    expect(await screen.findByRole('region', { name: 'Delivered sales' })).toBeInTheDocument();
    manager.unmount();

    // Staff on devfx-indigo-loom
    const staff = await renderApp('/s/devfx-indigo-loom/payments', { persona: 'staff-single' });
    expect(await screen.findByTestId('payments-role-denied')).toBeInTheDocument();
    const staffNav = screen.getAllByRole('navigation', { name: 'Store sections' })[0];
    if (staffNav === undefined) throw new Error('missing nav');
    expect(within(staffNav).queryByRole('link', { name: /Payments/ })).not.toBeInTheDocument();
    staff.unmount();

    // Pending store owner on devfx-sutra-lane
    await renderApp('/s/devfx-sutra-lane/payments', { persona: 'owner-multi' });
    expect(await screen.findByTestId('payments-preapproval-state')).toBeInTheDocument();
  });

  it('shows read-only historical view for suspended store Owner and closes modal + isolates cache on store switch', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp('/s/devfx-indigo-loom/payments', { persona: 'owner-multi' });
    const table = await screen.findByTestId('transactions-desktop-table');
    const firstBtn = within(table).getAllByRole('button', { name: 'View breakdown' })[0];
    if (firstBtn === undefined) throw new Error('Expected View breakdown button');
    await user.click(firstBtn);
    expect(await screen.findByTestId('transaction-breakdown-dialog')).toBeInTheDocument();

    // Switch to suspended Mira Handloom
    await router.navigate('/s/devfx-mira-handloom/payments');
    await waitFor(() => {
      expect(screen.queryByTestId('transaction-breakdown-dialog')).not.toBeInTheDocument();
    });
    expect(await screen.findByTestId('payments-suspended-alert')).toBeInTheDocument();
    expect(await screen.findByTestId('payout-bank-card')).toHaveTextContent('•••• 7821');
    // No Indigo Loom bank data leaks
    expect(screen.getByTestId('payout-bank-card')).not.toHaveTextContent('•••• 3456');

    // Switch to Manager store Kora Threads -> immediately denied without showing Mira data
    await router.navigate('/s/devfx-kora-threads/payments');
    expect(await screen.findByTestId('payments-role-denied')).toBeInTheDocument();
    expect(screen.queryByTestId('payments-suspended-alert')).not.toBeInTheDocument();
  });

  it('ignores delayed responses from a previously opened store after switching stores mid-flight', async () => {
    const baseRepos = createFixtureRepositories({ latencyMs: 0 });
    await baseRepos.fixtureControls?.startSession('owner-multi');

    let releaseIndigo!: () => void;
    const indigoGate = new Promise<void>((resolve) => {
      releaseIndigo = resolve;
    });

    const delayedRepos = {
      ...baseRepos,
      payments: {
        ...baseRepos.payments,
        async getOverview(storeId: Parameters<typeof baseRepos.payments.getOverview>[0]) {
          if (storeId === 'devfx-indigo-loom') {
            await indigoGate;
          }
          return baseRepos.payments.getOverview(storeId);
        },
      },
    };

    const { router } = await renderApp('/s/devfx-indigo-loom/payments', { repositories: delayedRepos });
    expect(await screen.findByRole('heading', { level: 1, name: 'Payments & settlements' })).toBeInTheDocument();

    // Switch to Mira Handloom while Indigo Loom overview response is still in flight
    await router.navigate('/s/devfx-mira-handloom/payments');
    expect(await screen.findByTestId('payments-suspended-alert')).toBeInTheDocument();
    expect(await screen.findByTestId('payout-bank-card')).toHaveTextContent('•••• 7821');

    // Now resolve the delayed Indigo Loom request; UI must keep Mira Handloom and never flash •••• 3456
    releaseIndigo();
    await waitFor(() => {
      expect(screen.getByTestId('payout-bank-card')).toHaveTextContent('•••• 7821');
      expect(screen.getByTestId('payout-bank-card')).not.toHaveTextContent('•••• 3456');
    });
  });
});
