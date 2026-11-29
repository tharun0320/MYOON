import { RepositoryError, type StoreId } from '@myoon/contracts';
import { canViewAnalytics, type AnalyticsMembership } from '../domain/analytics-access';
import { buildAnalyticsReport } from '../domain/analytics-report';
import type {
  AnalyticsCatalogProduct,
  AnalyticsInventory,
  AnalyticsOrder,
  AnalyticsRepository,
} from '../domain/analytics-types';

export interface AnalyticsFixtureData {
  readonly orders: readonly AnalyticsOrder[];
  readonly catalog: readonly AnalyticsCatalogProduct[];
  readonly inventory: AnalyticsInventory;
}

interface AnalyticsFixtureAccess {
  session(): { userId: string; generation: number } | null;
  membership(userId: string, storeId: StoreId): AnalyticsMembership | null;
  waitForData(): Promise<'ready' | 'empty' | 'error' | 'slow'>;
  readStore(storeId: StoreId, empty: boolean): AnalyticsFixtureData;
  now(): Date;
}

export function createFixtureAnalyticsRepository(access: AnalyticsFixtureAccess): AnalyticsRepository {
  function authorize(userId: string, storeId: StoreId) {
    const membership = access.membership(userId, storeId);
    if (membership === null || !membership.isActive) {
      throw new RepositoryError('not_found', 'Store not found.');
    }
    if (!canViewAnalytics(membership)) {
      throw new RepositoryError('unauthorised', 'Analytics is unavailable for this store and role.');
    }
  }

  return {
    async getReport(storeId, request, signal) {
      signal?.throwIfAborted();
      const session = access.session();
      if (session === null) throw new RepositoryError('unauthenticated', 'No fixture session.');
      authorize(session.userId, storeId);

      // Capture the request before waiting. The caller can change filters or sign out mid-flight.
      const reportRequest = { ...request };
      const scenario = await access.waitForData();
      signal?.throwIfAborted();
      const current = access.session();
      if (current?.userId !== session.userId || current.generation !== session.generation) {
        throw new RepositoryError('unauthenticated', 'The fixture session changed before Analytics loaded.');
      }
      authorize(current.userId, storeId);

      const generatedAt = access.now();
      const { orders, catalog, inventory } = access.readStore(storeId, scenario === 'empty');
      return buildAnalyticsReport(orders, catalog, inventory, reportRequest, generatedAt);
    },
  };
}
