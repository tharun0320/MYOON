import { z } from 'zod';
import { OfferIdSchema, ProductIdSchema, TimestampSchema, VariantIdSchema } from './ids';
import { NonNegativePaiseSchema } from './money';
import { InventoryQuantitySchema } from './catalog';
import { ORDER_STATUSES, SellerOrderSummarySchema } from './orders';
import { StoreSummarySchema } from './store';

/**
 * Today's opening state for the boutique card. Server source would be the
 * existing `store_open_state()` function exposed through a PROPOSED seller RPC.
 */
export const StoreOpenStateSchema = z.object({
  isOpenNow: z.boolean(),
  /** Human-readable hours in the store's time zone, e.g. "10:30 – 21:00". */
  todayHours: z.string().nullable(),
  /** Set when a `store_hour_exceptions` row applies today. */
  exceptionNote: z.string().nullable(),
});
export type StoreOpenState = z.infer<typeof StoreOpenStateSchema>;

export const InventoryWarningSchema = z.object({
  productId: ProductIdSchema,
  offerId: OfferIdSchema,
  variantId: VariantIdSchema.nullable(),
  productName: z.string().min(1).max(160),
  variantLabel: z.string().nullable(),
  inventory: InventoryQuantitySchema,
});
export type InventoryWarning = z.infer<typeof InventoryWarningSchema>;

const orderCounts = Object.fromEntries(ORDER_STATUSES.map((s) => [s, z.number().int().min(0)])) as {
  [K in (typeof ORDER_STATUSES)[number]]: z.ZodNumber;
};

/**
 * Response shape for the PROPOSED `seller_dashboard_summary(store_id, from, to)`
 * RPC (Proposal 029). Not written in SQL yet. All figures are computed
 * server-side for a bounded range; the browser only renders them.
 */
export const SellerDashboardSummarySchema = z.object({
  store: StoreSummarySchema,
  openState: StoreOpenStateSchema,
  range: z.object({ from: TimestampSchema, to: TimestampSchema }),
  orders: z.object({
    countsByStatus: z.object(orderCounts),
    awaitingAction: z.number().int().min(0),
    openCancellationRequests: z.number().int().min(0),
    /** Omitted by the server for roles without `dashboard.view_revenue`. */
    deliveredRevenuePaise: NonNegativePaiseSchema.nullable(),
  }),
  products: z.object({
    total: z.number().int().min(0),
    listed: z.number().int().min(0),
    unlisted: z.number().int().min(0),
    hiddenByModeration: z.number().int().min(0),
  }),
  inventoryWarnings: z.array(InventoryWarningSchema),
  recentOrders: z.array(SellerOrderSummarySchema).max(10),
  generatedAt: TimestampSchema,
});
export type SellerDashboardSummary = z.infer<typeof SellerDashboardSummarySchema>;
