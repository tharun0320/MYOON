import { describe, expect, it } from 'vitest';
import { StoreIdSchema } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureBackend } from '../../../fixtures';
import { projectFixtureAnalytics } from '../../../fixtures/analytics-data';
import { createFixtureCatalog } from '../../../fixtures/products';
import type { AnalyticsRequest } from '../domain/analytics-types';

const NOW = () => new Date('2026-11-25T06:30:00Z');
const INDIGO = StoreIdSchema.parse('devfx-indigo-loom');
const KORA = StoreIdSchema.parse('devfx-kora-threads');
const MIRA = StoreIdSchema.parse('devfx-mira-handloom');
const SUTRA = StoreIdSchema.parse('devfx-sutra-lane');
const KALAM = StoreIdSchema.parse('devfx-kalam-craft-house');
const WEEK: AnalyticsRequest = { startDate: '2026-11-19', endDate: '2026-11-25', compare: true };

describe('Analytics repository', () => {
  it('allows scoped owners, managers and suspended history with aggregate-only results', async () => {
    const { repositories } = createFixtureBackend({ now: NOW, latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const indigo = await repositories.analytics.getReport(INDIGO, WEEK);
    const kora = await repositories.analytics.getReport(KORA, WEEK);
    const mira = await repositories.analytics.getReport(MIRA, WEEK);

    expect(indigo.current.metrics).toMatchObject({ totalOrders: 22, deliveredOrders: 5, cancelledOrders: 2 });
    expect(kora.current.metrics).toMatchObject({ totalOrders: 2, deliveredOrders: 1 });
    expect(mira.current.metrics).toMatchObject({ totalOrders: 2, deliveredOrders: 0, inProgressOrders: 2 });
    expect(indigo.current.actors).toMatchObject({ customer: 1, seller: 1, unknown: 0 });
    expect(indigo.products.some((product) => product.variants.some((variant) => variant.size !== null))).toBe(true);
    expect(indigo.inventory.trackedRows).toBeGreaterThan(0);
    expect(JSON.stringify(indigo)).not.toMatch(/orderId|orderReference|payment|unitPrice|lineTotal|commission|bank|settlement|sku|postalCode|quality check/i);
    expect(kora.products.map((product) => product.name)).toEqual(['Khadi Nehru jacket']);
  });

  it('denies unauthenticated, foreign, staff and pending reads before returning data', async () => {
    const { repositories } = createFixtureBackend({ now: NOW, latencyMs: 0 });
    await expect(repositories.analytics.getReport(INDIGO, WEEK)).rejects.toMatchObject({ kind: 'unauthenticated' });
    await repositories.fixtureControls?.startSession('owner-multi');
    await expect(repositories.analytics.getReport(KALAM, WEEK)).rejects.toMatchObject({ kind: 'not_found' });
    await expect(repositories.analytics.getReport(SUTRA, WEEK)).rejects.toMatchObject({ kind: 'unauthorised' });
    await repositories.fixtureControls?.startSession('staff-single');
    await expect(repositories.analytics.getReport(INDIGO, WEEK)).rejects.toMatchObject({ kind: 'unauthorised' });
  });

  it('invalidates a delayed call across sign-out and sign-in as the same user, and across another account', async () => {
    const { repositories, teamActors } = createFixtureBackend({ now: NOW, latencyMs: 35 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const staleSameUser = repositories.analytics.getReport(INDIGO, WEEK);
    const sameUserCheck = expect(staleSameUser).rejects.toMatchObject({ kind: 'unauthenticated' });
    await repositories.session.signOut();
    await repositories.fixtureControls?.startSession('owner-multi');
    await sameUserCheck;

    const staleOtherUser = repositories.analytics.getReport(KORA, WEEK);
    const otherUserCheck = expect(staleOtherUser).rejects.toMatchObject({ kind: 'unauthenticated' });
    await repositories.fixtureControls?.startSession('approved-owner');
    await otherUserCheck;
    teamActors.setStoreStatus(KALAM, 'approved');
    await expect(repositories.analytics.getReport(KALAM, WEEK)).resolves.toMatchObject({ hasHistory: false });
  });

  it('re-resolves live membership role and store lifecycle after latency', async () => {
    const { repositories, teamActors } = createFixtureBackend({ now: NOW, latencyMs: 25 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const team = await repositories.team.getTeam(KORA);
    const manager = team.members.find((member) => member.role === 'manager');
    if (manager === undefined) throw new Error('Expected the Kora manager');
    const roleRead = repositories.analytics.getReport(KORA, WEEK);
    const roleCheck = expect(roleRead).rejects.toMatchObject({ kind: 'unauthorised' });
    teamActors.externalSetMemberRole(KORA, manager.memberId, 'staff');
    await roleCheck;

    const lifecycleRead = repositories.analytics.getReport(INDIGO, WEEK);
    const lifecycleCheck = expect(lifecycleRead).rejects.toMatchObject({ kind: 'unauthorised' });
    teamActors.setStoreStatus(INDIGO, 'draft');
    await lifecycleCheck;
  });

  it('requires an active membership throughout the read', async () => {
    const { repositories, teamActors } = createFixtureBackend({ now: NOW, latencyMs: 25 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const team = await repositories.team.getTeam(KORA);
    const manager = team.members.find((member) => member.role === 'manager');
    if (manager === undefined) throw new Error('Expected the Kora manager');
    const pending = repositories.analytics.getReport(KORA, WEEK);
    const failure = expect(pending).rejects.toMatchObject({ kind: 'not_found' });
    teamActors.externalRemoveMember(KORA, manager.memberId);
    await failure;
  });

  it('honors cancellation and fails closed in a release repository', async () => {
    const { repositories } = createFixtureBackend({ now: NOW, latencyMs: 20 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const controller = new AbortController();
    const pending = repositories.analytics.getReport(INDIGO, WEEK, controller.signal);
    const failure = expect(pending).rejects.toMatchObject({ name: 'AbortError' });
    controller.abort();
    await failure;
    await expect(createNotConfiguredRepositories().analytics.getReport(INDIGO, WEEK))
      .rejects.toMatchObject({ kind: 'not_configured' });
  });

  it('preserves an unentered quantity and keeps base stock distinct from variant stock', () => {
    const product = createFixtureCatalog(NOW()).forStore(INDIGO).find(({ productId }) => productId === 'devfx-chanderi-dupatta');
    if (product === undefined) throw new Error('Expected a listed base product');
    product.content.baseStockQuantity = null;
    const unentered = projectFixtureAnalytics([], [product]).inventory;
    expect(unentered).toEqual({ knownUnits: 0, trackedRows: 0, unenteredRows: 1, low: [], out: [] });

    product.content.baseStockQuantity = 0;
    const soldOut = projectFixtureAnalytics([], [product]).inventory;
    expect(soldOut).toMatchObject({ trackedRows: 1, unenteredRows: 0, out: [{ quantity: 0, variantId: null }] });
    expect(soldOut.low).toEqual([]);

    product.content.baseStockQuantity = 3;
    const low = projectFixtureAnalytics([], [product]).inventory;
    expect(low).toMatchObject({ knownUnits: 3, low: [{ quantity: 3, variantId: null }] });
    expect(low.out).toEqual([]);
  });
});
