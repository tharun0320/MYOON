import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  INVENTORY_PAGE_SIZE_MAX,
  RequestIdSchema,
  isRepositoryError,
  type InventoryListPage,
  type InventoryListQuery,
  type RequestId,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { queryKeys } from '../../../shared/lib/query-keys';
import { useActiveStore } from '../../stores/active-store';
import type {
  AdjustStockParams,
  SetActiveParams,
  SetPriceParams,
  SetStockParams,
} from '../domain/inventory-repository';

export function newRequestId(): RequestId {
  return RequestIdSchema.parse(crypto.randomUUID());
}

export function useInventoryList(query: InventoryListQuery, enabled = true) {
  const { inventory } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: queryKeys.inventoryList(session.userId, membership.storeId, query),
    queryFn: () => inventory.list(membership.storeId, query),
    enabled,
    // Keep placeholder rows strictly scoped to the same user + store so switching
    // stores or accounts never flashes the previous store's inventory while loading.
    placeholderData: (previousData, previousQuery) => {
      const prevKey = previousQuery?.queryKey;
      if (prevKey?.[0] === 'inventory' && prevKey[1] === session.userId && prevKey[2] === membership.storeId) {
        return previousData;
      }
      return undefined;
    },
    retry: false,
  });
}

/**
 * Fetches categories plus a store-scoped productId -> categoryName map using existing
 * `products.listCategories` and `products.list` contracts (read-only metadata enrichment).
 */
export function useInventoryCatalogMeta() {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();

  const categories = useQuery({
    queryKey: queryKeys.categories,
    queryFn: () => products.listCategories(),
    staleTime: 5 * 60 * 1000,
    retry: false,
  });

  const productCategories = useQuery({
    queryKey: ['products', session.userId, membership.storeId, 'inventory-category-map'] as const,
    queryFn: async () => {
      const pageSize = 50;
      const first = await products.list(membership.storeId, {
        search: '',
        status: 'all',
        stock: 'any',
        sort: 'updated_desc',
        page: 1,
        pageSize,
      });
      const all = [...first.items];
      const totalPages = Math.min(20, Math.max(1, Math.ceil(first.totalCount / pageSize)));
      if (totalPages > 1) {
        const rest = await Promise.all(
          Array.from({ length: totalPages - 1 }, (_, index) =>
            products.list(membership.storeId, {
              search: '',
              status: 'all',
              stock: 'any',
              sort: 'updated_desc',
              page: index + 2,
              pageSize,
            }),
          ),
        );
        for (const nextPage of rest) all.push(...nextPage.items);
      }
      return {
        totalProducts: first.totalCount,
        entries: all.map((p) => [p.productId, p.categoryName] as const),
      };
    },
    retry: false,
  });

  const categoryByProductId: ReadonlyMap<string, string | null> = new Map(productCategories.data?.entries ?? []);

  return {
    categories: categories.data ?? [],
    categoriesLoading: categories.isLoading,
    categoryByProductId,
    productCount: productCategories.data?.totalProducts ?? null,
    categoryMapReady: productCategories.isSuccess,
  };
}

/**
 * Client-side category filter over `inventory.list` when a Category is chosen, since
 * `InventoryListQuerySchema` does not expose `categoryId`. Computes paginated category
 * matches while preserving store-wide status counts returned by `inventory.list`.
 */
export function useCategoryFilteredInventoryList(
  baseQuery: Omit<InventoryListQuery, 'page' | 'pageSize'>,
  selectedCategoryName: string | null,
  categoryByProductId: ReadonlyMap<string, string | null>,
  categoryMapReady: boolean,
) {
  const { inventory } = useRepositories();
  const { session, membership } = useActiveStore();

  return useQuery({
    queryKey: [
      'inventory-category',
      session.userId,
      membership.storeId,
      baseQuery,
      selectedCategoryName,
    ] as const,
    enabled: selectedCategoryName !== null && categoryMapReady,
    queryFn: async (): Promise<InventoryListPage> => {
      const first = await inventory.list(membership.storeId, {
        ...baseQuery,
        page: 1,
        pageSize: INVENTORY_PAGE_SIZE_MAX,
      });
      const combined = [...first.items];
      const cappedPages = Math.min(20, first.totalPages);
      if (cappedPages > 1) {
        const rest = await Promise.all(
          Array.from({ length: cappedPages - 1 }, (_, index) =>
            inventory.list(membership.storeId, {
              ...baseQuery,
              page: index + 2,
              pageSize: INVENTORY_PAGE_SIZE_MAX,
            }),
          ),
        );
        for (const nextPage of rest) combined.push(...nextPage.items);
      }
      const items = combined.filter((item) => categoryByProductId.get(item.productId) === selectedCategoryName);
      return {
        items,
        totalCount: items.length,
        page: 1,
        pageSize: INVENTORY_PAGE_SIZE_MAX,
        totalPages: 1,
        inStockCount: first.inStockCount,
        lowStockCount: first.lowStockCount,
        soldOutCount: first.soldOutCount,
        unenteredCount: first.unenteredCount,
      };
    },
    retry: false,
  });
}

