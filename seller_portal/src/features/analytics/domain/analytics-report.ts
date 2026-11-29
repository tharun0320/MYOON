import { CancellationActorSchema, ORDER_STATUSES, RepositoryError, TimestampSchema } from '@myoon/contracts';
import type { CancellationActor, OrderStatus } from '@myoon/contracts';
import { ANALYTICS_DAY_MS, analyticsDateAt, resolveAnalyticsWindows } from './analytics-dates';
import type {
  AnalyticsBucket, AnalyticsCatalogProduct, AnalyticsCategory, AnalyticsInventory, AnalyticsItem, AnalyticsMetrics,
  AnalyticsOrder, AnalyticsPeriod, AnalyticsProduct, AnalyticsReport, AnalyticsRequest, AnalyticsVariant, AnalyticsWindow,
} from './analytics-types';

interface ReportOrder extends Omit<AnalyticsOrder, 'placedAt' | 'items'> {
  readonly time: number;
  readonly items: ReadonlyMap<string, AnalyticsItem> | null;
}

function dataQualityFailure(): never {
  throw new RepositoryError('invalid', 'Analytics could not be calculated because fixture records are inconsistent.', {
    code: 'ANALYTICS_DATA_QUALITY',
  });
}

function addAmount(total: number, amount: number, minimum = 0): number {
  const sum = total + amount;
  if (!Number.isSafeInteger(amount) || amount < minimum || !Number.isSafeInteger(sum)) dataQualityFailure();
  return sum;
}

function withinWindow(time: number, window: AnalyticsWindow): boolean {
  return time >= window.from && time < window.to;
}

function sameItem(first: AnalyticsItem, second: AnalyticsItem): boolean {
  return first.productId === second.productId && first.name === second.name && first.variantId === second.variantId &&
    first.size === second.size && first.color === second.color && first.quantity === second.quantity;
}

function uniqueItems(items: AnalyticsOrder['items']): ReportOrder['items'] {
  if (items === null) return null;
  const unique = new Map<string, AnalyticsItem>();
  for (const item of items) {
    const existing = unique.get(item.id);
    if (existing !== undefined && !sameItem(existing, item)) dataQualityFailure();
    unique.set(item.id, item);
  }
  return unique;
}

function sameItems(first: ReportOrder['items'], second: ReportOrder['items']): boolean {
  if (first === null || second === null) return first === second;
  if (first.size !== second.size) return false;
  for (const [id, item] of first) {
    const other = second.get(id);
    if (other === undefined || !sameItem(item, other)) return false;
  }
  return true;
}

function collectOrders(orders: readonly AnalyticsOrder[], current: AnalyticsWindow, previous: AnalyticsWindow | null, now: Date) {
  const dated = orders.map((order) => {
    if (!TimestampSchema.safeParse(order.placedAt).success) dataQualityFailure();
    const time = Date.parse(order.placedAt);
    if (!Number.isFinite(time)) dataQualityFailure();
    return { order, time };
  });
  const inScope = new Set(dated.filter(({ time }) => withinWindow(time, current) ||
    (previous !== null && withinWindow(time, previous))).map(({ order }) => order.id));
  const unique = new Map<string, ReportOrder>();
  const itemIds = new Set<string>();

  for (const { order, time } of dated) {
    if (!inScope.has(order.id)) continue;
    if (!ORDER_STATUSES.includes(order.status)) dataQualityFailure();
    const items = uniqueItems(order.items);
    const existing = unique.get(order.id);
    if (existing !== undefined) {
      if (existing.time !== time || existing.status !== order.status || existing.totalPaise !== order.totalPaise ||
        existing.cancellationActor !== order.cancellationActor || !sameItems(existing.items, items)) {
        dataQualityFailure();
      }
      continue;
    }
    if (items !== null) {
      for (const id of items.keys()) {
        if (itemIds.has(id)) dataQualityFailure();
        itemIds.add(id);
      }
    }
    unique.set(order.id, { id: order.id, time, status: order.status, totalPaise: order.totalPaise, items, cancellationActor: order.cancellationActor });
  }

  const observed = [...unique.values()].sort((first, second) => first.time - second.time || first.id.localeCompare(second.id));
  return {
    hasHistory: dated.some(({ time }) => time < now.getTime()),
    current: observed.filter(({ time }) => withinWindow(time, current)),
    previous: previous === null ? [] : observed.filter(({ time }) => withinWindow(time, previous)),
  };
}

