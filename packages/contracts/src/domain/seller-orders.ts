/**
 * Seller order read models and action results (Stage S1B-3).
 *
 * Two kinds of server contract meet here:
 * - LOCAL PROPOSALS (011–023, on hold, not hosted): the states, transitions and
 *   JSON results below are copied from that SQL. See `rpc/seller-orders.ts`.
 * - PROPOSED (no SQL): `seller_orders_list` and `seller_order_details`
 *   (S0 §7.6, Proposal 029). Their shapes are defined here for the first time.
 *
 * Personal data: the seller views carry no recipient name, phone or street
 * address, and no rider phone (design summary A8).
 */
import { z } from 'zod';
import {
  AssignmentIdSchema,
  CancellationRequestIdSchema,
  HandoverIdSchema,
  OrderEventIdSchema,
  OrderIdSchema,
  OrderItemIdSchema,
  OrderReferenceSchema,
  ProductIdSchema,
  StoreIdSchema,
  TimestampSchema,
  VariantIdSchema,
} from './ids';
import { PaiseSchema, PositivePaiseSchema } from './money';
import {
  CancellationActorSchema,
  ORDER_STATUSES,
  OrderEventStatusSchema,
  OrderStatusSchema,
  PaymentMethodSchema,
  PaymentStatusSchema,
  SellerOrderSummarySchema,
  type OrderStatus,
} from './orders';

/* ------------------------------------------------------------------ */
/* Enumerations copied from SQL check constraints                      */
/* ------------------------------------------------------------------ */

/** `order_status_events.actor_type` (Proposal 011). */
export const ORDER_ACTOR_TYPES = ['customer', 'seller', 'delivery_partner', 'system', 'admin'] as const;
export const OrderActorTypeSchema = z.enum(ORDER_ACTOR_TYPES);
export type OrderActorType = z.infer<typeof OrderActorTypeSchema>;

/** `order_cancellation_requests.status` (Proposal 011). */
export const CANCELLATION_REQUEST_STATUSES = ['pending', 'approved', 'rejected', 'escalated'] as const;
export const CancellationRequestStatusSchema = z.enum(CANCELLATION_REQUEST_STATUSES);
export type CancellationRequestStatus = z.infer<typeof CancellationRequestStatusSchema>;

/** `delivery_assignments.status` (Proposal 011). */
export const ASSIGNMENT_STATUSES = ['broadcast', 'assigned', 'declined', 'completed', 'revoked'] as const;
export const AssignmentStatusSchema = z.enum(ASSIGNMENT_STATUSES);
export type AssignmentStatus = z.infer<typeof AssignmentStatusSchema>;

/** `orders_private.delivery_handover_requests.status` (Proposal 018). */
export const HANDOVER_STATUSES = ['pending', 'consumed', 'expired', 'revoked'] as const;
export const HandoverStatusSchema = z.enum(HANDOVER_STATUSES);
export type HandoverStatus = z.infer<typeof HandoverStatusSchema>;

/** Seller fulfilment targets accepted by `seller_advance_order_status` (Proposal 014/020). */
export const SELLER_ADVANCE_TARGETS = ['confirmed', 'packing', 'ready_for_delivery'] as const;
export const SellerAdvanceTargetSchema = z.enum(SELLER_ADVANCE_TARGETS);
export type SellerAdvanceTarget = z.infer<typeof SellerAdvanceTargetSchema>;

/** Where each target may be reached from. No skipping, no going back (Proposal 014). */
export const ADVANCE_FROM: Readonly<Record<SellerAdvanceTarget, OrderStatus>> = {
  confirmed: 'placed',
  packing: 'confirmed',
  ready_for_delivery: 'packing',
};

/** Statuses in which `order_cancel_by_seller` may cancel (Proposal 013). */
export const SELLER_CANCELLABLE_STATUSES = ['placed', 'confirmed', 'packing'] as const satisfies readonly OrderStatus[];

/** `p_decision` values accepted by `order_cancellation_review` (Proposal 013, canonical spelling). */
export const CANCELLATION_DECISIONS = ['approve', 'reject', 'escalate'] as const;
export const CancellationDecisionSchema = z.enum(CANCELLATION_DECISIONS);
export type CancellationDecision = z.infer<typeof CancellationDecisionSchema>;