export function useInventoryHistory(variantId: string | null) {
  const { inventory } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: queryKeys.inventoryHistory(session.userId, membership.storeId, variantId ?? ''),
    queryFn: () => {
      if (!variantId) return [];
      return inventory.getAdjustmentHistory(membership.storeId, variantId);
    },
    enabled: variantId !== null,
    retry: false,
  });
}

/** After any inventory write, drop every cached view that shows stock, price or listing for this store. */
function useInventoryInvalidation() {
  const queryClient = useQueryClient();
  const { session, membership } = useActiveStore();
  return async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.inventory(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.analytics(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: ['inventory-category', session.userId, membership.storeId] }),
      queryClient.invalidateQueries({ queryKey: queryKeys.products(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard(session.userId, membership.storeId) }),
    ]);
  };
}

/** A revision conflict means our copy is stale: reload it so the dialog shows the latest figures. */
function useConflictReload() {
  const queryClient = useQueryClient();
  const { session, membership } = useActiveStore();
  return async (error: unknown) => {
    if (isRepositoryError(error) && error.code === 'REVISION_MISMATCH') {
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: queryKeys.inventory(session.userId, membership.storeId) }),
        queryClient.invalidateQueries({ queryKey: ['inventory-category', session.userId, membership.storeId] }),
      ]);
    }
  };
}

export function useSetStockMutation() {
  const { inventory } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useInventoryInvalidation();
  const reloadOnConflict = useConflictReload();
  return useMutation({
    mutationFn: (params: Omit<SetStockParams, 'storeId'> & { storeId?: SetStockParams['storeId'] }) => {
      const storeId = params.storeId ?? membership.storeId;
      return inventory.setStock({ ...params, storeId });
    },
    onSuccess: async () => {
      await invalidate();
    },
    onError: async (error) => {
      await reloadOnConflict(error);
    },
  });
}

export function useAdjustStockMutation() {
  const { inventory } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useInventoryInvalidation();
  const reloadOnConflict = useConflictReload();
  return useMutation({
    mutationFn: (params: Omit<AdjustStockParams, 'storeId'> & { storeId?: AdjustStockParams['storeId'] }) => {
      const storeId = params.storeId ?? membership.storeId;
      return inventory.adjustStock({ ...params, storeId });
    },
    onSuccess: async () => {
      await invalidate();
    },
    onError: async (error) => {
      await reloadOnConflict(error);
    },
  });
}

export function useSetPriceMutation() {
  const { inventory } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useInventoryInvalidation();
  const reloadOnConflict = useConflictReload();
  return useMutation({
    mutationFn: (params: Omit<SetPriceParams, 'storeId'> & { storeId?: SetPriceParams['storeId'] }) => {
      const storeId = params.storeId ?? membership.storeId;
      return inventory.setPrice({ ...params, storeId });
    },
    onSuccess: async () => {
      await invalidate();
    },
    onError: async (error) => {
      await reloadOnConflict(error);
    },
  });
}

export function useSetActiveMutation() {
  const { inventory } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useInventoryInvalidation();
  const reloadOnConflict = useConflictReload();
  return useMutation({
    mutationFn: (params: Omit<SetActiveParams, 'storeId'> & { storeId?: SetActiveParams['storeId'] }) => {
      const storeId = params.storeId ?? membership.storeId;
      return inventory.setActive({ ...params, storeId });
    },
    onSuccess: async () => {
      await invalidate();
    },
    onError: async (error) => {
      await reloadOnConflict(error);
    },
  });
}
