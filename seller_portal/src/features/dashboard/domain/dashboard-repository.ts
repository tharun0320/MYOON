import type { SellerDashboardSummary, StoreId } from '@myoon/contracts';

/**
 * Backed later by the PROPOSED `seller_dashboard_summary(store_id, from, to)`
 * RPC (Proposal 029). The store id is only a selector: the server verifies
 * membership and returns not-found for a store the caller does not belong to.
 * Revenue is omitted by the server for roles without `dashboard.view_revenue`.
 */
export interface SellerDashboardRepository {
  getSummary(storeId: StoreId): Promise<SellerDashboardSummary>;
}
