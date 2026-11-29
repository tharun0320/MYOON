/**
 * Seller inventory and pricing contracts (Stage S1B-2).
 *
 * Status of everything in this file: PROPOSED (S0 catalog & inventory design).
 * None of the RPCs, columns or tables marked "proposed" below exist in SQL yet.
 * Shapes agree between the seller portal's repository layer, fixtures, and future server RPCs.
 */
import { z } from 'zod';
import { OfferIdSchema, ProductIdSchema, RequestIdSchema, StoreIdSchema, TimestampSchema, UserIdSchema, VariantIdSchema, type VariantId } from './ids';
import { MAX_STOCK_INPUT, ModerationStatusSchema, ProductImageSchema } from './product-management';
import { PositivePaiseSchema } from './money';

/* ------------------------------------------------------------------ */
/* Stock status & classification                                       */
/* ------------------------------------------------------------------ */

/** Display threshold for "low stock". An owner decision is still open (S1B-1 report). */
export const DEFAULT_LOW_STOCK_THRESHOLD = 3;

/** Largest stock count a seller can record for one variant. Same limit as the product editor. */
export const MAX_STOCK_QUANTITY = MAX_STOCK_INPUT;

export const STOCK_STATUSES = ['in_stock', 'low_stock', 'sold_out', 'unentered'] as const;
export const StockStatusSchema = z.enum(STOCK_STATUSES);
export type StockStatus = z.infer<typeof StockStatusSchema>;

/**
 * Classifies available stock into status buckets.
 * null means "not entered / unknown". It is never treated as zero or grouped into sold_out.
 */
export function classifyStock(stock: number | null, threshold = DEFAULT_LOW_STOCK_THRESHOLD): StockStatus {
  if (stock === null) {
    return 'unentered';
  }
  if (stock <= 0) {
    return 'sold_out';
  }
  if (stock <= threshold) {
    return 'low_stock';
  }
  return 'in_stock';
}

/* ------------------------------------------------------------------ */
/* Variant identity                                                    */
/* ------------------------------------------------------------------ */

/**
 * A product sold in "one option only" has no `product_variants` row in the
 * proposed design; its stock lives on the product. The inventory contract
 * addresses that stock with this canonical id, and with no other value.
 */
export const VARIANTLESS_ID_SUFFIX = '-base';

export function variantlessVariantId(productId: string): VariantId {
  return VariantIdSchema.parse(`${productId}${VARIANTLESS_ID_SUFFIX}`);
}

/* ------------------------------------------------------------------ */
/* Pricing: effective price versus a price change awaiting review      */
/* ------------------------------------------------------------------ */

export const PRICE_CHANGE_REVIEW_STATUSES = ['immediate', 'requires_review'] as const;
export const PriceChangeReviewStatusSchema = z.enum(PRICE_CHANGE_REVIEW_STATUSES);
export type PriceChangeReviewStatus = z.infer<typeof PriceChangeReviewStatusSchema>;

/**
 * A seller's price change that the server held for MYOON review.
 * It does not change what customers pay. Only a MYOON reviewer decision
 * (admin-side, not yet designed or named) can publish it as the effective price.
 * Which changes need review is a server rule and an open business decision;
 * the browser never decides it.
 */
export const PendingPriceChangeSchema = z
  .object({
    requestId: RequestIdSchema,
    pricePaise: PositivePaiseSchema,
    originalPricePaise: PositivePaiseSchema.nullable(),
    requestedAt: TimestampSchema,
    requestedBy: UserIdSchema,
  })
  .refine((v) => v.originalPricePaise === null || v.originalPricePaise > v.pricePaise, {
    message: 'Original price before discount must be higher than the selling price',
    path: ['originalPricePaise'],
  });
export type PendingPriceChange = z.infer<typeof PendingPriceChangeSchema>;

/* ------------------------------------------------------------------ */
/* Seller inventory item (view model for the Inventory screen)         */
/* ------------------------------------------------------------------ */

