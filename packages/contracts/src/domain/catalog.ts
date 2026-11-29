import { z } from 'zod';
import { OfferIdSchema, ProductIdSchema, StoreIdSchema, VariantIdSchema } from './ids';
import { PositivePaiseSchema } from './money';

/**
 * Inventory as stored on `product_offers.stock_quantity` (variantless, added by
 * Proposal 011) and `offer_variant_stock.stock_quantity`. A null quantity is
 * "untracked": the cart reports UNKNOWN availability for it. `in_stock` is the
 * derived flag maintained alongside it.
 */
export const InventoryQuantitySchema = z.object({
  stockQuantity: z.number().int().min(0).nullable(),
  inStock: z.boolean(),
});
export type InventoryQuantity = z.infer<typeof InventoryQuantitySchema>;

export type InventoryLevel = 'untracked' | 'out_of_stock' | 'low' | 'ok';

/** Display classification. The low-stock threshold is a UI choice, not a server rule. */
export function classifyInventory(inventory: InventoryQuantity, lowStockThreshold = 3): InventoryLevel {
  if (inventory.stockQuantity === null) return inventory.inStock ? 'untracked' : 'out_of_stock';
  if (inventory.stockQuantity === 0 || !inventory.inStock) return 'out_of_stock';
  if (inventory.stockQuantity <= lowStockThreshold) return 'low';
  return 'ok';
}

/** `product_variants`: at least one of size or colour is present. */
export const VariantSummarySchema = z
  .object({
    id: VariantIdSchema,
    sizeLabel: z.string().min(1).max(20).nullable(),
    colorName: z.string().min(1).max(40).nullable(),
    colorHex: z
      .string()
      .regex(/^#[0-9A-Fa-f]{6}$/)
      .nullable(),
    isActive: z.boolean(),
    /** `offer_variant_stock.price_paise` override; null means the offer price applies. */
    priceOverridePaise: PositivePaiseSchema.nullable(),
    inventory: InventoryQuantitySchema,
  })
  .refine((v) => v.sizeLabel !== null || v.colorName !== null, {
    message: 'A variant needs a size or a colour',
  });
export type VariantSummary = z.infer<typeof VariantSummarySchema>;

export function variantLabel(variant: Pick<VariantSummary, 'sizeLabel' | 'colorName'>): string {
  return [variant.colorName, variant.sizeLabel].filter((part): part is string => part !== null).join(' / ');
}

/**
 * A store's view of one product: the shared `products` row plus the store's
 * own `product_offers` row. `productIsActive` is the moderation-controlled
 * customer gate; `offerIsActive` is the seller's own listing switch (S0 9.3).
 */
export const ProductSummarySchema = z
  .object({
    productId: ProductIdSchema,
    offerId: OfferIdSchema,
    storeId: StoreIdSchema,
    name: z.string().min(1).max(160),
    brand: z.string().max(80),
    categoryLabel: z.string(),
    imageUrl: z.url({ protocol: /^https$/ }).nullable(),
    pricePaise: PositivePaiseSchema,
    originalPricePaise: PositivePaiseSchema.nullable(),
    productIsActive: z.boolean(),
    offerIsActive: z.boolean(),
    /** Variantless stock, or null when stock is tracked per variant. */
    offerInventory: InventoryQuantitySchema.nullable(),
    variants: z.array(VariantSummarySchema),
  })
  .refine((p) => p.originalPricePaise === null || p.originalPricePaise > p.pricePaise, {
    message: 'Original price must be higher than the selling price',
    path: ['originalPricePaise'],
  });
export type ProductSummary = z.infer<typeof ProductSummarySchema>;
