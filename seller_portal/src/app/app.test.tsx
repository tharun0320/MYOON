import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createNotConfiguredRepositories } from './not-configured-repositories';
import { renderApp } from '../test/render-app';

/** The store overview for `store`: the shell title, and the line under it naming the store and its open state. */
async function expectOverview(store: string) {
  expect(await screen.findByRole('heading', { level: 1, name: 'Store overview' })).toBeInTheDocument();
  expect(await screen.findByText(new RegExp(`^${store} is (open|closed) now`))).toBeInTheDocument();
}

describe('routing and guards', () => {
  it('sends a signed-out visitor from / to sign-in', async () => {
    const { router } = await renderApp('/');
    await screen.findByRole('heading', { name: 'Sign in to your store' });
    expect(router.state.location.pathname).toBe('/sign-in');
  });

  it('shows the authentication-required state on a store page without a session', async () => {
    await renderApp('/s/devfx-indigo-loom');
    expect(await screen.findByText('Sign in to open the seller portal')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Go to sign-in' })).toHaveAttribute('href', '/sign-in?returnTo=%2Fs%2Fdevfx-indigo-loom');
  });

  it('keeps the real sign-in form disabled and keeps fixture personas collapsed outside the card', async () => {
    const user = userEvent.setup();
    await renderApp('/sign-in');
    expect(await screen.findByLabelText('Mobile number')).toBeDisabled();
    expect(screen.getByRole('button', { name: 'Send code' })).toBeDisabled();
    expect(screen.getByText('Sign-in is unavailable in this preview. No verification code will be sent.')).toBeInTheDocument();
    expect(screen.getByTestId('fixture-banner')).toHaveTextContent('Fixture preview.');
    const card = screen.getByRole('region', { name: 'Sign in to your store' });
    expect(within(card).queryByRole('button', { name: /^Preview as:/ })).not.toBeInTheDocument();
    await user.click(screen.getByText('Open fixture preview'));
    expect(screen.getAllByRole('button', { name: /^Preview as:/ })).toHaveLength(8); // S1B-4B-2 added four applicant and owner personas
  });

  it('routes a multi-store owner to the store picker, then to a dashboard', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp('/sign-in');
    await user.click(await screen.findByText('Open fixture preview'));
    await user.click(await screen.findByRole('button', { name: /Preview as: Owner of several stores/ }));
    await screen.findByRole('heading', { name: 'Choose a store' });
    expect(router.state.location.pathname).toBe('/select-store');
    await user.click(screen.getByRole('link', { name: /Indigo Loom Studio/ }));
    await expectOverview('Indigo Loom Studio');
  });

  it('routes a single-store staff member straight to their dashboard', async () => {
    const { router } = await renderApp('/', { persona: 'staff-single' });
    await expectOverview('Indigo Loom Studio');
    expect(router.state.location.pathname).toBe('/s/devfx-indigo-loom');
  });

  it('routes an applicant to application status and a newcomer to apply', async () => {
    const applicant = await renderApp('/', { persona: 'applicant' });
    expect((await screen.findAllByText('Under review')).length).toBeGreaterThan(0); // badge and history (S1B-4B-2)
    expect(applicant.router.state.location.pathname).toBe('/apply/status');
    applicant.unmount();
    window.sessionStorage.clear();
    const newcomer = await renderApp('/', { persona: 'newcomer' });
    await screen.findByRole('heading', { name: 'Apply to sell on MYOON' });
    expect(newcomer.router.state.location.pathname).toBe('/apply');
  });

  it('treats a store the user does not belong to as unavailable', async () => {
    await renderApp('/s/devfx-kora-threads', { persona: 'staff-single' });
    expect(await screen.findByText('This store is not available to your account')).toBeInTheDocument();
  });

  it('treats a malformed store id as unavailable', async () => {
    await renderApp('/s/NOT%20A%20SLUG', { persona: 'staff-single' });
    expect(await screen.findByText('This store is not available to your account')).toBeInTheDocument();
  });

  it('shows not-found for unknown paths', async () => {
    await renderApp('/nowhere');
    expect(await screen.findByText('This page does not exist')).toBeInTheDocument();
  });

  it('signs out and clears cached data', async () => {
    const user = userEvent.setup();
    const { router, queryClient } = await renderApp('/s/devfx-indigo-loom', { persona: 'owner-multi' });
    await expectOverview('Indigo Loom Studio');
    const [signOutButton] = screen.getAllByRole('button', { name: 'Sign out' });
    if (signOutButton === undefined) throw new Error('missing sign-out button');
    await user.click(signOutButton);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/sign-in');
    });
    expect(queryClient.getQueryCache().findAll({ queryKey: ['dashboard'] })).toHaveLength(0);
  });
});

