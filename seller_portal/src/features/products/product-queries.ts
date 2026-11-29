import { keepPreviousData, useMutation, useQueries, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  ProductIdSchema,
  RequestIdSchema,
  type ProductContent,
  type ProductDraftInput,
  type ProductId,
  type ProductListQuery,
  type RequestId,
  type SellerProductDetail,
  type SellerProductListItem,
} from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore } from '../stores/active-store';

export interface ProductCatalogStats {
  total: number;
  approved: number;
  activeListed: number;
  approvedUnlisted: number;
  pendingReview: number;
  pendingChangeRequests: number;
  rejected: number;
  suspended: number;
  draft: number;
}

export function newRequestId(): RequestId {
  return RequestIdSchema.parse(crypto.randomUUID());
}

export function useProductList(query: ProductListQuery, enabled = true) {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: queryKeys.productList(session.userId, membership.storeId, query),
    queryFn: () => products.list(membership.storeId, query),
    placeholderData: keepPreviousData,
    enabled,
    retry: false,
  });
}

/** Loads matching store products across pages when client-side category filtering is active. */
export function useCategoryFilteredProductList(
  query: Omit<ProductListQuery, 'page' | 'pageSize'>,
  categoryNameFilter: string | null,
) {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: [...queryKeys.products(session.userId, membership.storeId), 'category-filtered', query, categoryNameFilter],
    queryFn: async () => {
      const items: SellerProductListItem[] = [];
      for (let page = 1; page <= 10; page += 1) {
        const res = await products.list(membership.storeId, { ...query, page, pageSize: 50 });
        items.push(...res.items);
        if (items.length >= res.totalCount || res.items.length === 0) break;
      }
      return items.filter((item) => item.categoryName === categoryNameFilter);
    },
    enabled: categoryNameFilter !== null,
    placeholderData: keepPreviousData,
    retry: false,
  });
}

/** Exact summary counts across the store catalog without fabricating percentages or metrics. */
export function useProductCatalogStats() {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: [...queryKeys.products(session.userId, membership.storeId), 'summary'],
    queryFn: async (): Promise<ProductCatalogStats> => {
      const all: SellerProductListItem[] = [];
      let totalCount: number | null = null;
      for (let page = 1; page <= 10; page += 1) {
        const res = await products.list(membership.storeId, {
          search: '',
          status: 'all',
          stock: 'any',
          sort: 'updated_desc',
          page,
          pageSize: 50,
        });
        totalCount = res.totalCount;
        all.push(...res.items);
        if (all.length >= res.totalCount || res.items.length === 0) break;
      }

      let approved = 0;
      let activeListed = 0;
      let approvedUnlisted = 0;
      let pendingReview = 0;
      let pendingChangeRequests = 0;
      let rejected = 0;
      let suspended = 0;
      let draft = 0;
      for (const item of all) {
        if (item.hasPendingChangeRequest) pendingChangeRequests += 1;
        switch (item.moderationStatus) {
          case 'approved':
            approved += 1;
            if (item.isListed) activeListed += 1;
            else approvedUnlisted += 1;
            break;
          case 'pending_review':
            pendingReview += 1;
            break;
          case 'rejected':
            rejected += 1;
            break;
          case 'suspended':
            suspended += 1;
            break;
          case 'draft':
            draft += 1;
            break;
        }
      }
      return {
        total: totalCount ?? all.length,
        approved,
        activeListed,
        approvedUnlisted,
        pendingReview,
        pendingChangeRequests,
        rejected,
        suspended,
        draft,
      };
    },
    retry: false,
  });
}

/**
 * Hydrates full product detail (SKU summary and optional MRP) for the visible rows
 * using the existing product detail cache without altering list contracts.
 */
