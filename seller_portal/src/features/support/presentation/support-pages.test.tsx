import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { RepositoryError, SellerContextSchema, type StoreStaffRole, type StoreStatus } from '@myoon/contracts';
import { MemoryRouter, Route, Routes } from 'react-router';
import { expect, it, vi } from 'vitest';
import { AppProviders } from '../../../app/App';
import { FixtureBanner } from '../../../app/layout/FixtureBanner';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { ActiveStoreContext, createActiveStore, type ActiveStore } from '../../stores/active-store';
import type { SupportTicket } from '../domain/support-types';
import { NewSupportTicketPage } from './NewSupportTicketPage';
import { SupportPage } from './SupportPage';
import { SupportTicketPage } from './SupportTicketPage';

const OWNER = '00000000-0000-4000-8000-000000000001';
const OTHER_ACCOUNT = '00000000-0000-4000-8000-000000000002';

function storeScope(role: StoreStaffRole = 'owner', status: StoreStatus = 'approved', userId = OWNER) {
  const context = SellerContextSchema.parse({
    userId,
    application: null,
    memberships: [{
      storeId: 'devfx-indigo-loom', role, storeName: 'Indigo Loom Studio', storeStatus: status, isActive: true,
      joinedAt: '2026-11-25T00:00:00Z',
    }],
  });
  const membership = context.memberships[0];
  if (membership === undefined) throw new Error('Missing support test membership');
  return createActiveStore({ userId: context.userId, displayLabel: 'Fixture', kind: 'fixture' }, context, membership);
}

function tree(scope: ActiveStore, repositories = createNotConfiguredRepositories(), location = scope.basePath + '/support') {
  return (
    <AppProviders repositories={repositories}>
      <MemoryRouter initialEntries={[location]}>
        <ActiveStoreContext value={scope}>
          <Routes>
            <Route path="/s/:storeId/support" element={<SupportPage />} />
            <Route path="/s/:storeId/support/new" element={<NewSupportTicketPage />} />
            <Route path="/s/:storeId/support/:ticketId" element={<p>Opened created ticket</p>} />
          </Routes>
        </ActiveStoreContext>
      </MemoryRouter>
    </AppProviders>
  );
}

it('matches help by article content and clears a no-results search', async () => {
  render(tree(storeScope()));
  const search = screen.getByRole('searchbox', { name: 'Search help' });
  fireEvent.change(search, { target: { value: '   ORDER reference ' } });
  const results = await screen.findByRole('region', { name: 'Search results' });
  expect(within(results).getByText('Where can I find an order reference?')).toBeVisible();
  fireEvent.change(search, { target: { value: 'no-such-help-topic' } });
  expect(await within(results).findByText('No matching help topics')).toBeVisible();
  fireEvent.click(within(results).getByRole('button', { name: 'Clear help search' }));
  expect(search).toHaveValue('');
  expect(screen.getByRole('heading', { name: 'Popular topics' })).toBeVisible();
});

it('keeps finance guidance available to Managers while withholding finance navigation and creating tickets in production', () => {
  render(tree(storeScope('manager')));
  fireEvent.click(screen.getByText('Where can I review payments and settlements?'));
  expect(screen.queryByRole('link', { name: 'Open payments and settlements' })).toBeNull();
  expect(screen.queryByRole('link', { name: 'Create a support request' })).toBeNull();
  expect(screen.getByText('Support tickets are unavailable in this environment.')).toBeVisible();
});

it('limits a restricted Owner to account and store assistance', () => {
  const scope = storeScope('owner', 'suspended');
  const repositories = { ...createNotConfiguredRepositories(), mode: 'fixtures' as const };
  render(tree(scope, repositories, scope.basePath + '/support/new'));
  const select = screen.getByRole('combobox', { name: 'Category' });
  expect(within(select).getAllByRole('option').map((option) => option.textContent)).toEqual(['Account and store']);
  expect(screen.queryByRole('option', { name: /ownership/i })).toBeNull();
  expect(screen.queryByLabelText(/order reference/i)).toBeNull();
});

it('focuses the error summary and ties validation feedback to the missing order reference', async () => {
  const scope = storeScope();
  const repositories = { ...createNotConfiguredRepositories(), mode: 'fixtures' as const };
  render(tree(scope, repositories, scope.basePath + '/support/new'));
  fireEvent.change(screen.getByLabelText('Category'), { target: { value: 'exceptional' } });
  fireEvent.click(screen.getByRole('button', { name: 'Submit request' }));
  const reference = screen.getByRole('textbox', { name: 'Order reference' });
  expect(reference).toBeInvalid();
  expect(reference).toHaveAccessibleDescription(/order reference/i);
  expect(await screen.findByRole('alert')).toHaveFocus();
});