function roundedAverage(total: number, count: number): number {
  const remainder = total % count;
  return (total - remainder) / count + Number(remainder >= Math.ceil(count / 2));
}

function summarize(orders: readonly ReportOrder[]): Pick<AnalyticsPeriod, 'metrics' | 'statuses' | 'actors'> & {
  itemCoverage: AnalyticsReport['itemCoverage'];
} {
  if (orders.length === 0) return { metrics: null, statuses: null, actors: null, itemCoverage: 'unavailable' };

  const statuses = Object.fromEntries(ORDER_STATUSES.map((status) => [status, 0])) as Record<OrderStatus, number>;
  const actors: Record<CancellationActor | 'unknown', number> = { customer: 0, seller: 0, system: 0, admin: 0, unknown: 0 };
  let gross = 0;
  let missingGross = false;
  let units = 0;
  let missingUnits = false;

  for (const order of orders) {
    statuses[order.status] += 1;
    if (order.status === 'cancelled') {
      const actor = CancellationActorSchema.safeParse(order.cancellationActor);
      actors[actor.success ? actor.data : 'unknown'] += 1;
    }
    if (order.status !== 'delivered') continue;

    if (order.totalPaise === null) missingGross = true;
    else gross = addAmount(gross, order.totalPaise);

    if (!order.items?.size) missingUnits = true;
    for (const item of order.items?.values() ?? []) {
      if (item.quantity === null) missingUnits = true;
      else units = addAmount(units, item.quantity, 1);
    }
  }

  const totalOrders = orders.length;
  const { delivered: deliveredOrders, cancelled: cancelledOrders } = statuses;
  const itemCoverage = missingUnits ? (units === 0 ? 'unavailable' : 'incomplete') : 'observed';
  const metrics: AnalyticsMetrics = {
    totalOrders,
    deliveredOrders,
    inProgressOrders: totalOrders - deliveredOrders - cancelledOrders,
    cancelledOrders,
    cancellationRate: cancelledOrders / totalOrders,
    deliveredValuePaise: missingGross ? null : gross,
    averagePaise: missingGross || deliveredOrders === 0 ? null : roundedAverage(gross, deliveredOrders),
    deliveredUnits: itemCoverage === 'unavailable' ? null : units,
  };
  return { metrics, statuses, actors, itemCoverage };
}

function reportPeriod(orders: readonly ReportOrder[], window: AnalyticsWindow): {
  period: AnalyticsPeriod;
  itemCoverage: AnalyticsReport['itemCoverage'];
} {
  const bucketDays = window.days > 30 ? 7 : 1;
  const bucketDuration = bucketDays * ANALYTICS_DAY_MS;
  const observed = new Map<number, ReportOrder[]>();
  for (const order of orders) {
    const bucketIndex = Math.floor((order.time - window.from) / bucketDuration);
    const bucket = observed.get(bucketIndex);
    if (bucket === undefined) observed.set(bucketIndex, [order]);
    else bucket.push(order);
  }
  const buckets: AnalyticsBucket[] = [];
  for (let startDay = 0; startDay < window.days; startDay += bucketDays) {
    const lastDay = Math.min(startDay + bucketDays, window.days) - 1;
    const { metrics } = summarize(observed.get(startDay / bucketDays) ?? []);
    buckets.push({
      startDate: analyticsDateAt(window.from + startDay * ANALYTICS_DAY_MS),
      endDate: analyticsDateAt(window.from + lastDay * ANALYTICS_DAY_MS),
      values: metrics === null ? null : {
        totalOrders: metrics.totalOrders,
        deliveredValuePaise: metrics.deliveredValuePaise,
        deliveredUnits: metrics.deliveredUnits,
      },
    });
  }

  const { metrics, statuses, actors, itemCoverage } = summarize(orders);
  const first = orders.at(0);
  const last = orders.at(-1);
  return {
    period: {
      window, coverage: orders.length === 0 ? 'empty' : 'partial', metrics, statuses, actors, buckets,
      firstObserved: first === undefined ? null : analyticsDateAt(first.time),
      lastObserved: last === undefined ? null : analyticsDateAt(last.time),
    },
    itemCoverage,
  };
}

