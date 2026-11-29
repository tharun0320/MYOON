import type {
  CancellationDecision,
  CancellationReviewResult,
  HandoverResult,
  OrderAdvanceResult,
  OrderCancelResult,
  SellerAdvanceTarget,
  SellerOrderDetail,
  SellerOrderListPage,
  SellerOrderListQuery,
} from '@myoon/contracts';

/**
 * A seller accepts or escalates a customer's cancellation request; only MYOON decides against the
 * customer (owner decision, 2026-11-26). The shared contract keeps `reject` for MYOON's own tools.
 */
export const SELLER_CANCELLATION_DECISIONS = ['approve', 'escalate'] as const satisfies readonly CancellationDecision[];
export type SellerCancellationDecision = (typeof SELLER_CANCELLATION_DECISIONS)[number];

/**
 * Seller order operations (Stage S1B-3).
 *
 * Reads map to the PROPOSED `seller_orders_list` and `seller_order_details`.
 * Mutations map one-to-one to the LOCAL Orders proposals (013, 014/020, 018):
 * - advance → `order_confirm` / `order_pack` / `order_ready_for_delivery`
 * - cancel → `order_cancel_by_seller`
 * - reviewCancellation → `order_cancellation_review`
 * - acknowledgeHandover → `order_acknowledge_handover` (the only one with a request id)
 *
 * `storeId` scopes every call to the store the seller has open. The server
 * answers not-found for an order of any other store.
 */
export interface SellerOrderRepository {
  list(storeId: string, query: SellerOrderListQuery): Promise<SellerOrderListPage>;
  get(storeId: string, orderId: string): Promise<SellerOrderDetail>;
  advance(storeId: string, orderId: string, target: SellerAdvanceTarget, notes: string | null): Promise<OrderAdvanceResult>;
  cancel(storeId: string, orderId: string, reason: string): Promise<OrderCancelResult>;
  reviewCancellation(
    storeId: string,
    requestId: string,
    decision: SellerCancellationDecision,
    reviewNotes: string | null,
  ): Promise<CancellationReviewResult>;
  acknowledgeHandover(storeId: string, orderId: string, assignmentId: string, requestId: string): Promise<HandoverResult>;
}
