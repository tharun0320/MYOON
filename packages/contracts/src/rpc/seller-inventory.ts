/**
 * PROPOSED seller inventory and pricing RPC contracts (Stage S1B-2, S0 §7.4–7.5).
 *
 * NONE OF THESE FUNCTIONS EXIST IN SQL. They define the server contract for:
 * - seller_inventory_list: store inventory rows with stock filters and pages
 * - seller_stock_set: compare-and-set an exact stock count
 * - seller_stock_adjust: signed delta with mandatory reason
 * - seller_offer_set_price: request a store price change (may be held for review)
 * - seller_offer_set_active: seller offer listing toggle
 * - seller_inventory_history_list: audit trail of stock changes
 *
 * Server rules enforced per call:
 * - caller membership, role, and store status come from auth.uid(), never from parameters;
 * - foreign store, product or variant returns not-found;
 * - `p_variant_id` must be a variant of `p_product_id`, or exactly
 *   `variantlessVariantId(p_product_id)` for a one-option product;
 * - `stock.adjust` (owner, manager, staff) may set or adjust stock;
 *   `offers.price_and_activation` (owner, manager) may change price and listing;
 * - suspended stores cannot perform any inventory or pricing mutation;
 * - a signed adjustment is refused while stock is not entered (null): record an exact count first;
 * - listing (p_is_active = true) requires an approved product in an approved store;
 * - a price change the server holds for review is stored as `pendingPrice`; the effective
 *   price does not change until a MYOON reviewer publishes it. Which changes need review is a
 *   server rule pending a business decision;
 * - revision check enforces atomic compare-and-set concurrency;
 * - a repeated p_request_id from the same caller with the same payload returns the first
 *   answer without mutating again; the same id with a different payload is refused.
 */
import { z } from 'zod';
import { OfferIdSchema, ProductIdSchema, RequestIdSchema, StoreIdSchema, VariantIdSchema } from '../domain/ids';
import { PositivePaiseSchema } from '../domain/money';
import {
  InventoryAdjustmentHistoryEntrySchema,
  InventoryListPageSchema,
  InventoryListQuerySchema,
  MAX_STOCK_QUANTITY,
  PriceChangeReviewStatusSchema,
  SellerInventoryItemSchema,
} from '../domain/inventory';

export const SellerInventoryRpc = {
  seller_inventory_list: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_query: InventoryListQuerySchema,
    }),
    returns: InventoryListPageSchema,
  },
  seller_stock_set: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_variant_id: VariantIdSchema,
      p_expected_revision: z.number().int().min(1),
      p_stock_quantity: z.number().int().min(0).max(MAX_STOCK_QUANTITY),
      p_request_id: RequestIdSchema,
    }),
    returns: SellerInventoryItemSchema,
  },
  seller_stock_adjust: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_variant_id: VariantIdSchema,
      p_expected_revision: z.number().int().min(1),
      p_adjustment_delta: z
        .number()
        .int()
        .min(-MAX_STOCK_QUANTITY)
        .max(MAX_STOCK_QUANTITY)
        .refine((value) => value !== 0, 'Adjustment must not be zero'),
      p_reason: z.string().trim().min(1, 'Reason is required').max(250),
      p_request_id: RequestIdSchema,
    }),
    returns: SellerInventoryItemSchema,
  },
  seller_offer_set_price: {
    params: z
      .object({
        p_store_id: StoreIdSchema,
        p_product_id: ProductIdSchema,
        p_offer_id: OfferIdSchema,
        p_expected_revision: z.number().int().min(1),
        p_price_paise: PositivePaiseSchema,
        p_original_price_paise: PositivePaiseSchema.nullable(),
        p_request_id: RequestIdSchema,
      })
      .refine(
        (data) => data.p_original_price_paise === null || data.p_original_price_paise > data.p_price_paise,
        {
          message: 'Original price before discount must be higher than the selling price',
          path: ['p_original_price_paise'],
        },
      ),
    /**
     * `immediate`: `item.pricePaise` is the new effective price.
     * `requires_review`: `item.pricePaise` is unchanged and `item.pendingPrice` holds the request.
     */
    returns: z.object({
      item: SellerInventoryItemSchema,
      reviewStatus: PriceChangeReviewStatusSchema,
    }),
  },
  seller_offer_set_active: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_offer_id: OfferIdSchema,
      p_is_active: z.boolean(),
      p_request_id: RequestIdSchema,
    }),
    returns: SellerInventoryItemSchema,
  },
  seller_inventory_history_list: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_variant_id: VariantIdSchema,
    }),
    returns: z.array(InventoryAdjustmentHistoryEntrySchema),
  },
} as const;

export type SellerInventoryRpcName = keyof typeof SellerInventoryRpc;
