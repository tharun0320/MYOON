import { describe, expect, it } from 'vitest';
import {
  ProductListQuerySchema,
  SELLER_RPC_CATALOG,
  SellerProductRpc,
  changedContentFields,
  contentEditMode,
  duplicateVariantIssues,
  paise,
  paiseToRupeesInput,
  parseRupeesToPaise,
  submissionIssues,
  type OfferTerms,
  type ProductContent,
} from '../src';

const content = (overrides: Partial<ProductContent> = {}): ProductContent => ({
  name: 'Kurta',
  description: 'Cotton kurta',
  categoryId: 'kurtas',
  brand: '',
  images: [{ kind: 'placeholder', id: 'img-1', tone: 0, altText: null }],
  hsn: { code: '6206', verification: 'unverified' },
  hasVariants: true,
  variants: [
    { variantId: null, sizeLabel: 'S', colorName: null, colorHex: null, sku: 'K-S', stockQuantity: 2 },
    { variantId: null, sizeLabel: 'M', colorName: null, colorHex: null, sku: 'K-M', stockQuantity: 0 },
  ],
  baseSku: null,
  baseStockQuantity: null,
  sizeGuide: null,
  ...overrides,
});
const offer: OfferTerms = { pricePaise: paise(189900), originalPricePaise: null, isListed: false };

describe('rupee input parsing', () => {
  it.each([
    ['1899', 189900],
    ['1,899.5', 189950],
    ['₹ 1,899.50', 189950],
    ['0.05', 5],
  ])('parses %s', (input, expected) => {
    expect(parseRupeesToPaise(input)).toBe(expected);
  });

  it.each(['', 'abc', '12.345', '-5', '1e3', '12..3'])('rejects %s', (input) => {
    expect(parseRupeesToPaise(input)).toBeNull();
  });

  it('round-trips for prefilling inputs', () => {
    expect(paiseToRupeesInput(paise(189950))).toBe('1899.50');
    expect(paiseToRupeesInput(paise(189900))).toBe('1899');
  });
});

describe('moderation edit modes', () => {
  it('maps every status', () => {
    expect(contentEditMode('draft')).toBe('edit_draft');
    expect(contentEditMode('rejected')).toBe('edit_draft');
    expect(contentEditMode('approved')).toBe('change_request');
    expect(contentEditMode('pending_review')).toBe('locked');
    expect(contentEditMode('suspended')).toBe('locked');
  });
});

describe('submission checks (mirror of proposed server checks)', () => {
  it('passes a complete product', () => {
    expect(submissionIssues(content(), offer)).toEqual([]);
  });

  it('lists every missing requirement', () => {
    const issues = submissionIssues(
      content({ description: null, categoryId: null, images: [], hsn: { code: null, verification: 'unverified' }, variants: [] }),
      { ...offer, pricePaise: null },
    );
    expect(issues.map((i) => i.path).sort()).toEqual(['categoryId', 'description', 'hsnCode', 'images', 'price', 'variants']);
  });

  it('requires stock and SKU on a product without variants', () => {
    const issues = submissionIssues(content({ hasVariants: false, variants: [] }), offer);
    expect(issues.map((i) => i.path)).toEqual(['baseStockQuantity', 'baseSku']);
  });

  it('finds duplicate size/colour rows and SKUs', () => {
    const issues = duplicateVariantIssues(
      content({
        variants: [
          { variantId: null, sizeLabel: 'S', colorName: 'Red', colorHex: null, sku: 'A', stockQuantity: 1 },
          { variantId: null, sizeLabel: 's', colorName: 'red', colorHex: null, sku: 'a', stockQuantity: 1 },
        ],
      }),
    );
    expect(issues).toHaveLength(2);
  });
});

describe('change detection', () => {
  it('reports only the customer-visible fields that changed', () => {
    const before = content();
    expect(changedContentFields(before, content({ name: 'New name', brand: 'X' }))).toEqual(['name', 'brand']);
    expect(changedContentFields(before, before)).toEqual([]);
  });
});

describe('list query defaults', () => {
  it('fills defaults and rejects odd page sizes', () => {
    expect(ProductListQuerySchema.parse({})).toEqual({ search: '', status: 'all', stock: 'any', sort: 'updated_desc', page: 1, pageSize: 10 });
    expect(ProductListQuerySchema.safeParse({ pageSize: 7 }).success).toBe(false);
  });
});

describe('proposed product RPCs', () => {
  it('lists every typed product RPC in the catalog as proposed', () => {
    for (const name of Object.keys(SellerProductRpc)) {
      const entry = SELLER_RPC_CATALOG.find((e) => e.name === name);
      expect(entry, name).toBeDefined();
      expect(entry?.stage).toBe('proposed_s0');
    }
  });

  it('requires a request id on every mutation', () => {
    for (const [name, rpc] of Object.entries(SellerProductRpc)) {
      if (name.endsWith('_list') || name.endsWith('_get')) continue;
      expect(Object.keys(rpc.params.shape), name).toContain('p_request_id');
    }
  });
});
