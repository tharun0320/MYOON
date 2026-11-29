import { describe, expect, it } from 'vitest';
import {
  classifyStock,
  DEFAULT_LOW_STOCK_THRESHOLD,
  InventoryAdjustmentHistoryEntrySchema,
  InventoryListQuerySchema,
  MAX_STOCK_QUANTITY,
  PendingPriceChangeSchema,
  PRICE_CHANGE_REVIEW_STATUSES,
  VARIANTLESS_ID_SUFFIX,
  variantlessVariantId,
  SellerInventoryItemSchema,
  SellerInventoryRpc,
  type InventoryAdjustmentHistoryEntry,
  type SellerInventoryItem,
} from '../src';

describe('classifyStock (Task 1 & Review Focus 1)', () => {
  it('strictly distinguishes null (unentered) from 0 (sold out)', () => {
    expect(classifyStock(null, DEFAULT_LOW_STOCK_THRESHOLD)).toBe('unentered');
    expect(classifyStock(0, DEFAULT_LOW_STOCK_THRESHOLD)).toBe('sold_out');
  });

  it('classifies stock <= threshold as low_stock', () => {
    expect(classifyStock(1, 3)).toBe('low_stock');
    expect(classifyStock(2, 3)).toBe('low_stock');
    expect(classifyStock(3, 3)).toBe('low_stock');
  });

  it('classifies stock > threshold as in_stock', () => {
    expect(classifyStock(4, 3)).toBe('in_stock');
    expect(classifyStock(50, 3)).toBe('in_stock');
  });

  it('supports custom threshold', () => {
    expect(classifyStock(5, 5)).toBe('low_stock');
    expect(classifyStock(6, 5)).toBe('in_stock');
  });
});

describe('SellerInventoryItemSchema', () => {
  it('parses valid inventory items with null or numeric stock', () => {
    const validItem: SellerInventoryItem = {
      productId: 'prod-1',
      offerId: 'offer-1',
      storeId: 'store-1',
      variantId: 'v-1',
      productName: 'Handloom Saree',
      thumbnail: null,
      sizeLabel: 'Free Size',
      colorName: 'Emerald Green',
      sku: 'HS-EMR-FS',
      stockQuantity: 5,
      pricePaise: 249900,
      originalPricePaise: 299900,
      isListed: true,
      moderationStatus: 'approved',
      revision: 1,
      updatedAt: new Date().toISOString(),
      stockStatus: 'in_stock',
      pendingPrice: null,
    };
    expect(() => SellerInventoryItemSchema.parse(validItem)).not.toThrow();
  });

  it('rejects negative stock', () => {
    const invalidItem = {
      productId: 'prod-1',
      offerId: 'offer-1',
      storeId: 'store-1',
      variantId: 'v-1',
      productName: 'Handloom Saree',
      thumbnail: null,
      sizeLabel: 'M',
      colorName: null,
      sku: 'HS-M',
      stockQuantity: -2,
      pricePaise: 10000,
      originalPricePaise: null,
      isListed: true,
      moderationStatus: 'approved',
      revision: 1,
      updatedAt: new Date().toISOString(),
      stockStatus: 'sold_out',
      pendingPrice: null,
    };
    expect(() => SellerInventoryItemSchema.parse(invalidItem)).toThrow();
  });
});

describe('InventoryListQuerySchema', () => {
  it('applies sensible defaults for pagination and status', () => {
    const parsed = InventoryListQuerySchema.parse({});
    expect(parsed.page).toBe(1);
    expect(parsed.pageSize).toBe(20);
    expect(parsed.status).toBe('all');
    expect(parsed.sort).toBe('product_asc');
  });

  it('accepts filter by low_stock, sold_out, in_stock and unentered', () => {
    expect(InventoryListQuerySchema.parse({ status: 'low_stock' }).status).toBe('low_stock');
    expect(InventoryListQuerySchema.parse({ status: 'sold_out' }).status).toBe('sold_out');
    expect(InventoryListQuerySchema.parse({ status: 'unentered' }).status).toBe('unentered');
  });
});