function productBreakdowns(orders: readonly ReportOrder[], catalog: readonly AnalyticsCatalogProduct[]):
  Pick<AnalyticsReport, 'products' | 'categories' | 'currentAssortment'> {
  const catalogById = new Map(catalog.map((product) => [product.productId, product]));
  const productTotals = new Map<string, {
    name: string;
    units: number;
    orderIds: Set<string>;
    variants: Map<string, AnalyticsVariant>;
  }>();

  let hasDeliveredOrders = false;
  for (const order of orders) {
    if (order.status !== 'delivered') continue;
    hasDeliveredOrders = true;
    for (const { productId, name, variantId, size, color, quantity } of order.items?.values() ?? []) {
      let product = productTotals.get(productId);
      if (product === undefined) {
        product = { name, units: 0, orderIds: new Set(), variants: new Map() };
        productTotals.set(productId, product);
      }
      product.name = name;
      product.orderIds.add(order.id);
      if (quantity === null) continue;
      product.units = addAmount(product.units, quantity, 1);
      const key = JSON.stringify([variantId, size, color]);
      const units = addAmount(product.variants.get(key)?.units ?? 0, quantity, 1);
      product.variants.set(key, { variantId, size, color, units });
    }
  }

  const products: AnalyticsProduct[] = [];
  const categoryTotals = new Map<string | null, AnalyticsCategory>();
  let listedWithDeliveries = 0;
  for (const [id, { name, units, orderIds, variants }] of productTotals) {
    const entry = catalogById.get(id);
    if (entry?.currentlyListed === true) listedWithDeliveries += 1;
    if (units === 0) continue;
    products.push({
      id, name, units, orders: orderIds.size, catalogAvailable: entry !== undefined, image: entry?.thumbnail ?? null,
      variants: [...variants.values()].sort((first, second) => second.units - first.units),
    });

    const categoryId = entry?.categoryName ? entry.categoryId : null;
    const categoryName = categoryId === null ? 'Unknown or unavailable' : entry?.categoryName ?? 'Unknown or unavailable';
    const existing = categoryTotals.get(categoryId);
    categoryTotals.set(categoryId, { id: categoryId, name: categoryName, units: addAmount(existing?.units ?? 0, units) });
  }

  const byUnitsAndName = (first: { units: number; name: string }, second: { units: number; name: string }) =>
    second.units - first.units || first.name.localeCompare(second.name);
  const assortmentAvailable = orders.length > 0 && (!hasDeliveredOrders || productTotals.size > 0);
  return {
    products: products.sort(byUnitsAndName), categories: [...categoryTotals.values()].sort(byUnitsAndName),
    currentAssortment: {
      withRecordedDeliveries: assortmentAvailable ? listedWithDeliveries : null,
      withoutRecordedDeliveries: null,
    },
  };
}

export function buildAnalyticsReport(
  orders: readonly AnalyticsOrder[], catalog: readonly AnalyticsCatalogProduct[], inventory: AnalyticsInventory,
  request: AnalyticsRequest, now: Date,
): AnalyticsReport {
  const windows = resolveAnalyticsWindows(request, now);
  const observed = collectOrders(orders, windows.current, windows.previous, now);
  const current = reportPeriod(observed.current, windows.current);
  const previous = windows.previous === null ? null : reportPeriod(observed.previous, windows.previous).period;
  const changes = previous === null ? null : {
    totalOrders: null, deliveredOrders: null, inProgressOrders: null, cancelledOrders: null,
    cancellationRate: null, deliveredValuePaise: null, averagePaise: null, deliveredUnits: null,
  };

  return {
    generatedAt: now.toISOString(), hasHistory: observed.hasHistory,
    current: current.period, previous, changes, ...productBreakdowns(observed.current, catalog),
    itemCoverage: current.itemCoverage, inventory,
  };
}