it('preserves a failed draft, reuses its request ID on retry, and starts a different intent for changed text', async () => {
  const scope = storeScope();
  const repositories = { ...createNotConfiguredRepositories(), mode: 'fixtures' as const };
  const create = vi.spyOn(repositories.support, 'create').mockRejectedValue(new RepositoryError('unreachable', 'Offline'));
  render(tree(scope, repositories, scope.basePath + '/support/new'));
  fillRequest();
  fireEvent.click(screen.getByRole('button', { name: 'Submit request' }));
  await screen.findByRole('alert');
  expect(screen.getByLabelText('Description')).toHaveValue('A synthetic catalogue issue.');
  fireEvent.click(screen.getByRole('button', { name: 'Submit request' }));
  await screen.findByRole('alert');
  expect(create.mock.calls[0]?.[1].requestId).toBe(create.mock.calls[1]?.[1].requestId);
  fireEvent.change(screen.getByLabelText('Description'), { target: { value: 'A different synthetic catalogue issue.' } });
  fireEvent.click(screen.getByRole('button', { name: 'Submit request' }));
  await screen.findByRole('alert');
  expect(create.mock.calls[1]?.[1].requestId).not.toBe(create.mock.calls[2]?.[1].requestId);
});

it('aborts in-flight submissions on account changes and suppresses the earlier account’s navigation', async () => {
  const scope = storeScope();
  const repositories = { ...createNotConfiguredRepositories(), mode: 'fixtures' as const };
  const result: SupportTicket = {
    id: 'synthetic-case', reference: 'CASE-123', storeId: scope.membership.storeId, category: 'products',
    status: 'open', subject: 'Earlier account case', description: 'Synthetic body',
    createdAt: '2026-11-25T00:00:00Z', updatedAt: '2026-11-25T00:00:00Z', timeline: [],
  };
  let finish!: (result: SupportTicket) => void;
  const create = vi.spyOn(repositories.support, 'create').mockImplementation(() => new Promise((resolve) => {
    finish = resolve;
  }));
  const location = scope.basePath + '/support/new';
  const { rerender } = render(tree(scope, repositories, location));
  fillRequest();
  const submit = screen.getByRole('button', { name: 'Submit request' });
  fireEvent.click(submit);
  expect(submit).toBeDisabled();
  await waitFor(() => { expect(create).toHaveBeenCalledTimes(1); });
  rerender(tree(storeScope('owner', 'approved', OTHER_ACCOUNT), repositories, location));
  expect(create.mock.calls[0]?.[2]?.aborted).toBe(true);
  expect(screen.getByLabelText('Description')).toHaveValue('');
  await act(async () => { finish(result); await Promise.resolve(); });
  expect(screen.queryByText('Opened created ticket')).toBeNull();
});

it('restores the unsent reply after a failed detail refresh without showing the stale ticket during the failure', async () => {
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession('owner-multi');
  const session = await repositories.session.getSession();
  const context = await repositories.sellerContext.getContext();
  const membership = context.memberships.find((member) => member.storeId === 'devfx-indigo-loom');
  if (session === null || membership === undefined) throw new Error('Missing test session or membership');
  const scope = createActiveStore(session, context, membership);
  const list = await repositories.support.list(scope.membership.storeId, { status: 'open' });
  const ticket = list.items[0];
  if (ticket === undefined) throw new Error('Missing an open support ticket');
  const draft = 'Keep this unsent synthetic update during a refresh.';

  render(
    <AppProviders repositories={repositories}>
      <MemoryRouter initialEntries={[`${scope.basePath}/support/${ticket.id}`]}>
        <FixtureBanner />
        <ActiveStoreContext value={scope}>
          <Routes><Route path="/s/:storeId/support/:ticketId" element={<SupportTicketPage />} /></Routes>
        </ActiveStoreContext>
      </MemoryRouter>
    </AppProviders>,
  );
  fireEvent.change(await screen.findByLabelText('Your reply'), { target: { value: draft } });
  const scenario = screen.getByLabelText('Data state');
  fireEvent.change(scenario, { target: { value: 'error' } });
  expect(await screen.findByText('The ticket could not load. Try again to view it.')).toBeVisible();
  expect(screen.queryByRole('heading', { name: ticket.subject })).toBeNull();
  expect(screen.queryByLabelText('Your reply')).toBeNull();
  fireEvent.change(scenario, { target: { value: 'ready' } });
  expect(await screen.findByLabelText('Your reply')).toHaveValue(draft);
});

it('refuses ticket rows when the screen membership no longer matches the fixture repository', async () => {
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession('owner-multi');
  const session = await repositories.session.getSession();
  const context = await repositories.sellerContext.getContext();
  const membership = context.memberships.find((member) => member.storeId === 'devfx-indigo-loom');
  if (session === null || membership === undefined) throw new Error('Missing test session or membership');
  render(tree(createActiveStore(session, context, { ...membership, role: 'manager' }), repositories));
  expect(await screen.findByText('Ticket access is unavailable for your current store or account.')).toBeVisible();
  expect(screen.queryByText('Packing status question')).toBeNull();
});

function fillRequest() {
  fireEvent.change(screen.getByLabelText('Category'), { target: { value: 'products' } });
  fireEvent.change(screen.getByLabelText('Subject'), { target: { value: 'Synthetic product request' } });
  fireEvent.change(screen.getByLabelText('Description'), { target: { value: 'A synthetic catalogue issue.' } });
}
