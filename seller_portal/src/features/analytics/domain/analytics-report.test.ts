import { describe, expect, it } from 'vitest';
import { buildAnalyticsReport } from './analytics-report';
import type { AnalyticsCatalogProduct, AnalyticsInventory, AnalyticsItem, AnalyticsOrder } from './analytics-types';

const now = new Date('2026-11-25T04:00:00Z');
const request = { startDate: '2026-11-22', endDate: '2026-11-25', compare: false };
const inventory = { knownUnits: 3, unenteredRows: 1, trackedRows: 2, low: [], out: [] } satisfies AnalyticsInventory;

function item(id: string, overrides: Partial<AnalyticsItem> = {}): AnalyticsItem {
  return { id, productId: 'shirt', name: 'Recorded shirt', size: 'L', color: 'Red', variantId: 'red-l', quantity: 2, ...overrides };
}

function order(id: string, overrides: Partial<AnalyticsOrder> = {}): AnalyticsOrder {
  return { id, placedAt: '2026-11-22T08:00:00Z', status: 'delivered', totalPaise: 1_201, items: [item(`${id}-item`)], cancellationActor: null, ...overrides };
}

function report(orders: readonly AnalyticsOrder[], catalog: readonly AnalyticsCatalogProduct[] = []) {
  return buildAnalyticsReport(orders, catalog, inventory, request, now);
}

