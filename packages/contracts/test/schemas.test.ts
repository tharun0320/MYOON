import { describe, expect, it } from 'vitest';
import {
  ORDER_STATUSES,
  OrderReferenceSchema,
  ProductSummarySchema,
  SELLER_RPC_CATALOG,
  StoreIdSchema,
  classifyInventory,
  rpcStage,
} from '../src';

describe('domain schemas', () => {
  it('matches the SQL slug and order reference patterns', () => {
    expect(StoreIdSchema.safeParse('devfx-indigo-loom').success).toBe(true);
    expect(StoreIdSchema.safeParse('Bad Id').success).toBe(false);
    expect(OrderReferenceSchema.safeParse('MY-20261112-AB12').success).toBe(true);
    expect(OrderReferenceSchema.safeParse('MY-2026-AB12').success).toBe(false);
  });

  it('mirrors the orders.order_status constraint', () => {
    expect(ORDER_STATUSES).toEqual([
      'placed',
      'confirmed',
      'packing',
      'ready_for_delivery',
      'out_for_delivery',
      'delivered',
      'cancelled',
    ]);
  });

  it('rejects an original price that is not higher than the price', () => {
    const base = {
      productId: 'p-1',
      offerId: 'o-1',
      storeId: 's-1',
      name: 'Kurta',
      brand: '',
      categoryLabel: 'Kurtas',
      imageUrl: null,
      pricePaise: 100000,
      productIsActive: true,
      offerIsActive: true,
      offerInventory: { stockQuantity: 2, inStock: true },
      variants: [],
    };
    expect(ProductSummarySchema.safeParse({ ...base, originalPricePaise: 120000 }).success).toBe(true);
    expect(ProductSummarySchema.safeParse({ ...base, originalPricePaise: 100000 }).success).toBe(false);
  });

  it('classifies inventory', () => {
    expect(classifyInventory({ stockQuantity: null, inStock: true })).toBe('untracked');
    expect(classifyInventory({ stockQuantity: 0, inStock: false })).toBe('out_of_stock');
    expect(classifyInventory({ stockQuantity: 2, inStock: true })).toBe('low');
    expect(classifyInventory({ stockQuantity: 12, inStock: true })).toBe('ok');
  });
});

describe('RPC catalog', () => {
  it('never claims a seller RPC is hosted', () => {
    expect(SELLER_RPC_CATALOG.some((entry) => (entry.stage as string) === 'hosted_dev')).toBe(false);
  });

  it('marks S0 names as proposed and Orders RPCs as on-hold proposals', () => {
    expect(rpcStage('seller_context')).toBe('proposed_s0');
    expect(rpcStage('seller_dashboard_summary')).toBe('proposed_s0');
    expect(rpcStage('order_confirm')).toBe('local_proposal_on_hold');
  });

  it('has unique names', () => {
    const names = SELLER_RPC_CATALOG.map((e) => e.name);
    expect(new Set(names).size).toBe(names.length);
  });
});
