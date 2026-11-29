/**
 * Seller order RPC contracts (Stage S1B-3).
 *
 * LOCAL PROPOSALS — written in customer_app/supabase/proposals, verified locally only,
 * part of `orders_stage3_v1` which is ON HOLD. None exist on hosted Supabase:
 *   order_seller_advance_status, order_confirm, order_pack, order_ready_for_delivery (014, engine redefined in 020)
 *   order_cancel_by_seller (013, cancellation core redefined in 021)
 *   order_cancellation_review (013)
 *   order_acknowledge_handover (018)
 * Parameter names, accepted values and JSON result keys below are copied from that SQL.
 *
 * PROPOSED — no SQL exists (S0 §7.6, Proposal 029):
 *   seller_orders_list, seller_order_details
 *
 * Only `order_acknowledge_handover` takes a request id. The other mutations are idempotent
 * through server state (ALREADY_IN_TARGET_STATUS, ALREADY_CANCELLED, "already decided").
 */
import { z } from 'zod';
import {
  AssignmentIdSchema,
  CancellationRequestIdSchema,
  HandoverIdSchema,
  OrderIdSchema,
  OrderReferenceSchema,
  RequestIdSchema,
  StoreIdSchema,
  TimestampSchema,
  UserIdSchema,
} from '../domain/ids';
import { CancellationActorSchema, OrderStatusSchema } from '../domain/orders';
import {
  CANCELLATION_REASON_MAX,
  CANCELLATION_REASON_MIN,
  CancellationDecisionSchema,
  HandoverCodeSchema,
  ORDER_NOTES_MAX,
  OrderCursorSchema,
  OrderPaymentFilterSchema,
  OrderSortSchema,
  OrderStatusFilterSchema,
  SellerAdvanceTargetSchema,
  SellerOrderDetailSchema,
  SellerOrderListPageSchema,
  type CancellationReviewResult,
  type HandoverResult,
  type OrderAdvanceResult,
  type OrderCancelResult,
} from '../domain/seller-orders';
import { RepositoryError, repositoryErrorFromSqlState } from '../errors/repository-error';

const notes = z.string().max(ORDER_NOTES_MAX).nullable().optional();

/* ------------------------------------------------------------------ */
/* Local proposal RPCs: parameters                                     */
/* ------------------------------------------------------------------ */

export const LocalOrderRpcParams = {
  order_seller_advance_status: z.object({ p_order_id: OrderIdSchema, p_target_status: SellerAdvanceTargetSchema, p_notes: notes }),
  order_confirm: z.object({ p_order_id: OrderIdSchema, p_notes: notes }),
  order_pack: z.object({ p_order_id: OrderIdSchema, p_notes: notes }),
  order_ready_for_delivery: z.object({ p_order_id: OrderIdSchema, p_notes: notes }),
  order_cancel_by_seller: z.object({
    p_order_id: OrderIdSchema,
    p_reason: z.string().trim().min(CANCELLATION_REASON_MIN).max(CANCELLATION_REASON_MAX),
  }),
  order_cancellation_review: z.object({
    p_request_id: CancellationRequestIdSchema,
    p_decision: CancellationDecisionSchema,
    p_review_notes: notes,
  }),
  order_acknowledge_handover: z.object({
    p_order_id: OrderIdSchema,
    p_assignment_id: AssignmentIdSchema,
    p_request_id: RequestIdSchema,
  }),
} as const;

/* ------------------------------------------------------------------ */
/* Local proposal RPCs: JSON results, keys exactly as the SQL builds them */
/* ------------------------------------------------------------------ */

/** `seller_advance_order_status` (020). `notes` on SUCCESS, `message` on ALREADY_IN_TARGET_STATUS. */
export const AdvanceRpcResultSchema = z.object({
  status: z.enum(['SUCCESS', 'ALREADY_IN_TARGET_STATUS']),
  order_id: OrderIdSchema,
  order_reference: OrderReferenceSchema,
  previous_status: OrderStatusSchema,
  order_status: OrderStatusSchema,
  notes: z.string().optional(),
  message: z.string().optional(),
  updated_at: TimestampSchema,
});

