/**
 * Seller product management contracts (Stage S1B-1).
 *
 * Status of everything in this file: PROPOSED. It describes the S0 catalog
 * design (Proposal 027, product ownership and moderation; Proposal 028, media).
 * None of the RPCs, columns or tables marked "proposed" below exist in SQL yet.
 * Shapes that come from existing MYOON tables say so.
 */
import { z } from 'zod';
import { OfferIdSchema, ProductIdSchema, RequestIdSchema, StoreIdSchema, TimestampSchema, VariantIdSchema } from './ids';
import { PositivePaiseSchema } from './money';
import {
  SizeGuideSchema,
  SizeGuideTemplateIdSchema,
  productSizeLabels,
  sizeGuidePublishIssues,
  sizeGuideStructureIssues,
  type SizeGuideTemplateId,
} from './size-guide';

/* ------------------------------------------------------------------ */
/* Moderation (proposed `products.moderation_status`, Proposal 027)    */
/* ------------------------------------------------------------------ */

export const MODERATION_STATUSES = ['draft', 'pending_review', 'approved', 'rejected', 'suspended'] as const;
export const ModerationStatusSchema = z.enum(MODERATION_STATUSES);
export type ModerationStatus = z.infer<typeof ModerationStatusSchema>;

export const ModerationSchema = z.object({
  status: ModerationStatusSchema,
  /** Seller-visible reviewer note (proposed `products.moderation_note`). */
  note: z.string().max(1000).nullable(),
  submittedAt: TimestampSchema.nullable(),
  reviewedAt: TimestampSchema.nullable(),
});
export type Moderation = z.infer<typeof ModerationSchema>;

/** What a seller may do with the product's own content, by moderation state. */
export type ContentEditMode = 'edit_draft' | 'change_request' | 'locked';

export function contentEditMode(status: ModerationStatus): ContentEditMode {
  switch (status) {
    case 'draft':
    case 'rejected':
      return 'edit_draft';
    case 'approved':
      return 'change_request';
    case 'pending_review':
    case 'suspended':
      return 'locked';
  }
}

/* ------------------------------------------------------------------ */
/* Tax classification (existing `product_tax_classifications`)        */
/* ------------------------------------------------------------------ */

/** `product_tax_classifications.hsn_code` and `order_items.hsn_code` check. */
export const HSN_CODE_PATTERN = /^[0-9]{4,8}$/;
export const HsnCodeSchema = z.string().regex(HSN_CODE_PATTERN, 'HSN code must be 4 to 8 digits');

/** `product_tax_classifications.verification_status`. A seller-entered code is always `unverified`. */
export const HsnVerificationStatusSchema = z.enum(['unverified', 'verified', 'rejected']);
export type HsnVerificationStatus = z.infer<typeof HsnVerificationStatusSchema>;

export const HsnClassificationSchema = z.object({
  code: HsnCodeSchema.nullable(),
  verification: HsnVerificationStatusSchema,
});
export type HsnClassification = z.infer<typeof HsnClassificationSchema>;

/* ------------------------------------------------------------------ */
/* Categories (existing `public.categories`)                          */
/* ------------------------------------------------------------------ */

export const CategoryOptionSchema = z.object({
  id: z.string().regex(/^[a-z0-9]+(-[a-z0-9]+)*$/),
  name: z.string().min(1).max(80),
  /** Proposed `categories.size_guide_template`: which measurements the category asks for. Null: no size guide. */
  sizeGuideTemplateId: SizeGuideTemplateIdSchema.nullable().default(null),
});
export type CategoryOption = z.infer<typeof CategoryOptionSchema>;

/* ------------------------------------------------------------------ */
/* Images (existing `product_images`; upload path proposed, 028)      */
/* ------------------------------------------------------------------ */

/** S0 §8.4 recommends 8 images per product (the table allows 50). */
export const MAX_PRODUCT_IMAGES = 8;

/**
 * A published image has an `https://` URL produced by the media pipeline.
 * A placeholder stands in for an upload in fixture mode; it never has a URL.
 * The browser never supplies an image URL (S0 §8.4).
 */