/** Handover acknowledgement validity (Proposal 018: `t + interval '5 minutes'`). */
export const HANDOVER_VALIDITY_MINUTES = 5;

/** Text limits from the SQL checks. */
export const ORDER_NOTES_MAX = 500;
export const CANCELLATION_REASON_MIN = 3;
export const CANCELLATION_REASON_MAX = 500;

/* ------------------------------------------------------------------ */
/* Seller actions                                                      */
/* ------------------------------------------------------------------ */

export const SELLER_ORDER_ACTIONS = [
  'confirm',
  'pack',
  'mark_ready',
  'cancel',
  'review_cancellation',
  'acknowledge_handover',
] as const;
export const SellerOrderActionSchema = z.enum(SELLER_ORDER_ACTIONS);
export type SellerOrderAction = z.infer<typeof SellerOrderActionSchema>;

/* ------------------------------------------------------------------ */
/* Queue (PROPOSED seller_orders_list, keyset on placed_at, id)        */
/* ------------------------------------------------------------------ */

export const ORDER_STATUS_FILTERS = ['all', ...ORDER_STATUSES] as const;
export const OrderStatusFilterSchema = z.enum(ORDER_STATUS_FILTERS);
export type OrderStatusFilter = z.infer<typeof OrderStatusFilterSchema>;

export const ORDER_PAYMENT_FILTERS = ['all', 'cash_on_delivery', 'online'] as const;
export const OrderPaymentFilterSchema = z.enum(ORDER_PAYMENT_FILTERS);
export type OrderPaymentFilter = z.infer<typeof OrderPaymentFilterSchema>;

export const ORDER_SORTS = ['newest', 'oldest'] as const;
export const OrderSortSchema = z.enum(ORDER_SORTS);
export type OrderSort = z.infer<typeof OrderSortSchema>;

export const ORDER_PAGE_SIZE_MIN = 10;
export const ORDER_PAGE_SIZE_MAX = 50;

/** Opaque keyset cursor. Only the server reads it. */
export const OrderCursorSchema = z.string().min(1).max(200);

export const SellerOrderListQuerySchema = z.object({
  status: OrderStatusFilterSchema.default('all'),
  payment: OrderPaymentFilterSchema.default('all'),
  /** Order reference fragment, such as "FX0" or "MY-20261112". */
  search: z
    .string()
    .trim()
    .max(24)
    .regex(/^[A-Za-z0-9-]*$/, 'Search by order reference')
    .default(''),
  sort: OrderSortSchema.default('newest'),
  cursor: OrderCursorSchema.nullable().default(null),
  limit: z.number().int().min(ORDER_PAGE_SIZE_MIN).max(ORDER_PAGE_SIZE_MAX).default(20),
});
export type SellerOrderListQuery = z.infer<typeof SellerOrderListQuerySchema>;

export const OrderStatusCountsSchema = z.object(
  Object.fromEntries(ORDER_STATUS_FILTERS.map((status) => [status, z.number().int().min(0)])) as Record<
    OrderStatusFilter,
    z.ZodNumber
  >,
);
export type OrderStatusCounts = z.infer<typeof OrderStatusCountsSchema>;

export const SellerOrderListPageSchema = z.object({
  items: z.array(SellerOrderSummarySchema),
  /** null when there are no more orders after this page. */
  nextCursor: OrderCursorSchema.nullable(),
  /** Counts for the status tabs, with the payment filter and search applied. */
  statusCounts: OrderStatusCountsSchema,
});
export type SellerOrderListPage = z.infer<typeof SellerOrderListPageSchema>;

/* ------------------------------------------------------------------ */
/* Detail (PROPOSED seller_order_details)                              */
/* ------------------------------------------------------------------ */

/** `order_items` snapshot (Proposal 011, 012 `format_order`). */
export const SellerOrderItemSchema = z.object({
  id: OrderItemIdSchema,
  productId: ProductIdSchema,
  variantId: VariantIdSchema.nullable(),
  name: z.string().min(1).max(160),
  size: z.string().max(40).nullable(),
  color: z.string().max(60).nullable(),
  hsnCode: z.string().regex(/^[0-9]{4,8}$/),
  quantity: z.number().int().min(1).max(10),
  unitPricePaise: PositivePaiseSchema,
  lineTotalPaise: PositivePaiseSchema,
  taxPaise: PaiseSchema,
});
export type SellerOrderItem = z.infer<typeof SellerOrderItemSchema>;

