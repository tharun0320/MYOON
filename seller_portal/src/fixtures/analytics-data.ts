import { RepositoryError, classifyStock, variantLabel } from '@myoon/contracts';
import type { AnalyticsFixtureData } from '../features/analytics/adapters/fixture-analytics-repository';
import type { AnalyticsStockRow } from '../features/analytics/domain/analytics-types';
import { FIXTURE_CATEGORIES } from './catalog-seed';
import type { OrderRecord } from './orders';
import type { CatalogRecord } from './products';

const CATEGORY_NAMES = new Map(FIXTURE_CATEGORIES.map((category) => [category.id, category.name]));

function stockRows(record: CatalogRecord): AnalyticsStockRow[] {
  const { content, productId } = record;
  if (content.hasVariants && content.variants.length > 0) {
    return content.variants.flatMap((variant) => variant.variantId === null ? [] : [{
      productId,
      productName: content.name,
      variantId: variant.variantId,
      label: variantLabel(variant),
      quantity: variant.stockQuantity,
      status: classifyStock(variant.stockQuantity),
    }]);
  }
  return [{
    productId,
    productName: content.name,
    variantId: null,
    label: null,
    quantity: content.baseStockQuantity,
    status: classifyStock(content.baseStockQuantity),
  }];
}

/** Take a single read-only snapshot of the authorized store's approved Analytics inputs. */
export function projectFixtureAnalytics(orders: readonly OrderRecord[], products: readonly CatalogRecord[]): AnalyticsFixtureData {
  const stock = products
    .filter((record) => record.offer.isListed && record.moderation.status === 'approved')
    .flatMap(stockRows);
  let unenteredRows = 0;
  let knownUnits = 0;
  for (const { quantity } of stock) {
    if (quantity === null) {
      unenteredRows++;
      continue;
    }
    if (!Number.isSafeInteger(quantity) || quantity < 0 || !Number.isSafeInteger(knownUnits + quantity)) {
      throw new RepositoryError('invalid', 'Recorded inventory cannot be verified.', { code: 'ANALYTICS_DATA_QUALITY' });
    }
    knownUnits += quantity;
  }

  return {
    orders: orders.map((order) => ({
      id: order.id,
      placedAt: order.placedAt,
      status: order.status,
      totalPaise: order.totals.totalPayablePaise,
      cancellationActor: order.cancellation?.actor ?? null,
      items: order.items.map(({ id, productId, name, variantId, size, color, quantity }) =>
        ({ id, productId, name, variantId, size, color, quantity })),
    })),
    catalog: products.map(({ productId, content, moderation, offer }) => ({
      productId,
      categoryId: content.categoryId,
      categoryName: content.categoryId === null ? null : (CATEGORY_NAMES.get(content.categoryId) ?? null),
      thumbnail: moderation.status === 'approved' ? (content.images[0] ?? null) : null,
      currentlyListed: moderation.status === 'approved' && offer.isListed,
    })),
    inventory: {
      knownUnits,
      unenteredRows,
      trackedRows: stock.length - unenteredRows,
      low: stock.filter((row) => row.status === 'low_stock'),
      out: stock.filter((row) => row.status === 'sold_out'),
    },
  };
}