export const ProductImageSchema = z.discriminatedUnion('kind', [
  z.object({
    kind: z.literal('published'),
    id: z.string().min(1),
    url: z.url({ protocol: /^https$/ }).max(2048),
    altText: z.string().max(200).nullable(),
  }),
  z.object({
    kind: z.literal('placeholder'),
    id: z.string().min(1),
    /** Index into a fixed palette, for a recognisable tile. */
    tone: z.number().int().min(0).max(5),
    altText: z.string().max(200).nullable(),
  }),
]);
export type ProductImage = z.infer<typeof ProductImageSchema>;

/* ------------------------------------------------------------------ */
/* Variants and stock                                                  */
/* ------------------------------------------------------------------ */

/**
 * SKU is PROPOSED: no SKU column exists in MYOON SQL today. Mercur keeps a
 * seller SKU on the offer with a unique (seller, sku) index; Proposal 027
 * would need to add one.
 */
export const SKU_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$/;
export const SkuSchema = z.string().regex(SKU_PATTERN, 'Use letters, numbers, dots, dashes or underscores (up to 40)');

export const MAX_VARIANTS = 50;
export const MAX_STOCK_INPUT = 9_999;

/** A sellable row as the editor sees it. `variantId` is null for rows not yet saved. */
export const ProductVariantSchema = z.object({
  variantId: VariantIdSchema.nullable(),
  sizeLabel: z.string().trim().min(1).max(20).nullable(),
  colorName: z.string().trim().min(1).max(40).nullable(),
  colorHex: z
    .string()
    .regex(/^#[0-9A-Fa-f]{6}$/)
    .nullable(),
  sku: SkuSchema.nullable(),
  /** `offer_variant_stock.stock_quantity`; null means not entered yet. */
  stockQuantity: z.number().int().min(0).max(MAX_STOCK_INPUT).nullable(),
});
export type ProductVariant = z.infer<typeof ProductVariantSchema>;

/** Display summary computed by the server. The browser never adds stock up itself. */
export const StockSummarySchema = z.object({
  /** False when any sellable row has no numeric stock. */
  fullyTracked: z.boolean(),
  totalUnits: z.number().int().min(0),
  sellableRows: z.number().int().min(0),
  outOfStockRows: z.number().int().min(0),
  lowRows: z.number().int().min(0),
});
export type StockSummary = z.infer<typeof StockSummarySchema>;

/* ------------------------------------------------------------------ */
/* Change requests (proposed `product_change_requests`, Proposal 027) */
/* ------------------------------------------------------------------ */

export const PRODUCT_CHANGE_FIELDS = ['name', 'description', 'category', 'brand', 'images', 'variants', 'hsn', 'sizeGuide'] as const;
export const ProductChangeFieldSchema = z.enum(PRODUCT_CHANGE_FIELDS);
export type ProductChangeField = z.infer<typeof ProductChangeFieldSchema>;

export const ChangeRequestSchema = z.object({
  id: z.uuid(),
  status: z.enum(['pending', 'approved', 'rejected', 'cancelled']),
  changedFields: z.array(ProductChangeFieldSchema).min(1),
  submittedAt: TimestampSchema,
  reviewNote: z.string().max(1000).nullable(),
});
export type ChangeRequest = z.infer<typeof ChangeRequestSchema>;

/* ------------------------------------------------------------------ */
/* Product content, list rows and detail                              */
/* ------------------------------------------------------------------ */

/** Customer-visible fields. On approved products these change only through a change request. */
export const ProductContentSchema = z.object({
  name: z.string().trim().min(1).max(160),
  /** `products.description`, 1–4000 characters when present. */
  description: z.string().trim().min(1).max(4000).nullable(),
  categoryId: z.string().nullable(),
  brand: z.string().trim().max(80),
  images: z.array(ProductImageSchema).max(MAX_PRODUCT_IMAGES),
  hsn: HsnClassificationSchema,
  hasVariants: z.boolean(),
  variants: z.array(ProductVariantSchema).max(MAX_VARIANTS),
  /** SKU and stock for a product without variants (`product_offers`). */
  baseSku: SkuSchema.nullable(),
  baseStockQuantity: z.number().int().min(0).max(MAX_STOCK_INPUT).nullable(),
  /** Proposed: the seller's measurements for this product (see size-guide.ts). Null: none entered. */
  sizeGuide: SizeGuideSchema.nullable().default(null),
});
export type ProductContent = z.infer<typeof ProductContentSchema>;

/** The store's own offer: price and listing switch (`product_offers`). */
export const OfferTermsSchema = z
  .object({
    pricePaise: PositivePaiseSchema.nullable(),
    originalPricePaise: PositivePaiseSchema.nullable(),
    /** `product_offers.is_active`, the seller's own listing switch. */
    isListed: z.boolean(),
  })
  .refine((o) => o.originalPricePaise === null || o.pricePaise === null || o.originalPricePaise > o.pricePaise, {
    message: 'Original price must be higher than the selling price',
    path: ['originalPricePaise'],
  });
export type OfferTerms = z.infer<typeof OfferTermsSchema>;

export const SellerProductListItemSchema = z.object({
  productId: ProductIdSchema,
  offerId: OfferIdSchema,
  /** The store this row was requested for. Always equals the caller's selected store. */
  storeId: StoreIdSchema,
  /**
   * Proposed `products.owner_store_id`. Null means a platform-owned product
   * the store only sells; its content is not editable by the seller.
   */
  ownerStoreId: StoreIdSchema.nullable(),
  name: z.string().min(1).max(160),
  brand: z.string().max(80),
  categoryName: z.string().nullable(),
  coverImage: ProductImageSchema.nullable(),
  moderationStatus: ModerationStatusSchema,
  isListed: z.boolean(),
  pricePaise: PositivePaiseSchema.nullable(),
  sizes: z.array(z.string()),
  colors: z.array(z.string()),
  stock: StockSummarySchema,
  hasPendingChangeRequest: z.boolean(),
  updatedAt: TimestampSchema,
});
export type SellerProductListItem = z.infer<typeof SellerProductListItemSchema>;

export const SellerProductDetailSchema = z.object({
  productId: ProductIdSchema,
  offerId: OfferIdSchema,
  storeId: StoreIdSchema,
  ownerStoreId: StoreIdSchema.nullable(),
  /** Increases on every saved change. Sent back on save for compare-and-set. */
  revision: z.number().int().min(1),
  moderation: ModerationSchema,
  content: ProductContentSchema,
  offer: OfferTermsSchema,
  categoryName: z.string().nullable(),
  stock: StockSummarySchema,
  changeRequest: ChangeRequestSchema.nullable(),
  updatedAt: TimestampSchema,
});
export type SellerProductDetail = z.infer<typeof SellerProductDetailSchema>;

/* ------------------------------------------------------------------ */
/* List query                                                          */
/* ------------------------------------------------------------------ */

export const PRODUCT_SORTS = ['updated_desc', 'name_asc', 'price_asc', 'price_desc', 'stock_asc'] as const;
export const ProductSortSchema = z.enum(PRODUCT_SORTS);
export type ProductSort = z.infer<typeof ProductSortSchema>;

export const PRODUCT_PAGE_SIZES = [10, 20, 50] as const;

export const ProductListQuerySchema = z.object({
  search: z.string().trim().max(80).default(''),
  status: z.union([z.literal('all'), ModerationStatusSchema]).default('all'),
  stock: z.enum(['any', 'low', 'out_of_stock']).default('any'),
  sort: ProductSortSchema.default('updated_desc'),
  page: z.coerce.number().int().min(1).max(1000).default(1),
  pageSize: z.coerce
    .number()
    .int()
    .refine((n) => (PRODUCT_PAGE_SIZES as readonly number[]).includes(n))
    .default(10),
});
export type ProductListQuery = z.infer<typeof ProductListQuerySchema>;

export const ProductListPageSchema = z.object({
  items: z.array(SellerProductListItemSchema),
  page: z.number().int().min(1),
  pageSize: z.number().int().min(1),
  totalCount: z.number().int().min(0),
});
export type ProductListPage = z.infer<typeof ProductListPageSchema>;

/* ------------------------------------------------------------------ */
/* Mutation inputs                                                     */
/* ------------------------------------------------------------------ */

/**
 * Saving a draft needs only a name; everything else may still be blank.
 * The server generates the product id (slug) and the offer row.
 */
export const ProductDraftInputSchema = z.object({
  requestId: RequestIdSchema,
  content: ProductContentSchema,
  offer: OfferTermsSchema,
});
export type ProductDraftInput = z.infer<typeof ProductDraftInputSchema>;

export interface SubmissionIssue {
  path: string;
  message: string;
}

/**
 * Mirror of the checks the proposed `seller_product_submit` must run (S0 §7.4,
 * §9.3): at least one image, a price, numeric stock on every sellable row, an
 * HSN code, a category and a description. The browser runs this for early
 * feedback only; the server is the authority.
 */
export interface SubmissionOptions {
  /**
   * Template of the product's category. When given, a product with sizes in a
   * size-chart category must have a complete size guide. When omitted, only a
   * guide that is present is checked.
   */
  sizeGuideTemplate?: SizeGuideTemplateId | null;
  /** False for change requests on products approved before size guides existed. */
  requireSizeGuide?: boolean;
}

export function submissionIssues(content: ProductContent, offer: OfferTerms, options: SubmissionOptions = {}): SubmissionIssue[] {
  const issues: SubmissionIssue[] = [];
  if (content.description === null) issues.push({ path: 'description', message: 'Add a description' });
  if (content.categoryId === null) issues.push({ path: 'categoryId', message: 'Choose a category' });
  if (content.images.length === 0) issues.push({ path: 'images', message: 'Add at least one image' });
  if (content.hsn.code === null) issues.push({ path: 'hsnCode', message: 'Enter the HSN code' });
  if (offer.pricePaise === null) issues.push({ path: 'price', message: 'Enter a price' });
  if (content.hasVariants) {
    if (content.variants.length === 0) issues.push({ path: 'variants', message: 'Add at least one size or colour' });
    content.variants.forEach((variant, index) => {
      if (variant.stockQuantity === null) issues.push({ path: `variants.${String(index)}.stockQuantity`, message: 'Enter stock' });
      if (variant.sku === null) issues.push({ path: `variants.${String(index)}.sku`, message: 'Enter a SKU' });
    });
  } else {
    if (content.baseStockQuantity === null) issues.push({ path: 'baseStockQuantity', message: 'Enter stock' });
    if (content.baseSku === null) issues.push({ path: 'baseSku', message: 'Enter a SKU' });
  }
  const sizes = productSizeLabels(content);
  const sizeGuide = sizeGuidePublishIssues(content.sizeGuide, options.sizeGuideTemplate ?? null, sizes, {
    requireForSizes: options.sizeGuideTemplate !== undefined && options.requireSizeGuide !== false,
  });
  return [...issues, ...duplicateVariantIssues(content), ...sizeGuideStructureIssues(content.sizeGuide, sizes), ...sizeGuide];
}

/**
 * Duplicate rows the server would reject: the same size and colour twice, or
 * the same SKU twice within the product. Checked on save and on submit.
 */
export function duplicateVariantIssues(content: Pick<ProductContent, 'hasVariants' | 'variants'>): SubmissionIssue[] {
  if (!content.hasVariants) return [];
  const issues: SubmissionIssue[] = [];
  const combos = new Map<string, number>();
  const skus = new Map<string, number>();
  content.variants.forEach((variant, index) => {
    const combo = `${(variant.sizeLabel ?? '').toLowerCase()}|${(variant.colorName ?? '').toLowerCase()}`;
    if (variant.sizeLabel !== null || variant.colorName !== null) {
      if (combos.has(combo)) {
        issues.push({ path: `variants.${String(index)}.sizeLabel`, message: 'This size and colour is already listed' });
      } else {
        combos.set(combo, index);
      }
    }
    if (variant.sku !== null) {
      const key = variant.sku.toLowerCase();
      if (skus.has(key)) issues.push({ path: `variants.${String(index)}.sku`, message: 'SKU already used on another row' });
      else skus.set(key, index);
    }
  });
  return issues;
}

/** Which customer-visible fields differ between two versions of the content. */
export function changedContentFields(before: ProductContent, after: ProductContent): ProductChangeField[] {
  const same = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);
  const fields: ProductChangeField[] = [];
  if (before.name !== after.name) fields.push('name');
  if (before.description !== after.description) fields.push('description');
  if (before.categoryId !== after.categoryId) fields.push('category');
  if (before.brand !== after.brand) fields.push('brand');
  if (!same(before.images, after.images)) fields.push('images');
  if (
    before.hasVariants !== after.hasVariants ||
    !same(before.variants, after.variants) ||
    before.baseSku !== after.baseSku
  ) {
    fields.push('variants');
  }
  if (before.hsn.code !== after.hsn.code) fields.push('hsn');
  if (!same(before.sizeGuide, after.sizeGuide)) fields.push('sizeGuide');
  return fields;
}