export const SellerInventoryItemSchema = z.object({
  productId: ProductIdSchema,
  offerId: OfferIdSchema,
  storeId: StoreIdSchema,
  /** A `product_variants` id, or `variantlessVariantId(productId)` for a one-option product. */
  variantId: VariantIdSchema,
  productName: z.string().min(1).max(160),
  thumbnail: ProductImageSchema.nullable(),
  sizeLabel: z.string().max(40).nullable(),
  colorName: z.string().max(40).nullable(),
  sku: z.string().max(40).nullable(),
  /** null = not entered yet. Never read as zero. */
  stockQuantity: z.number().int().min(0).nullable(),
  /** EFFECTIVE price customers pay today. null = no price set yet (drafts). */
  pricePaise: PositivePaiseSchema.nullable(),
  originalPricePaise: PositivePaiseSchema.nullable(),
  /** A price change awaiting MYOON review. Does not affect `pricePaise`. */
  pendingPrice: PendingPriceChangeSchema.nullable(),
  isListed: z.boolean(),
  moderationStatus: ModerationStatusSchema,
  revision: z.number().int().min(1),
  updatedAt: TimestampSchema,
  stockStatus: StockStatusSchema,
});
export type SellerInventoryItem = z.infer<typeof SellerInventoryItemSchema>;

/* ------------------------------------------------------------------ */
/* Inventory query & pagination                                        */
/* ------------------------------------------------------------------ */

export const INVENTORY_STATUS_FILTERS = ['all', 'in_stock', 'low_stock', 'sold_out', 'unentered'] as const;
export const InventoryStatusFilterSchema = z.enum(INVENTORY_STATUS_FILTERS);
export type InventoryStatusFilter = z.infer<typeof InventoryStatusFilterSchema>;

export const INVENTORY_SORT_OPTIONS = ['product_asc', 'stock_asc', 'stock_desc', 'updated_desc'] as const;
export const InventorySortOptionSchema = z.enum(INVENTORY_SORT_OPTIONS);
export type InventorySortOption = z.infer<typeof InventorySortOptionSchema>;

export const INVENTORY_PAGE_SIZE_MIN = 10;
export const INVENTORY_PAGE_SIZE_MAX = 100;
export const INVENTORY_PAGE_MAX = 10_000;

export const InventoryListQuerySchema = z.object({
  search: z.string().max(160).default(''),
  status: InventoryStatusFilterSchema.default('all'),
  sort: InventorySortOptionSchema.default('product_asc'),
  page: z.number().int().min(1).max(INVENTORY_PAGE_MAX).default(1),
  pageSize: z.number().int().min(INVENTORY_PAGE_SIZE_MIN).max(INVENTORY_PAGE_SIZE_MAX).default(20),
});
export type InventoryListQuery = z.infer<typeof InventoryListQuerySchema>;

export const InventoryListPageSchema = z.object({
  items: z.array(SellerInventoryItemSchema),
  totalCount: z.number().int().min(0),
  page: z.number().int().min(1),
  pageSize: z.number().int().min(1),
  totalPages: z.number().int().min(0),
  lowStockCount: z.number().int().min(0),
  soldOutCount: z.number().int().min(0),
  inStockCount: z.number().int().min(0),
  unenteredCount: z.number().int().min(0),
});
export type InventoryListPage = z.infer<typeof InventoryListPageSchema>;

/* ------------------------------------------------------------------ */
/* Stock ledger (audit history)                                        */
/* ------------------------------------------------------------------ */

export const INVENTORY_OPERATIONS = ['set', 'adjust'] as const;
export const InventoryOperationSchema = z.enum(INVENTORY_OPERATIONS);
export type InventoryOperation = z.infer<typeof InventoryOperationSchema>;

/**
 * One stock change. The server writes the actor from auth.uid(), never from
 * the request body.
 */
export const InventoryAdjustmentHistoryEntrySchema = z.object({
  id: z.string().min(1),
  storeId: StoreIdSchema,
  productId: ProductIdSchema,
  variantId: VariantIdSchema,
  operation: InventoryOperationSchema,
  /** null when no count had been recorded before this change. */
  previousQuantity: z.number().int().min(0).nullable(),
  newQuantity: z.number().int().min(0),
  /** null when the previous count was unknown (a first exact count has no delta). */
  adjustmentDelta: z.number().int().nullable(),
  reason: z.string().min(1).max(250),
  requestId: RequestIdSchema,
  createdAt: TimestampSchema,
  userId: UserIdSchema,
  actorName: z.string().min(1).max(100),
});
export type InventoryAdjustmentHistoryEntry = z.infer<typeof InventoryAdjustmentHistoryEntrySchema>;