/** Server-computed totals. The browser displays them and never recomputes them. */
export const SellerOrderTotalsSchema = z.object({
  subtotalPaise: PaiseSchema,
  deliveryFeePaise: PaiseSchema,
  /** GST included in the prices (012 `charges.tax_included = true`). */
  taxPaise: PaiseSchema,
  cgstPaise: PaiseSchema,
  sgstPaise: PaiseSchema,
  igstPaise: PaiseSchema,
  isInterstate: z.boolean(),
  totalPayablePaise: PositivePaiseSchema,
});
export type SellerOrderTotals = z.infer<typeof SellerOrderTotalsSchema>;

export const SellerOrderPaymentSchema = z.object({
  method: PaymentMethodSchema,
  status: PaymentStatusSchema,
  amountPaise: PositivePaiseSchema,
  collectedAt: TimestampSchema.nullable(),
});
export type SellerOrderPayment = z.infer<typeof SellerOrderPaymentSchema>;

/** One `order_status_events` row. The actor's user id is not exposed. */
export const OrderStatusEventSchema = z.object({
  id: OrderEventIdSchema,
  fromStatus: OrderStatusSchema.nullable(),
  toStatus: OrderEventStatusSchema,
  actorType: OrderActorTypeSchema,
  notes: z.string().max(500).nullable(),
  createdAt: TimestampSchema,
});
export type OrderStatusEvent = z.infer<typeof OrderStatusEventSchema>;

/** Order-level cancellation outcome (`orders.cancellation_*`). */
export const OrderCancellationSchema = z.object({
  reason: z.string().min(1).max(500).nullable(),
  actor: CancellationActorSchema.nullable(),
  cancelledAt: TimestampSchema,
});
export type OrderCancellation = z.infer<typeof OrderCancellationSchema>;

/** Latest customer cancellation request (`order_cancellation_requests`). */
export const CancellationRequestSchema = z.object({
  requestId: CancellationRequestIdSchema,
  status: CancellationRequestStatusSchema,
  reason: z.string().min(3).max(500),
  reviewNotes: z.string().max(500).nullable(),
  createdAt: TimestampSchema,
  reviewedAt: TimestampSchema.nullable(),
});
export type CancellationRequest = z.infer<typeof CancellationRequestSchema>;

export const OrderDeliverySchema = z.object({
  /** Delivery area only. No recipient name, phone or street (design summary A8). */
  area: z.object({ city: z.string().min(1).max(100), postalCode: z.string().regex(/^[1-9][0-9]{5}$/) }),
  assignment: z
    .object({
      assignmentId: AssignmentIdSchema,
      status: AssignmentStatusSchema,
      /** Display name of an assigned rider. Never a phone number. */
      riderDisplayName: z.string().min(1).max(100).nullable(),
    })
    .nullable(),
  /** The caller's latest handover acknowledgement for the active assignment. */
  handover: z
    .object({
      handoverId: HandoverIdSchema,
      status: HandoverStatusSchema,
      acknowledgedAt: TimestampSchema,
      expiresAt: TimestampSchema,
    })
    .nullable(),
  pickedUpAt: TimestampSchema.nullable(),
});
export type OrderDelivery = z.infer<typeof OrderDeliverySchema>;

export const SellerOrderDetailSchema = z.object({
  orderId: OrderIdSchema,
  orderReference: OrderReferenceSchema,
  storeId: StoreIdSchema,
  status: OrderStatusSchema,
  placedAt: TimestampSchema,
  updatedAt: TimestampSchema,
  items: z.array(SellerOrderItemSchema).min(1),
  totals: SellerOrderTotalsSchema,
  payment: SellerOrderPaymentSchema,
  /** Chronological, oldest first (012 ordering). */
  events: z.array(OrderStatusEventSchema),
  cancellation: OrderCancellationSchema.nullable(),
  cancellationRequest: CancellationRequestSchema.nullable(),
  delivery: OrderDeliverySchema,
  /** Server-computed for the caller's role and the store's status (design summary A10). */
  availableActions: z.array(SellerOrderActionSchema),
});
export type SellerOrderDetail = z.infer<typeof SellerOrderDetailSchema>;

