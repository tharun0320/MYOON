import { z } from 'zod';
import { OrderIdSchema, OrderReferenceSchema, StoreIdSchema, TimestampSchema } from './ids';
import { PositivePaiseSchema } from './money';

/** `orders.order_status` check constraint (Proposal 011). */
export const ORDER_STATUSES = [
  'placed',
  'confirmed',
  'packing',
  'ready_for_delivery',
  'out_for_delivery',
  'delivered',
  'cancelled',
] as const;
export const OrderStatusSchema = z.enum(ORDER_STATUSES);
export type OrderStatus = z.infer<typeof OrderStatusSchema>;

/** `order_status_events.to_status` additionally allows `cancellation_requested`. */
export const OrderEventStatusSchema = z.enum([...ORDER_STATUSES, 'cancellation_requested']);
export type OrderEventStatus = z.infer<typeof OrderEventStatusSchema>;

/** Fulfilment sequence driven by the seller (Proposal 014). */
export const SELLER_FULFILMENT_SEQUENCE = ['placed', 'confirmed', 'packing', 'ready_for_delivery'] as const;
/** Full forward sequence for display; `cancelled` is a terminal side branch. */
export const ORDER_PROGRESS_SEQUENCE = [
  'placed',
  'confirmed',
  'packing',
  'ready_for_delivery',
  'out_for_delivery',
  'delivered',
] as const satisfies readonly OrderStatus[];

export const ORDER_STATUS_LABELS: Readonly<Record<OrderStatus, string>> = {
  placed: 'New',
  confirmed: 'Confirmed',
  packing: 'Packing',
  ready_for_delivery: 'Ready for pickup',
  out_for_delivery: 'Out for delivery',
  delivered: 'Delivered',
  cancelled: 'Cancelled',
};

/** Orders the boutique still has to act on. */
export function isOrderAwaitingSeller(status: OrderStatus): boolean {
  return status === 'placed' || status === 'confirmed' || status === 'packing';
}

/**
 * `order_payments.payment_method` after Proposal 021 widened it. Proposal 011
 * alone allows only `cash_on_delivery`. Neither proposal is hosted.
 */
export const PAYMENT_METHODS = [
  'cash_on_delivery',
  'online_upi',
  'online_card',
  'online_netbanking',
  'online_wallet',
  'online_generic',
] as const;
export const PaymentMethodSchema = z.enum(PAYMENT_METHODS);
export type PaymentMethod = z.infer<typeof PaymentMethodSchema>;

/** `order_payments.payment_status` after Proposal 021 (011 has the first four). */
export const PAYMENT_STATUSES = [
  'pending_collection',
  'collected',
  'voided',
  'reconciled',
  'refund_pending',
  'refunded',
] as const;
export const PaymentStatusSchema = z.enum(PAYMENT_STATUSES);
export type PaymentStatus = z.infer<typeof PaymentStatusSchema>;

export const PAYMENT_STATUS_LABELS: Readonly<Record<PaymentStatus, string>> = {
  pending_collection: 'Cash due on delivery',
  collected: 'Collected',
  voided: 'Voided',
  reconciled: 'Reconciled',
  refund_pending: 'Refund pending',
  refunded: 'Refunded',
};

/** `orders.cancellation_actor` check constraint. */
export const CancellationActorSchema = z.enum(['customer', 'seller', 'system', 'admin']);
export type CancellationActor = z.infer<typeof CancellationActorSchema>;

/**
 * Row of a seller order queue. Mirrors what the PROPOSED `seller_orders_list`
 * (Proposal 029) would return. Deliberately carries no recipient name, phone
 * or address: the queue does not need personal data (S0 section 8.3).
 */
export const SellerOrderSummarySchema = z.object({
  orderId: OrderIdSchema,
  orderReference: OrderReferenceSchema,
  storeId: StoreIdSchema,
  status: OrderStatusSchema,
  paymentMethod: PaymentMethodSchema,
  paymentStatus: PaymentStatusSchema,
  itemCount: z.number().int().min(1),
  totalPayablePaise: PositivePaiseSchema,
  placedAt: TimestampSchema,
  hasOpenCancellationRequest: z.boolean(),
});
export type SellerOrderSummary = z.infer<typeof SellerOrderSummarySchema>;
