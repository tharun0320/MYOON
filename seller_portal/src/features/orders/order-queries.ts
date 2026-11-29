import { keepPreviousData, useInfiniteQuery, useMutation, useQueries, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  RequestIdSchema,
  type RequestId,
  type SellerAdvanceTarget,
  type SellerOrderDetail,
  type SellerOrderListQuery,
} from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore } from '../stores/active-store';
import type { SellerCancellationDecision } from './domain/order-repository';

export const ORDER_PAGE_SIZE = 20;

export function newHandoverRequestId(): RequestId {
  return RequestIdSchema.parse(crypto.randomUUID());
}

export type OrderListFilters = Omit<SellerOrderListQuery, 'cursor' | 'limit'>;

/** Keyset pages: each page asks for the orders after the previous page's cursor. */
export function useOrderList(filters: OrderListFilters) {
  const { orders } = useRepositories();
  const { session, membership } = useActiveStore();
  const keyFilters = { ...filters, limit: ORDER_PAGE_SIZE };
  return useInfiniteQuery({
    queryKey: queryKeys.orderList(session.userId, membership.storeId, keyFilters),
    queryFn: ({ pageParam }) => orders.list(membership.storeId, { ...keyFilters, cursor: pageParam }),
    initialPageParam: null as string | null,
    getNextPageParam: (lastPage) => lastPage.nextCursor,
    placeholderData: keepPreviousData,
    retry: false,
  });
}

export function useOrder(orderId: string) {
  const { orders } = useRepositories();
  const { session, membership } = useActiveStore();
  return useQuery({
    queryKey: queryKeys.order(session.userId, membership.storeId, orderId),
    queryFn: () => orders.get(membership.storeId, orderId),
    retry: false,
  });
}

/** Batch detail queries for visible order rows so product thumbnails, item names and row actions reuse the detail cache. */
export function useOrderDetailsMap(orderIds: readonly string[]): ReadonlyMap<string, SellerOrderDetail> {
  const { orders } = useRepositories();
  const { session, membership } = useActiveStore();
  const unique = [...new Set(orderIds)];
  const results = useQueries({
    queries: unique.map((orderId) => ({
      queryKey: queryKeys.order(session.userId, membership.storeId, orderId),
      queryFn: () => orders.get(membership.storeId, orderId),
      retry: false,
    })),
  });
  const details = new Map<string, SellerOrderDetail>();
  unique.forEach((orderId, index) => {
    const data = results[index]?.data;
    if (data !== undefined) details.set(orderId, data);
  });
  return details;
}

/**
 * After any order mutation — success, refusal or conflict — re-read from the server.
 * Nothing is updated optimistically: the screen only ever shows a status the server returned.
 * A cancellation also restores stock, so inventory, products and the dashboard are refreshed too.
 */
function useOrderRefresh() {
  const queryClient = useQueryClient();
  const { session, membership } = useActiveStore();
  return async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.orders(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.analytics(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.inventory(session.userId, membership.storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.products(session.userId, membership.storeId) }),
    ]);
  };
}

export function useAdvanceOrder(orderId: string) {
  const { orders } = useRepositories();
  const { membership } = useActiveStore();
  const refresh = useOrderRefresh();
  return useMutation({
    mutationFn: ({ target, notes }: { target: SellerAdvanceTarget; notes: string | null }) =>
      orders.advance(membership.storeId, orderId, target, notes),
    onSettled: refresh,
  });
}

export function useCancelOrder(orderId: string) {
  const { orders } = useRepositories();
  const { membership } = useActiveStore();
  const refresh = useOrderRefresh();
  return useMutation({
    mutationFn: ({ reason }: { reason: string }) => orders.cancel(membership.storeId, orderId, reason),
    onSettled: refresh,
  });
}

export function useReviewCancellation() {
  const { orders } = useRepositories();
  const { membership } = useActiveStore();
  const refresh = useOrderRefresh();
  return useMutation({
    mutationFn: ({ requestId, decision, notes }: { requestId: string; decision: SellerCancellationDecision; notes: string | null }) =>
      orders.reviewCancellation(membership.storeId, requestId, decision, notes),
    onSettled: refresh,
  });
}

export function useAcknowledgeHandover(orderId: string) {
  const { orders } = useRepositories();
  const { membership } = useActiveStore();
  const refresh = useOrderRefresh();
  return useMutation({
    mutationFn: ({ assignmentId, requestId }: { assignmentId: string; requestId: RequestId }) =>
      orders.acknowledgeHandover(membership.storeId, orderId, assignmentId, requestId),
    onSettled: refresh,
  });
}