export function useProductDetailsMap(productIds: readonly ProductId[]) {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();
  const results = useQueries({
    queries: productIds.map((productId) => ({
      queryKey: queryKeys.product(session.userId, membership.storeId, productId),
      queryFn: () => products.get(membership.storeId, productId),
      staleTime: 30_000,
      retry: false,
    })),
  });
  const details = new Map<ProductId, SellerProductDetail>();
  for (const result of results) {
    if (result.data !== undefined) {
      details.set(result.data.productId, result.data);
    }
  }
  return details;
}

export function useProduct(productId: string) {
  const { products } = useRepositories();
  const { session, membership } = useActiveStore();
  const parsed = ProductIdSchema.safeParse(productId);
  return useQuery({
    queryKey: queryKeys.product(session.userId, membership.storeId, productId),
    queryFn: () => {
      if (!parsed.success) throw new Error('invalid product id');
      return products.get(membership.storeId, parsed.data);
    },
    retry: false,
  });
}

export function useCategories() {
  const { products } = useRepositories();
  return useQuery({ queryKey: queryKeys.categories, queryFn: () => products.listCategories(), staleTime: 5 * 60_000 });
}

/** After any catalog write, drop every cached product, inventory and dashboard view for this store. */
function useCatalogInvalidation() {
  const queryClient = useQueryClient();
  const { session, membership } = useActiveStore();
  return async (detail?: SellerProductDetail) => {
    if (detail !== undefined) {
      queryClient.setQueryData(queryKeys.product(session.userId, membership.storeId, detail.productId), detail);
    }
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.products(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.analytics(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.inventory(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard(session.userId, membership.storeId) }),
    ]);
  };
}

export function useCreateDraft() {
  const { products } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useCatalogInvalidation();
  return useMutation({
    mutationFn: (input: ProductDraftInput) => products.createDraft(membership.storeId, input),
    onSuccess: (detail) => invalidate(detail),
  });
}

export function useUpdateDraft(product: SellerProductDetail | undefined) {
  const { products } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useCatalogInvalidation();
  return useMutation({
    mutationFn: (input: ProductDraftInput) => {
      if (product === undefined) throw new Error('No product loaded');
      return products.updateDraft(membership.storeId, product.productId, product.revision, input);
    },
    onSuccess: (detail) => invalidate(detail),
  });
}

export function useSubmitProduct() {
  const { products } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useCatalogInvalidation();
  return useMutation({
    mutationFn: ({ product, requestId }: { product: SellerProductDetail; requestId: RequestId }) =>
      products.submit(membership.storeId, product.productId, product.revision, requestId),
    onSuccess: (detail) => invalidate(detail),
  });
}

export function useCreateChangeRequest(product: SellerProductDetail | undefined) {
  const { products } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useCatalogInvalidation();
  return useMutation({
    mutationFn: ({ content, requestId }: { content: ProductContent; requestId: RequestId }) => {
      if (product === undefined) throw new Error('No product loaded');
      return products.createChangeRequest(membership.storeId, product.productId, product.revision, content, requestId);
    },
    onSuccess: (detail) => invalidate(detail),
  });
}

export function useCancelChangeRequest() {
  const { products } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useCatalogInvalidation();
  return useMutation({
    mutationFn: ({ product, requestId }: { product: SellerProductDetail; requestId: RequestId }) => {
      if (product.changeRequest === null) throw new Error('No change request');
      return products.cancelChangeRequest(membership.storeId, product.productId, product.changeRequest.id, requestId);
    },
    onSuccess: (detail) => invalidate(detail),
  });
}

/** Toggle customer listing visibility via the existing offers activation contract. */
export function useToggleProductListing() {
  const { inventory } = useRepositories();
  const { membership } = useActiveStore();
  const invalidate = useCatalogInvalidation();
  return useMutation({
    mutationFn: ({ productId, offerId, isActive, requestId }: { productId: string; offerId: string; isActive: boolean; requestId: RequestId }) =>
      inventory.setActive({ storeId: membership.storeId, productId, offerId, isActive, requestId }),
    onSuccess: () => invalidate(),
  });
}