describe('role-based rendering (hints only)', () => {
  it('hides Team and Payments from staff navigation and shows permission denied on restricted routes', async () => {
    await renderApp('/s/devfx-indigo-loom/team', { persona: 'staff-single' });
    expect(await screen.findByText('Your role cannot open team management')).toBeInTheDocument();
    const nav = screen.getAllByRole('navigation', { name: 'Store sections' })[0];
    if (nav === undefined) throw new Error('missing nav');
    expect(within(nav).queryByRole('link', { name: /Team/ })).not.toBeInTheDocument();
    expect(within(nav).queryByRole('link', { name: /Payments/ })).not.toBeInTheDocument();
    expect(within(nav).queryByRole('link', { name: /Returns/ })).not.toBeInTheDocument();
  });

  it('shows Team management to an owner (S1B-4B-1 replaced the placeholder)', async () => {
    await renderApp('/s/devfx-indigo-loom/team', { persona: 'owner-multi' });
    expect(await screen.findByRole('heading', { level: 1, name: 'Team management' })).toBeInTheDocument();
    expect(await screen.findByTestId('team-members-panel')).toBeInTheDocument();
    expect(screen.getByTestId('invite-member-btn')).toBeInTheDocument();
  });

  it('shows read-only Team view to a manager without administrative controls', async () => {
    await renderApp('/s/devfx-kora-threads/team', { persona: 'owner-multi' });
    expect(await screen.findByTestId('team-manager-readonly-alert')).toBeInTheDocument();
    expect(screen.queryByTestId('invite-member-btn')).not.toBeInTheDocument();
  });

  it('labels the Orders backend as written but not deployed (S1B-3 replaced the placeholder)', async () => {
    await renderApp('/s/devfx-indigo-loom/orders', { persona: 'owner-multi' });
    expect(await screen.findByText(/The MYOON Orders backend is written but not deployed/)).toBeInTheDocument();
  });
});

describe('dashboard', () => {
  it('renders the overview: open state, KPIs, pipeline, recent orders, stock and products for an owner', async () => {
    await renderApp('/s/devfx-indigo-loom', { persona: 'owner-multi' });
    await expectOverview('Indigo Loom Studio');
    expect(screen.getByText(/^Indigo Loom Studio is open now/)).toBeInTheDocument();
    expect(screen.getByRole('region', { name: 'Orders requiring action' })).toHaveTextContent('11');
    expect(screen.getByRole('heading', { name: 'Order pipeline' })).toBeInTheDocument();
    expect(screen.getByRole('region', { name: 'Delivered sales' })).toBeInTheDocument();
    expect(screen.getByText('MY-20261112-FX01')).toBeInTheDocument();
    expect(screen.getByText('Stock to check')).toBeInTheDocument();
    expect(screen.getAllByText('Sold out').length).toBeGreaterThan(0);
    expect(screen.getByRole('region', { name: 'Listed products' })).toHaveTextContent('8 awaiting MYOON review');
  });

  it('hides revenue from staff', async () => {
    await renderApp('/s/devfx-indigo-loom', { persona: 'staff-single' });
    await expectOverview('Indigo Loom Studio');
    expect(screen.getByText('Sales figures are visible to owners and managers')).toBeInTheDocument();
    expect(screen.queryByText('Delivered sales')).not.toBeInTheDocument();
  });

  it('explains a pending store and withholds orders', async () => {
    await renderApp('/s/devfx-sutra-lane', { persona: 'owner-multi' });
    await expectOverview('Sutra Lane');
    expect(screen.getByText('Orders start after approval')).toBeInTheDocument();
    expect(screen.getByText(/MYOON is reviewing this store/)).toBeInTheDocument();
  });

  it('shows empty states', async () => {
    await renderApp('/s/devfx-indigo-loom', { persona: 'owner-multi', scenario: 'empty' });
    expect(await screen.findByText('No orders in the last 7 days')).toBeInTheDocument();
    expect(screen.getByText('Stock looks fine')).toBeInTheDocument();
    expect(screen.getByRole('region', { name: 'Listed products' })).toHaveTextContent('0 of 0');
  });

  it('shows an error state with retry', async () => {
    const user = userEvent.setup();
    const { repositories } = await renderApp('/s/devfx-indigo-loom', { persona: 'owner-multi', scenario: 'error' });
    expect(await screen.findByText('Could not reach MYOON')).toBeInTheDocument();
    repositories.fixtureControls?.setScenario('ready');
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    await expectOverview('Indigo Loom Studio');
  });

  it('shows a loading state first', async () => {
    await renderApp('/s/devfx-indigo-loom', { persona: 'owner-multi' });
    expect(screen.getAllByRole('status').length).toBeGreaterThan(0);
    await expectOverview('Indigo Loom Studio');
  });
});

describe('backend not configured', () => {
  it('offers no fixture personas and no fake sign-in', async () => {
    await renderApp('/sign-in', { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByText('This build has no seller backend connected.')).toBeInTheDocument();
    expect(screen.queryByText('Open fixture preview')).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /^Preview as:/ })).not.toBeInTheDocument();
    expect(screen.queryByTestId('fixture-banner')).not.toBeInTheDocument();
  });
});
