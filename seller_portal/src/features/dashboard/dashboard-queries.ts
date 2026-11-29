import { useQueries, useQuery } from '@tanstack/react-query';
import type { ProductId, ProductImage, StoreId } from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore } from '../stores/active-store';
import type { SalesRange } from './domain/sales-report-repository';

export function useDashboardQuery() {
  const { dashboard } = useRepositories();
  const { session, membership } = useActiveStore();
  const storeId: StoreId = membership.storeId;
  return useQuery({
    queryKey: queryKeys.dashboard(session.userId, storeId),
    queryFn: () => dashboard.getSummary(storeId),
    staleTime: 15_000,
    retry: false,
  });
}

/** Delivered sales per day (PROPOSED port). Keyed under the dashboard, so it refreshes with it. */
export function useSalesReportQuery(range: SalesRange, enabled: boolean) {
  const { salesReport } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: queryKeys.salesReport(session.userId, membership.storeId, range),
    queryFn: () => salesReport.getReport(membership.storeId, range),
    staleTime: 15_000,
    retry: false,
    enabled,
  });
}

/**
 * Cover photos for the dashboard's thumbnails: each order's first item (order detail) and each
 * product's first image (product detail). Same queries and keys as the order and product pages,
 * so opening them later is instant. A product that cannot be read just shows no photo.
 */
export function useProductCovers(productIds: readonly ProductId[]): ReadonlyMap<ProductId, ProductImage | null | undefined> {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();
  const unique = [...new Set(productIds)];
  const results = useQueries({
    queries: unique.map((productId) => ({
      queryKey: queryKeys.product(session.userId, membership.storeId, productId),
      queryFn: () => products.get(membership.storeId, productId),
      retry: false,
    })),
  });
  // undefined while loading; null when there is no photo or it cannot be read.
  return new Map(unique.map((productId, index) => {
    const result = results[index];
    return [productId, result?.isPending === true ? undefined : (result?.data?.content.images[0] ?? null)];
  }));
}

/** The first item's product for each order (order detail), for the recent-orders thumbnails. */
export function useFirstProducts(orderIds: readonly string[]): ReadonlyMap<string, { productId: ProductId; name: string }> {
  const { orders } = useRepositories();
  const { session, membership } = useActiveStore();
  const results = useQueries({
    queries: orderIds.map((orderId) => ({
      queryKey: queryKeys.order(session.userId, membership.storeId, orderId),
      queryFn: () => orders.get(membership.storeId, orderId),
      retry: false,
    })),
  });
  const first = new Map<string, { productId: ProductId; name: string }>();
  orderIds.forEach((orderId, index) => {
    const item = results[index]?.data?.items[0];
    if (item !== undefined) first.set(orderId, { productId: item.productId, name: item.name });
  });
  return first;
}
