import { RepositoryError, StoreIdSchema, type StoreId } from '@myoon/contracts';
import { createFixtureRepositories } from '.';
import { FIXTURE_PERSONAS, FIXTURE_STORES } from './data';
import { createFixtureCatalog } from './products';
import { createFixtureOrderStore } from './orders';
import { ORDER_SEED } from './orders-seed';

const storeId = (value: string): StoreId => StoreIdSchema.parse(value);

async function signedInAs(persona: string) {
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession(persona);
  return repositories;
}

describe('fixture repositories', () => {
  it('has no session until a persona is chosen', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await expect(repositories.session.getSession()).resolves.toBeNull();
    await expect(repositories.sellerContext.getContext()).rejects.toMatchObject({ kind: 'unauthenticated' });
  });

  it('returns not-found, not forbidden, for a store the caller does not belong to', async () => {
    const repositories = await signedInAs('staff-single');
    const error: unknown = await repositories.dashboard.getSummary(storeId('devfx-kora-threads')).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(RepositoryError);
    expect((error as RepositoryError).kind).toBe('not_found');
  });

  it('omits revenue for staff and includes it for owners', async () => {
    const staff = await signedInAs('staff-single');
    expect((await staff.dashboard.getSummary(storeId('devfx-indigo-loom'))).orders.deliveredRevenuePaise).toBeNull();
    const owner = await signedInAs('owner-multi');
    expect((await owner.dashboard.getSummary(storeId('devfx-indigo-loom'))).orders.deliveredRevenuePaise).toBeGreaterThan(0);
  });

  it('simulates empty and error scenarios', async () => {
    const repositories = await signedInAs('owner-multi');
    repositories.fixtureControls?.setScenario('empty');
    const empty = await repositories.dashboard.getSummary(storeId('devfx-indigo-loom'));
    expect(empty.recentOrders).toHaveLength(0);
    expect(empty.products.total).toBe(0);
    repositories.fixtureControls?.setScenario('error');
    await expect(repositories.dashboard.getSummary(storeId('devfx-indigo-loom'))).rejects.toMatchObject({ kind: 'unreachable' });
  });

  it('forgets the session on sign-out', async () => {
    const repositories = await signedInAs('owner-multi');
    await repositories.session.signOut();
    await expect(repositories.session.getSession()).resolves.toBeNull();
  });

  it('marks every fixture store as demo and synthetic', () => {
    for (const store of FIXTURE_STORES) {
      expect(store.id.startsWith('devfx-')).toBe(true);
      expect(store.address.startsWith('Fixture address')).toBe(true);
    }
    for (const persona of FIXTURE_PERSONAS) {
      expect(persona.displayLabel.endsWith('@fixture.invalid')).toBe(true);
    }
  });

  it('carries no customer personal data in orders', () => {
    const forbidden = ['recipient', 'phone', 'mobile', 'address', 'email', 'contact', 'street', 'line1'];
    const keys = (value: unknown): string[] =>
      value !== null && typeof value === 'object'
        ? Object.entries(value).flatMap(([key, inner]) => [key, ...keys(inner)])
        : [];
    const store = createFixtureOrderStore(createFixtureCatalog(new Date()), new Date());
    for (const order of [...ORDER_SEED, ...store.records]) {
      for (const key of keys(order)) {
        expect(forbidden.some((word) => key.toLowerCase().includes(word))).toBe(false);
      }
      // No Indian mobile numbers or e-mail addresses anywhere in the values either.
      expect(JSON.stringify(order)).not.toMatch(/(?<![0-9])[6-9][0-9]{9}(?![0-9])|@/);
    }
  });
});