describe('InventoryAdjustmentHistoryEntrySchema', () => {
  it('parses simulated audit ledger entry', () => {
    const entry: InventoryAdjustmentHistoryEntry = {
      id: 'adj-001',
      storeId: 'store-1',
      productId: 'prod-1',
      variantId: 'v-1',
      operation: 'adjust',
      previousQuantity: 5,
      newQuantity: 8,
      adjustmentDelta: 3,
      reason: 'Received shipment from workshop',
      createdAt: new Date().toISOString(),
      requestId: '99999999-9999-4999-8999-999999999999',
      userId: '00000000-0000-4000-8000-00000000f001',
      actorName: 'Aarav Sharma',
    };
    expect(() => InventoryAdjustmentHistoryEntrySchema.parse(entry)).not.toThrow();
  });
});

describe('SellerInventoryRpc', () => {
  it('validates seller_stock_set params including request id', () => {
    const rpc = SellerInventoryRpc.seller_stock_set;
    expect(() =>
      rpc.params.parse({
        p_store_id: '11111111-1111-4111-8111-111111111111',
        p_product_id: 'prod-1',
        p_variant_id: 'var-1',
        p_expected_revision: 2,
        p_stock_quantity: 10,
        p_request_id: '99999999-9999-4999-8999-999999999999',
      }),
    ).not.toThrow();

    // Rejects missing request id
    expect(() =>
      rpc.params.parse({
        p_store_id: '11111111-1111-4111-8111-111111111111',
        p_product_id: 'prod-1',
        p_variant_id: 'var-1',
        p_expected_revision: 2,
        p_stock_quantity: 10,
      }),
    ).toThrow();
  });

  it('validates seller_stock_adjust requires a non-empty reason', () => {
    const rpc = SellerInventoryRpc.seller_stock_adjust;
    expect(() =>
      rpc.params.parse({
        p_store_id: '11111111-1111-4111-8111-111111111111',
        p_product_id: 'prod-1',
        p_variant_id: 'var-1',
        p_expected_revision: 2,
        p_adjustment_delta: -3,
        p_reason: 'Damaged in transit',
        p_request_id: '99999999-9999-4999-8999-999999999999',
      }),
    ).not.toThrow();

    // Rejects empty reason
    expect(() =>
      rpc.params.parse({
        p_store_id: '11111111-1111-4111-8111-111111111111',
        p_product_id: 'prod-1',
        p_variant_id: 'var-1',
        p_expected_revision: 2,
        p_adjustment_delta: -3,
        p_reason: '   ',
        p_request_id: '99999999-9999-4999-8999-999999999999',
      }),
    ).toThrow();
  });

  it('validates seller_offer_set_price with discount check', () => {
    const rpc = SellerInventoryRpc.seller_offer_set_price;
    expect(() =>
      rpc.params.parse({
        p_store_id: '11111111-1111-4111-8111-111111111111',
        p_product_id: 'prod-1',
        p_offer_id: 'offer-1',
        p_expected_revision: 1,
        p_price_paise: 150000,
        p_original_price_paise: 200000,
        p_request_id: '99999999-9999-4999-8999-999999999999',
      }),
    ).not.toThrow();

    // Rejects original price <= selling price
    expect(() =>
      rpc.params.parse({
        p_store_id: '11111111-1111-4111-8111-111111111111',
        p_product_id: 'prod-1',
        p_offer_id: 'offer-1',
        p_expected_revision: 1,
        p_price_paise: 200000,
        p_original_price_paise: 150000,
        p_request_id: '99999999-9999-4999-8999-999999999999',
      }),
    ).toThrow();
  });
});

