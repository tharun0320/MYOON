import type { StoreId } from '@myoon/contracts';
import type {
  SellerPaymentsOverview,
  SellerSettlementDetail,
  SellerSettlementStatement,
  TransactionListPage,
  TransactionListQuery,
} from './payments-types';

/**
 * Seller-portal-only repository port for Payments & settlements (Phase 9).
 *
 * Non-fixture builds fail closed with `RepositoryError('not_configured')`.
 * Implementations must validate caller authentication, Owner membership and
 * store status (`approved` or read-only `suspended`) on every call.
 */
export interface SellerPaymentsRepository {
  getOverview(storeId: StoreId): Promise<SellerPaymentsOverview>;
  listTransactions(storeId: StoreId, query: TransactionListQuery): Promise<TransactionListPage>;
  listSettlements(storeId: StoreId): Promise<readonly SellerSettlementStatement[]>;
  getSettlementDetail(storeId: StoreId, settlementId: string): Promise<SellerSettlementDetail>;
}