/** `apply_order_cancellation` (021) via `seller_cancel_order` (013). */
export const CancelRpcResultSchema = z.object({
  status: z.enum(['CANCELLED', 'ALREADY_CANCELLED']),
  order_id: OrderIdSchema,
  order_reference: OrderReferenceSchema,
  order_status: z.literal('cancelled'),
  cancellation_reason: z.string().nullable(),
  cancellation_actor: CancellationActorSchema.nullable(),
  stock_restored: z.boolean(),
  refund_enqueued: z.boolean().optional(),
  cancelled_at: TimestampSchema.nullable(),
});

/** `review_cancellation_request` (013): three result shapes. */
export const ReviewRpcResultSchema = z.discriminatedUnion('status', [
  z.object({
    status: z.literal('APPROVED_AND_CANCELLED'),
    request_id: CancellationRequestIdSchema,
    order_id: OrderIdSchema,
    order_reference: OrderReferenceSchema,
    order_status: z.literal('cancelled'),
    stock_restored: z.boolean(),
    reviewed_by: UserIdSchema,
    reviewer_role: z.enum(['seller', 'admin']),
    reviewed_at: TimestampSchema,
  }),
  z.object({
    status: z.literal('REJECTED'),
    request_id: CancellationRequestIdSchema,
    order_id: OrderIdSchema,
    order_reference: OrderReferenceSchema,
    order_status: OrderStatusSchema,
    request_status: z.literal('rejected'),
    reviewed_by: UserIdSchema,
    reviewer_role: z.enum(['seller', 'admin']),
    reviewed_at: TimestampSchema,
  }),
  z.object({
    status: z.literal('ESCALATED'),
    request_id: CancellationRequestIdSchema,
    order_id: OrderIdSchema,
    order_reference: OrderReferenceSchema,
    order_status: OrderStatusSchema,
    request_status: z.literal('escalated'),
    escalated_by: UserIdSchema,
    reviewer_role: z.enum(['seller', 'admin']),
    escalated_at: TimestampSchema,
  }),
]);

/** `acknowledge_handover` (018). Keys vary by path; all but `status` are optional. */
export const HandoverRpcResultSchema = z.object({
  status: z.enum(['AWAITING_RIDER', 'ALREADY_PICKED_UP', 'REJECTED']),
  code: HandoverCodeSchema.optional(),
  handover_id: HandoverIdSchema.optional(),
  assignment_id: AssignmentIdSchema.optional(),
  expires_at: TimestampSchema.optional(),
});

export function toAdvanceResult(raw: unknown): OrderAdvanceResult {
  const r = AdvanceRpcResultSchema.parse(raw);
  return {
    outcome: r.status,
    orderId: r.order_id,
    orderReference: r.order_reference,
    previousStatus: r.previous_status,
    orderStatus: r.order_status,
    notes: r.notes ?? null,
    updatedAt: r.updated_at,
  };
}

export function toCancelResult(raw: unknown): OrderCancelResult {
  const r = CancelRpcResultSchema.parse(raw);
  return {
    outcome: r.status,
    orderId: r.order_id,
    orderReference: r.order_reference,
    cancellationReason: r.cancellation_reason,
    cancellationActor: r.cancellation_actor,
    stockRestored: r.stock_restored,
    refundEnqueued: r.refund_enqueued ?? false,
    cancelledAt: r.cancelled_at,
  };
}

