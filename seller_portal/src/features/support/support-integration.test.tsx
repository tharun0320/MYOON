import { StoreIdSchema } from '@myoon/contracts';
import { screen, within } from '@testing-library/react';
import { createNotConfiguredRepositories } from '../../app/not-configured-repositories';
import { renderApp } from '../../test/render-app';
import { createFixtureBackend, createFixtureRepositories } from '../../fixtures';

const indigo = StoreIdSchema.parse('devfx-indigo-loom');
const kora = StoreIdSchema.parse('devfx-kora-threads');
const mira = StoreIdSchema.parse('devfx-mira-handloom');
const supportPath = '/s/devfx-indigo-loom/support';
const contactRequest = {
  requestId: 'request-integration-01',
  category: 'technical',
  subject: 'Preview issue',
  description: 'The fixture shows an issue when opening a page.',
} as const;

function requireFixture<T>(value: T | undefined | null): T {
  if (value == null) throw new Error('The required fixture data is unavailable.');
  return value;
}

describe('support portal integration', () => {
  it('lets Staff open the static help route from the store navigation', async () => {
    await renderApp(supportPath, { persona: 'staff-single' });
    expect(await screen.findByRole('heading', { name: 'Help & support', level: 1 })).toBeInTheDocument();
    const nav = requireFixture(screen.getAllByRole('navigation', { name: 'Store sections' })[0]);
    expect(within(nav).getByRole('link', { name: 'Help & Support' })).toHaveAttribute('href', supportPath);
    expect(screen.queryByRole('link', { name: 'Create a support request' })).not.toBeInTheDocument();
  });

  it('keeps direct support routes behind authentication and store membership', async () => {
    const guest = await renderApp(`${supportPath}/new`);
    expect(await screen.findByText('Sign in to open the seller portal')).toBeInTheDocument();
    guest.unmount();
    await renderApp('/s/devfx-kora-threads/support/ticket-1', { persona: 'staff-single' });
    expect(await screen.findByText('This store is not available to your account')).toBeInTheDocument();
  });

  it('refuses all release support operations with the configured typed error', async () => {
    const { support } = createNotConfiguredRepositories();
    expect(support).toBeDefined();
    const requests = [
      support.list(indigo, {}),
      support.get(indigo, 'ticket-1'),
      support.create(indigo, contactRequest),
      support.reply(indigo, 'ticket-1', { requestId: 'reply-integration-01', message: 'Preview update' }),
    ];
    const settled = await Promise.allSettled(requests);
    const kinds = settled.map((result) => result.status === 'rejected' ? (result.reason as { kind: string }).kind : 'resolved');
    expect(kinds).toEqual(['not_configured', 'not_configured', 'not_configured', 'not_configured']);
  });

  it('accepts a real fixture transaction and settlement reference without returning payment data', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await requireFixture(repositories.fixtureControls).startSession('owner-multi');
    const [ledger, settlements] = await Promise.all([
      repositories.payments.listTransactions(indigo, {
        search: '', type: 'all', status: 'all', paymentMethod: 'all', dateRange: 'all', sort: 'newest', page: 1, pageSize: 10,
      }),
      repositories.payments.listSettlements(indigo),
    ]);
    const transaction = requireFixture(ledger.items[0]).transactionReference;
    const settlement = requireFixture(settlements[0]).settlementReference;
    const accepted = await Promise.all([
      repositories.support.create(indigo, {
        ...contactRequest, category: 'payments', relatedReference: { type: 'transaction', value: transaction },
      }),
      repositories.support.create(indigo, {
        ...contactRequest, requestId: 'request-integration-02', category: 'payments', relatedReference: { type: 'settlement', value: settlement },
      }),
    ]);
    expect(accepted.map((ticket) => ticket.relatedReference)).toEqual([
      { type: 'transaction', value: transaction }, { type: 'settlement', value: settlement },
    ]);
    expect(JSON.stringify(accepted)).not.toMatch(/breakdown|destinationBank|maskedAccount|collectedAmount|requesterId/);
    await expect(repositories.support.create(kora, {
      ...contactRequest, category: 'payments', relatedReference: { type: 'transaction', value: transaction },
    })).rejects.toMatchObject({ kind: 'unauthorised' });
    await expect(repositories.support.create(mira, {
      ...contactRequest, category: 'payments', relatedReference: { type: 'settlement', value: settlement },
    })).rejects.toMatchObject({ kind: 'unauthorised' });
    await expect(repositories.payments.getOverview(mira)).resolves.toMatchObject({ storeId: mira });
  });

  it('keeps created cases in the current fixture instance only', async () => {
    const fixture = createFixtureRepositories({ latencyMs: 0 });
    await requireFixture(fixture.fixtureControls).startSession('owner-multi');
    const ticket = await fixture.support.create(indigo, contactRequest);
    await expect(fixture.support.get(indigo, ticket.id)).resolves.toMatchObject({ id: ticket.id });
    const reloaded = createFixtureRepositories({ latencyMs: 0 });
    await expect(reloaded.support.get(indigo, ticket.id)).rejects.toMatchObject({ kind: 'not_found' });
  });

  it('refuses a delayed read and write when the current store membership is revoked', async () => {
    const { repositories, teamActors } = createFixtureBackend({ latencyMs: 20 });
    await requireFixture(repositories.fixtureControls).startSession('owner-multi');
    const ticket = await repositories.support.create(kora, contactRequest);
    const delayed = Promise.allSettled([
      repositories.support.get(kora, ticket.id),
      repositories.support.reply(kora, ticket.id, { requestId: 'reply-integration-02', message: 'Late synthetic reply' }),
    ]);
    teamActors.externalRemoveMember(kora, '00000000-0000-4000-8000-00000000e202');
    for (const result of await delayed) {
      if (result.status !== 'rejected') throw new Error('The revoked membership still completed a request.');
      expect(result.reason).toMatchObject({ kind: 'not_found' });
    }
  });

  it('drops a delayed same-user request after sign-out and a new sign-in', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 20 });
    const scenarios = requireFixture(repositories.fixtureControls);
    await scenarios.startSession('owner-multi');
    const delayed = repositories.support.create(indigo, contactRequest);
    const rejected = expect(delayed).rejects.toMatchObject({ kind: 'unauthenticated' });
    await repositories.session.signOut();
    await scenarios.startSession('owner-multi');
    await rejected;
    const tickets = await repositories.support.list(indigo, { search: contactRequest.subject });
    expect(tickets.items.some((ticket) => ticket.subject === contactRequest.subject)).toBe(false);
  });
});
