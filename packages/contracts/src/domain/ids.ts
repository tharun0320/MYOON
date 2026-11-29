import { z } from 'zod';

/**
 * Identifier shapes taken from the MYOON SQL schema.
 *
 * - Catalog and store ids are lowercase slugs: `check (id ~ '^[a-z0-9]+(-[a-z0-9]+)*$')`
 *   on `stores`, `products`, `product_offers`, `product_variants`
 *   (migrations 20261104060738_home_catalog.sql, 20261106175528_product_details.sql).
 * - Orders, users and request ids are UUIDs (`orders.id`, `auth.users.id`,
 *   `p_request_id uuid` on every mutation in Proposals 011–023).
 * - Order references follow `^MY-[0-9]{8}-[0-9A-Z]{4,8}$` (Proposal 011).
 */
export const SLUG_PATTERN = /^[a-z0-9]+(-[a-z0-9]+)*$/;
export const ORDER_REFERENCE_PATTERN = /^MY-[0-9]{8}-[0-9A-Z]{4,8}$/;

const slug = z.string().min(1).max(120).regex(SLUG_PATTERN, 'Expected a lowercase slug id');

export const StoreIdSchema = slug.brand<'StoreId'>();
export type StoreId = z.infer<typeof StoreIdSchema>;

export const ProductIdSchema = slug.brand<'ProductId'>();
export type ProductId = z.infer<typeof ProductIdSchema>;

export const OfferIdSchema = slug.brand<'OfferId'>();
export type OfferId = z.infer<typeof OfferIdSchema>;

export const VariantIdSchema = slug.brand<'VariantId'>();
export type VariantId = z.infer<typeof VariantIdSchema>;

export const OrderIdSchema = z.uuid().brand<'OrderId'>();
export type OrderId = z.infer<typeof OrderIdSchema>;

export const UserIdSchema = z.uuid().brand<'UserId'>();
export type UserId = z.infer<typeof UserIdSchema>;

/** Client-generated idempotency key passed as `p_request_id`. */
/** Order-side ids are UUIDs in Proposals 011, 013 and 018. */
export const OrderItemIdSchema = z.uuid().brand<'OrderItemId'>();
export type OrderItemId = z.infer<typeof OrderItemIdSchema>;

export const OrderEventIdSchema = z.uuid().brand<'OrderEventId'>();
export type OrderEventId = z.infer<typeof OrderEventIdSchema>;

/** `order_cancellation_requests.id` (Proposal 011). Passed as `p_request_id` to `order_cancellation_review`. */
export const CancellationRequestIdSchema = z.uuid().brand<'CancellationRequestId'>();
export type CancellationRequestId = z.infer<typeof CancellationRequestIdSchema>;

/** `delivery_assignments.id` (Proposal 011). */
export const AssignmentIdSchema = z.uuid().brand<'AssignmentId'>();
export type AssignmentId = z.infer<typeof AssignmentIdSchema>;

/** `orders_private.delivery_handover_requests.id` (Proposal 018). */
export const HandoverIdSchema = z.uuid().brand<'HandoverId'>();
export type HandoverId = z.infer<typeof HandoverIdSchema>;

/** `seller_applications.id` (PROPOSED, Proposal 025). */
export const ApplicationIdSchema = z.uuid().brand<'ApplicationId'>();
export type ApplicationId = z.infer<typeof ApplicationIdSchema>;

export const RequestIdSchema = z.uuid().brand<'RequestId'>();
export type RequestId = z.infer<typeof RequestIdSchema>;

export const OrderReferenceSchema = z
  .string()
  .regex(ORDER_REFERENCE_PATTERN, 'Expected an order reference such as MY-20261112-AB12')
  .brand<'OrderReference'>();
export type OrderReference = z.infer<typeof OrderReferenceSchema>;

/** ISO-8601 timestamp with offset, as returned by PostgREST for `timestamptz`. */
export const TimestampSchema = z.iso.datetime({ offset: true });
export type Timestamp = z.infer<typeof TimestampSchema>;