export function toReviewResult(raw: unknown): CancellationReviewResult {
  const r = ReviewRpcResultSchema.parse(raw);
  switch (r.status) {
    case 'APPROVED_AND_CANCELLED':
      return {
        outcome: r.status,
        requestId: r.request_id,
        orderId: r.order_id,
        orderReference: r.order_reference,
        orderStatus: r.order_status,
        requestStatus: 'approved',
        reviewerRole: r.reviewer_role,
        stockRestored: r.stock_restored,
        decidedAt: r.reviewed_at,
      };
    case 'REJECTED':
      return {
        outcome: r.status,
        requestId: r.request_id,
        orderId: r.order_id,
        orderReference: r.order_reference,
        orderStatus: r.order_status,
        requestStatus: r.request_status,
        reviewerRole: r.reviewer_role,
        stockRestored: false,
        decidedAt: r.reviewed_at,
      };
    case 'ESCALATED':
      return {
        outcome: r.status,
        requestId: r.request_id,
        orderId: r.order_id,
        orderReference: r.order_reference,
        orderStatus: r.order_status,
        requestStatus: r.request_status,
        reviewerRole: r.reviewer_role,
        stockRestored: false,
        decidedAt: r.escalated_at,
      };
  }
}

export function toHandoverResult(raw: unknown): HandoverResult {
  const r = HandoverRpcResultSchema.parse(raw);
  return { outcome: r.status, code: r.code ?? null, handoverId: r.handover_id ?? null, expiresAt: r.expires_at ?? null };
}

/* ------------------------------------------------------------------ */
/* PROPOSED read RPCs (Proposal 029, no SQL)                           */
/* ------------------------------------------------------------------ */

export const SellerOrderReadRpc = {
  seller_orders_list: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_status: OrderStatusFilterSchema,
      p_payment: OrderPaymentFilterSchema,
      p_search: z.string().max(24),
      p_sort: OrderSortSchema,
      p_cursor: OrderCursorSchema.nullable(),
      p_limit: z.number().int().min(10).max(50),
    }),
    returns: SellerOrderListPageSchema,
  },
  seller_order_details: {
    params: z.object({ p_order_id: OrderIdSchema }),
    /** `order: null` for an unknown or foreign order, like 012 `order_details`. */
    returns: z.object({ order: SellerOrderDetailSchema.nullable() }),
  },
} as const;

/* ------------------------------------------------------------------ */
/* Typed error mapping                                                 */
/* ------------------------------------------------------------------ */

/**
 * Machine codes for order errors.
 * `sql`: carried today as `detail = 'MYOON_BUSINESS:<CODE>'` (020).
 * `proposed`: the SQL raises 22023 with a message only. The backend must add the detail.
 */
export const ORDER_ERROR_CODES = {
  INVALID_TRANSITION: 'sql',
  ORDER_CANCELLED: 'sql',
  ORDER_DELIVERED: 'sql',
  CANCELLATION_PENDING: 'sql',
  REQUEST_ALREADY_DECIDED: 'proposed',
  REQUEST_ALREADY_ESCALATED: 'proposed',
  CANCELLATION_NOT_ALLOWED: 'proposed',
  PAYMENT_ALREADY_COLLECTED: 'proposed',
  REASON_TOO_SHORT: 'proposed',
  HANDOVER_REQUEST_REUSED: 'proposed',
} as const;
export type OrderErrorCode = keyof typeof ORDER_ERROR_CODES;

const BUSINESS_PREFIX = 'MYOON_BUSINESS:';

export function businessCodeFromDetail(detail: string | null | undefined): OrderErrorCode | null {
  if (detail === null || detail === undefined || !detail.startsWith(BUSINESS_PREFIX)) return null;
  const code = detail.slice(BUSINESS_PREFIX.length);
  return code in ORDER_ERROR_CODES ? (code as OrderErrorCode) : null;
}

/**
 * PostgREST error → RepositoryError for order RPCs.
 * 55000 + MYOON_BUSINESS detail → business_rule with the code. Other SQLSTATEs use the shared mapping.
 */
export function orderErrorFromPostgrest(error: { code: string; message: string; details?: string | null }): RepositoryError {
  const code = businessCodeFromDetail(error.details);
  if (code !== null) {
    return new RepositoryError('business_rule', error.message, { sqlState: error.code, code, retryable: false });
  }
  return repositoryErrorFromSqlState(error.code, error.message);
}