describe('Analytics reports', () => {
  it('uses half-open buckets, preserves gaps and reports observed zero from a non-delivered order', () => {
    const result = report([
      order('before', { placedAt: '2026-11-21T18:29:59.999Z' }),
      order('first', { placedAt: '2026-11-21T18:30:00Z' }),
      order('zero', { placedAt: '2026-11-24T09:00:00Z', status: 'packing' }),
      order('cutoff', { placedAt: '2026-11-25T04:00:00Z' }),
    ]);

    expect(result.generatedAt).toBe('2026-11-25T04:00:00.000Z');
    expect(result.current).toMatchObject({ coverage: 'partial', firstObserved: '2026-11-22', lastObserved: '2026-11-24' });
    expect(result.current.buckets).toEqual([
      { startDate: '2026-11-22', endDate: '2026-11-22', values: { totalOrders: 1, deliveredValuePaise: 1_201, deliveredUnits: 2 } },
      { startDate: '2026-11-23', endDate: '2026-11-23', values: null },
      { startDate: '2026-11-24', endDate: '2026-11-24', values: { totalOrders: 1, deliveredValuePaise: 0, deliveredUnits: 0 } },
      { startDate: '2026-11-25', endDate: '2026-11-25', values: null },
    ]);
    expect(result.inventory).toEqual(inventory);
  });

  it('distinguishes a selected period without observations from a store without history', () => {
    const emptyPeriod = report([order('older', { placedAt: '2026-08-01T08:00:00Z' })]);

    expect(emptyPeriod.hasHistory).toBe(true);
    expect(emptyPeriod.current).toMatchObject({ coverage: 'empty', metrics: null, firstObserved: null, lastObserved: null });
    expect(emptyPeriod.current.buckets.every((bucket) => bucket.values === null)).toBe(true);
    expect(report([]).hasHistory).toBe(false);
  });

  it('aligns seven-day bins by position with a short final bin and withholds comparison changes', () => {
    const result = buildAnalyticsReport([
      order('current', { placedAt: '2026-11-25T03:50:00Z' }),
      order('prior', { placedAt: '2026-10-25T03:50:00Z' }),
      order('prior-late', { placedAt: '2026-10-25T04:00:00Z' }),
    ], [], inventory, { startDate: '2026-10-26', endDate: '2026-11-25', compare: true }, now);

    expect(result.current.buckets.map(({ startDate, endDate }) => [startDate, endDate])).toEqual([
      ['2026-10-26', '2026-11-01'],
      ['2026-11-02', '2026-11-08'],
      ['2026-11-09', '2026-11-15'],
      ['2026-11-16', '2026-11-22'],
      ['2026-11-23', '2026-11-25'],
    ]);
    expect(result.previous?.buckets.at(-1)).toEqual({
      startDate: '2026-10-23', endDate: '2026-10-25',
      values: { totalOrders: 1, deliveredValuePaise: 1_201, deliveredUnits: 2 },
    });
    expect(result.changes).toEqual({
      totalOrders: null, deliveredOrders: null, inProgressOrders: null, cancelledOrders: null,
      deliveredValuePaise: null, averagePaise: null, deliveredUnits: null, cancellationRate: null,
    });
  });

  it('reconciles unique order statuses and terminal pre-delivery cancellation actors', () => {
    const delivered = order('delivered');
    const result = report([
      delivered, { ...delivered },
      order('another-delivered', { totalPaise: 1_200 }),
      order('seller', { status: 'cancelled', cancellationActor: 'seller' }),
      order('unknown', { status: 'cancelled' }),
      order('in-progress', { status: 'ready_for_delivery', cancellationActor: 'customer' }),
    ]);

    expect(result.current.metrics).toEqual({
      totalOrders: 5, deliveredOrders: 2, inProgressOrders: 1, cancelledOrders: 2,
      deliveredValuePaise: 2_401, averagePaise: 1_201, deliveredUnits: 4, cancellationRate: 0.4,
    });
    expect(result.current.statuses).toEqual({
      placed: 0, confirmed: 0, packing: 0, ready_for_delivery: 1, out_for_delivery: 0, delivered: 2, cancelled: 2,
    });
    expect(result.current.actors).toEqual({ customer: 0, seller: 1, system: 0, admin: 0, unknown: 1 });
  });

  it('attributes each distinct recorded item to its product, variant snapshot and current category', () => {
    const shirt = item('shirt-red');
    const skirt = item('skirt', { productId: 'skirt', name: 'Recorded skirt', quantity: 1 });
    const first = order('first', { items: [shirt, { ...shirt }, skirt] });
    const result = report([
      first, { ...first, items: [skirt, shirt] },
      order('second', {
        placedAt: '2026-11-23T09:00:00Z',
        items: [
          item('changed', { size: '42', quantity: 1 }),
          item('unknown', { color: null, size: null, variantId: null, quantity: 3 }),
          item('bag', { productId: 'bag', name: 'Recorded bag', quantity: 1 }),
        ],
      }),
    ], [
      { productId: 'shirt', categoryId: 'attire', categoryName: 'Attire', thumbnail: null },
      { productId: 'skirt', categoryId: 'attire', categoryName: 'Attire', thumbnail: null },
    ]);

    expect(result.current.metrics?.deliveredUnits).toBe(8);
    expect(result.categories).toEqual([
      { id: 'attire', name: 'Attire', units: 7 },
      { id: null, name: 'Unknown or unavailable', units: 1 },
    ]);
    expect(result.products).toEqual([
      {
        id: 'shirt', name: 'Recorded shirt', units: 6, orders: 2, image: null, catalogAvailable: true,
        variants: [
          { variantId: null, color: null, size: null, units: 3 },
          { variantId: 'red-l', color: 'Red', size: 'L', units: 2 },
          { variantId: 'red-l', color: 'Red', size: '42', units: 1 },
        ],
      },
      { id: 'bag', name: 'Recorded bag', units: 1, orders: 1, image: null, catalogAvailable: false, variants: [{ variantId: 'red-l', color: 'Red', size: 'L', units: 1 }] },
      { id: 'skirt', name: 'Recorded skirt', units: 1, orders: 1, image: null, catalogAvailable: true, variants: [{ variantId: 'red-l', color: 'Red', size: 'L', units: 1 }] },
    ]);
  });

  it('withholds a gross value when a delivered amount is missing and retains observed item subtotals', () => {
    const result = report([
      order('known'),
      order('missing-amount', { totalPaise: null, items: null }),
      order('unknown-quantity', { items: [item('unknown-quantity', { quantity: null })] }),
    ]);

    expect(result.current.metrics).toMatchObject({
      deliveredOrders: 3, deliveredValuePaise: null, averagePaise: null, deliveredUnits: 2,
    });
    expect(result.current.buckets[0]?.values).toMatchObject({ deliveredValuePaise: null, deliveredUnits: 2 });
    expect(result.itemCoverage).toBe('incomplete');
  });

  it('withholds delivered units when no quantity is recorded and average value without deliveries', () => {
    const missing = report([order('missing', { items: [] })]);
    const noDeliveries = report([order('pending', { status: 'confirmed' })]);

    expect(missing.current.metrics?.deliveredUnits).toBeNull();
    expect(missing.itemCoverage).toBe('unavailable');
    expect(missing.categories).toEqual([]);
    expect(noDeliveries.current.metrics).toMatchObject({ averagePaise: null, deliveredUnits: 0, deliveredValuePaise: 0 });
  });

  it('counts current listed products with recorded deliveries independently of quantities', () => {
    const catalog: AnalyticsCatalogProduct[] = [
      { productId: 'shirt', categoryId: null, categoryName: null, thumbnail: null, currentlyListed: true },
      { productId: 'pending', categoryId: null, categoryName: null, thumbnail: null, currentlyListed: true },
      { productId: 'unlisted', categoryId: null, categoryName: null, thumbnail: null, currentlyListed: false },
    ];
    const result = report([
      order('first', { items: [item('first', { quantity: null })] }),
      order('second', { items: [item('second')] }),
      order('pending', { status: 'packing', items: [item('pending', { productId: 'pending' })] }),
      order('unlisted', { items: [item('unlisted', { productId: 'unlisted' })] }),
    ], catalog);

    expect(result.currentAssortment).toEqual({ withRecordedDeliveries: 1, withoutRecordedDeliveries: null });
    expect(report([order('quantity-missing', { items: [item('quantity-missing', { quantity: null })] })], catalog)
      .currentAssortment.withRecordedDeliveries).toBe(1);
  });

  it('distinguishes zero recorded deliveries from unavailable assortment evidence', () => {
    expect(report([order('pending', { status: 'packing' })]).currentAssortment.withRecordedDeliveries).toBe(0);
    expect(report([order('missing', { items: null })]).currentAssortment.withRecordedDeliveries).toBeNull();
    expect(report([]).currentAssortment.withRecordedDeliveries).toBeNull();
  });

  it.each([
    ['order status', [order('duplicate'), order('duplicate', { status: 'cancelled' })]],
    ['order placement', [order('duplicate'), order('duplicate', { placedAt: '2026-08-01T08:00:00Z' })]],
    ['line quantity', [order('duplicate-line', { items: [item('same'), item('same', { quantity: 3 })] })]],
    ['line ownership', [order('one', { items: [item('same')] }), order('two', { items: [item('same')] })]],
  ])('fails on conflicting duplicate %s', (_, orders) => {
    expect(() => report(orders)).toThrow(expect.objectContaining({ code: 'ANALYTICS_DATA_QUALITY' }));
  });

  it.each([
    ['unsafe amount', [order('unsafe', { totalPaise: Number.MAX_SAFE_INTEGER + 1 })]],
    ['overflowing amount', [order('max', { totalPaise: Number.MAX_SAFE_INTEGER }), order('over')]],
    ['overflowing quantity', [order('max', { items: [item('max', { quantity: Number.MAX_SAFE_INTEGER })] }), order('over')]],
  ])('rejects %s', (_, orders) => {
    expect(() => report(orders)).toThrow(expect.objectContaining({ code: 'ANALYTICS_DATA_QUALITY' }));
  });
});