/* ------------------------------------------------------------------ */
/* Action results (camelCase views of the exact SQL JSON results)      */
/* ------------------------------------------------------------------ */

export const OrderAdvanceResultSchema = z.object({
  outcome: z.enum(['SUCCESS', 'ALREADY_IN_TARGET_STATUS']),
  orderId: OrderIdSchema,
  orderReference: OrderReferenceSchema,
  previousStatus: OrderStatusSchema,
  orderStatus: OrderStatusSchema,
  notes: z.string().nullable(),
  updatedAt: TimestampSchema,
});
export type OrderAdvanceResult = z.infer<typeof OrderAdvanceResultSchema>;

export const OrderCancelResultSchema = z.object({
  outcome: z.enum(['CANCELLED', 'ALREADY_CANCELLED']),
  orderId: OrderIdSchema,
  orderReference: OrderReferenceSchema,
  cancellationReason: z.string().nullable(),
  cancellationActor: CancellationActorSchema.nullable(),
  stockRestored: z.boolean(),
  refundEnqueued: z.boolean(),
  cancelledAt: TimestampSchema.nullable(),
});
export type OrderCancelResult = z.infer<typeof OrderCancelResultSchema>;

export const CancellationReviewResultSchema = z.object({
  outcome: z.enum(['APPROVED_AND_CANCELLED', 'REJECTED', 'ESCALATED']),
  requestId: CancellationRequestIdSchema,
  orderId: OrderIdSchema,
  orderReference: OrderReferenceSchema,
  orderStatus: OrderStatusSchema,
  requestStatus: CancellationRequestStatusSchema,
  reviewerRole: z.enum(['seller', 'admin']),
  stockRestored: z.boolean(),
  decidedAt: TimestampSchema,
});
export type CancellationReviewResult = z.infer<typeof CancellationReviewResultSchema>;

/** `REJECTED` codes returned by `acknowledge_handover` (Proposal 018). */
export const HANDOVER_REJECTION_CODES = [
  'ASSIGNMENT_INACTIVE',
  'ORDER_NOT_READY',
  'CANCELLATION_PENDING',
  'HANDOVER_ALREADY_PENDING',
  'HANDOVER_EXPIRED',
] as const;

/**
 * `code` values: a rejection code, or on an idempotent replay the stored
 * handover status (`pending`, `consumed`, `expired`, `revoked`), exactly as 018 returns it.
 */
export const HandoverCodeSchema = z.enum([...HANDOVER_REJECTION_CODES, ...HANDOVER_STATUSES]);
export type HandoverCode = z.infer<typeof HandoverCodeSchema>;

export const HandoverResultSchema = z.object({
  outcome: z.enum(['AWAITING_RIDER', 'ALREADY_PICKED_UP', 'REJECTED']),
  code: HandoverCodeSchema.nullable(),
  handoverId: HandoverIdSchema.nullable(),
  expiresAt: TimestampSchema.nullable(),
});
export type HandoverResult = z.infer<typeof HandoverResultSchema>;

/* ------------------------------------------------------------------ */
/* Display helpers                                                     */
/* ------------------------------------------------------------------ */

/** Event labels, matching 012 `format_order` wording for the extra event status. */
export const ORDER_EVENT_LABELS: Readonly<Record<z.infer<typeof OrderEventStatusSchema>, string>> = {
  placed: 'Order placed',
  confirmed: 'Confirmed',
  packing: 'Packing started',
  ready_for_delivery: 'Ready for pickup',
  out_for_delivery: 'Out for delivery',
  delivered: 'Delivered',
  cancelled: 'Cancelled',
  cancellation_requested: 'Cancellation requested',
};

export const ORDER_ACTOR_LABELS: Readonly<Record<OrderActorType, string>> = {
  customer: 'Customer',
  seller: 'Boutique',
  delivery_partner: 'Delivery partner',
  system: 'MYOON system',
  admin: 'MYOON team',
};

export function isOnlinePayment(method: z.infer<typeof PaymentMethodSchema>): boolean {
  return method !== 'cash_on_delivery';
}