describe('S1B-2 review fixes (contracts)', () => {
  const base = {
    productId: 'devfx-sample',
    offerId: 'devfx-sample-offer',
    storeId: 'devfx-indigo-loom',
    variantId: 'devfx-sample-base',
    productName: 'Sample',
    thumbnail: null,
    sizeLabel: null,
    colorName: null,
    sku: null,
    stockQuantity: null,
    pricePaise: 100000,
    originalPricePaise: null,
    pendingPrice: null,
    isListed: false,
    moderationStatus: 'approved',
    revision: 1,
    updatedAt: '2026-11-12T10:00:00.000Z',
    stockStatus: 'unentered',
  };
  const pending = {
    requestId: '99999999-9999-4999-8999-999999999999',
    pricePaise: 300000,
    originalPricePaise: null,
    requestedAt: '2026-11-12T10:00:00.000Z',
    requestedBy: '00000000-0000-4000-8000-00000000f001',
  };

  it('D1: keeps the effective price and a pending price as separate fields', () => {
    const parsed = SellerInventoryItemSchema.parse({ ...base, pendingPrice: pending });
    expect(parsed.pricePaise).toBe(100000);
    expect(parsed.pendingPrice?.pricePaise).toBe(300000);
    expect(PendingPriceChangeSchema.safeParse({ ...pending, originalPricePaise: 200000 }).success).toBe(false);
  });

  it('D1: no price-review threshold is exported from the shared contract', async () => {
    const contracts: Record<string, unknown> = await import('../src');
    expect(contracts.evaluatePriceChangeReview).toBeUndefined();
    expect(contracts.DEFAULT_PRICING_POLICY).toBeUndefined();
    expect(PRICE_CHANGE_REVIEW_STATUSES).toEqual(['immediate', 'requires_review']);
  });

  it('D8: a missing price is null, never zero', () => {
    expect(SellerInventoryItemSchema.safeParse({ ...base, pricePaise: null }).success).toBe(true);
    expect(SellerInventoryItemSchema.safeParse({ ...base, pricePaise: 0 }).success).toBe(false);
  });

  it('D6: defines one canonical id for a variantless product', () => {
    expect(variantlessVariantId('devfx-sample')).toBe(`devfx-sample${VARIANTLESS_ID_SUFFIX}`);
    expect(() => variantlessVariantId('Not A Slug')).toThrow();
  });

  it('D3: a ledger entry needs a real user id and the request id; delta is null when the old count was unknown', () => {
    const entry = {
      id: 'adj-1',
      storeId: 'devfx-indigo-loom',
      productId: 'devfx-sample',
      variantId: 'devfx-sample-base',
      operation: 'set',
      previousQuantity: null,
      newQuantity: 4,
      adjustmentDelta: null,
      reason: 'Exact stock count recorded',
      requestId: '99999999-9999-4999-8999-999999999999',
      createdAt: '2026-11-12T10:00:00.000Z',
      userId: '00000000-0000-4000-8000-00000000f002',
      actorName: 'Fixture Staff',
    };
    expect(InventoryAdjustmentHistoryEntrySchema.safeParse(entry).success).toBe(true);
    expect(InventoryAdjustmentHistoryEntrySchema.safeParse({ ...entry, userId: 'system-actor' }).success).toBe(false);
    const { requestId: _omit, ...withoutRequest } = entry;
    expect(InventoryAdjustmentHistoryEntrySchema.safeParse(withoutRequest).success).toBe(false);
  });

  it('D12: stock parameters are whole numbers within the limit, and adjustments are non-zero', () => {
    const set = SellerInventoryRpc.seller_stock_set.params;
    const setBase = {
      p_store_id: 'devfx-indigo-loom',
      p_product_id: 'devfx-sample',
      p_variant_id: 'devfx-sample-base',
      p_expected_revision: 1,
      p_request_id: '99999999-9999-4999-8999-999999999999',
    };
    expect(set.safeParse({ ...setBase, p_stock_quantity: MAX_STOCK_QUANTITY }).success).toBe(true);
    expect(set.safeParse({ ...setBase, p_stock_quantity: MAX_STOCK_QUANTITY + 1 }).success).toBe(false);
    expect(set.safeParse({ ...setBase, p_stock_quantity: 2.5 }).success).toBe(false);
    const adjust = SellerInventoryRpc.seller_stock_adjust.params;
    const adjustBase = { ...setBase, p_reason: 'Audit' };
    expect(adjust.safeParse({ ...adjustBase, p_adjustment_delta: 0 }).success).toBe(false);
    expect(adjust.safeParse({ ...adjustBase, p_adjustment_delta: -3 }).success).toBe(true);
    expect(adjust.safeParse({ ...adjustBase, p_adjustment_delta: 1.5 }).success).toBe(false);
  });

  it('D12: list queries are bounded', () => {
    expect(InventoryListQuerySchema.safeParse({ pageSize: 500 }).success).toBe(false);
    expect(InventoryListQuerySchema.safeParse({ pageSize: 5 }).success).toBe(false);
    expect(InventoryListQuerySchema.safeParse({ page: 0 }).success).toBe(false);
    expect(InventoryListQuerySchema.safeParse({ page: 1.5 }).success).toBe(false);
  });
});
