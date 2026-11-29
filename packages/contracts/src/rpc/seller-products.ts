/**
 * PROPOSED seller catalog RPC contracts (Proposal 027 and 028, S0 §7.4–7.5).
 *
 * NONE OF THESE FUNCTIONS EXIST IN SQL. They are written down here so the
 * seller portal's repository layer, its fixtures and the future SQL agree on
 * one shape. Names follow S0; parameters follow the existing proposal style
 * (`p_` prefix, `p_request_id uuid` on every mutation, store id as a selector
 * that the server verifies against `store_staff`).
 *
 * Server rules every one of these must enforce (not the browser):
 * - identity from `auth.uid()`; membership, role and store status re-checked per call;
 * - a product or offer of another store returns not-found;
 * - `products.is_active`, `is_featured` and `moderation_status` are never writable
 *   through these parameters, including via extra JSON keys (S0 threat T12, T3);
 * - price and stock are validated and stored by the server; the browser value is a request.
 */
import { z } from 'zod';
import { ProductIdSchema, RequestIdSchema, StoreIdSchema } from '../domain/ids';
import {
  CategoryOptionSchema,
  ChangeRequestSchema,
  OfferTermsSchema,
  ProductContentSchema,
  ProductListPageSchema,
  ProductListQuerySchema,
  SellerProductDetailSchema,
} from '../domain/product-management';

export const SellerProductRpc = {
  seller_products_list: {
    params: z.object({ p_store_id: StoreIdSchema, p_query: ProductListQuerySchema }),
    returns: ProductListPageSchema,
  },
  seller_product_get: {
    params: z.object({ p_store_id: StoreIdSchema, p_product_id: ProductIdSchema }),
    returns: SellerProductDetailSchema,
  },
  seller_product_create_draft: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_content: ProductContentSchema,
      p_offer: OfferTermsSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: SellerProductDetailSchema,
  },
  /**
   * S0 lists content and variants as separate RPCs (`seller_product_update_draft`,
   * `seller_variant_upsert`, `seller_variant_remove`). The portal saves a whole
   * draft at once; whether the server offers one combined RPC or the adapter
   * calls three in sequence is a Proposal 027 decision.
   */
  seller_product_update_draft: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_expected_revision: z.number().int().min(1),
      p_content: ProductContentSchema,
      p_offer: OfferTermsSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: SellerProductDetailSchema,
  },
  seller_product_submit: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_expected_revision: z.number().int().min(1),
      p_request_id: RequestIdSchema,
    }),
    returns: SellerProductDetailSchema,
  },
  seller_product_change_request_create: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_expected_revision: z.number().int().min(1),
      p_content: ProductContentSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: ChangeRequestSchema,
  },
  seller_product_change_request_cancel: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_product_id: ProductIdSchema,
      p_change_request_id: z.uuid(),
      p_request_id: RequestIdSchema,
    }),
    returns: ChangeRequestSchema,
  },
  /** Reads active rows of the existing `public.categories` table. Whether this is an RPC or a table read is open. */
  seller_categories_list: {
    params: z.object({}),
    returns: z.array(CategoryOptionSchema),
  },
} as const;

export type SellerProductRpcName = keyof typeof SellerProductRpc;
