import { useQuery, useQueryClient } from '@tanstack/react-query';
import { isRepositoryError, type StoreId, type UserId } from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore } from '../stores/active-store';
import { canViewPaymentsHint } from './domain/payments-access';
import type { TransactionListQuery } from './domain/payments-types';

export const paymentsKeys = {
  store: (userId: UserId, storeId: StoreId) => ['payments', userId, storeId] as const,
  overview: (userId: UserId, storeId: StoreId) => ['payments', userId, storeId, 'overview'] as const,
  transactions: (userId: UserId, storeId: StoreId, query: TransactionListQuery) =>
    ['payments', userId, storeId, 'transactions', query] as const,
  settlements: (userId: UserId, storeId: StoreId) => ['payments', userId, storeId, 'settlements'] as const,
  settlementDetail: (userId: UserId, storeId: StoreId, settlementId: string) =>
    ['payments', userId, storeId, 'settlements', settlementId] as const,
};

function isAccessOrScopeFailure(error: unknown): boolean {
  return (
    isRepositoryError(error) &&
    (error.kind === 'unauthorised' || error.kind === 'not_found' || error.kind === 'unauthenticated')
  );
}

function useAuthorizedPaymentsScope() {
  const { session, membership } = useActiveStore();
  const allowed = canViewPaymentsHint(membership.role, membership.storeStatus);
  return { session, membership, allowed };
}

export function usePaymentsOverview() {
  const { payments } = useRepositories();
  const { session, membership, allowed } = useAuthorizedPaymentsScope();
  const queryClient = useQueryClient();

  return useQuery({
    queryKey: paymentsKeys.overview(session.userId, membership.storeId),
    queryFn: async () => {
      try {
        return await payments.getOverview(membership.storeId);
      } catch (error: unknown) {
        if (isAccessOrScopeFailure(error)) {
          await queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
        }
        throw error;
      }
    },
    enabled: allowed,
    retry: false,
  });
}

export function usePaymentTransactions(query: TransactionListQuery, enabled = true) {
  const { payments } = useRepositories();
  const { session, membership, allowed } = useAuthorizedPaymentsScope();
  const queryClient = useQueryClient();

  return useQuery({
    queryKey: paymentsKeys.transactions(session.userId, membership.storeId, query),
    queryFn: async () => {
      try {
        return await payments.listTransactions(membership.storeId, query);
      } catch (error: unknown) {
        if (isAccessOrScopeFailure(error)) {
          await queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
        }
        throw error;
      }
    },
    enabled: allowed && enabled,
    retry: false,
  });
}

export function usePaymentSettlements(enabled = true) {
  const { payments } = useRepositories();
  const { session, membership, allowed } = useAuthorizedPaymentsScope();
  const queryClient = useQueryClient();

  return useQuery({
    queryKey: paymentsKeys.settlements(session.userId, membership.storeId),
    queryFn: async () => {
      try {
        return await payments.listSettlements(membership.storeId);
      } catch (error: unknown) {
        if (isAccessOrScopeFailure(error)) {
          await queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
        }
        throw error;
      }
    },
    enabled: allowed && enabled,
    retry: false,
  });
}

export function useSettlementDetail(settlementId: string) {
  const { payments } = useRepositories();
  const { session, membership, allowed } = useAuthorizedPaymentsScope();
  const queryClient = useQueryClient();

  return useQuery({
    queryKey: paymentsKeys.settlementDetail(session.userId, membership.storeId, settlementId),
    queryFn: async () => {
      try {
        return await payments.getSettlementDetail(membership.storeId, settlementId);
      } catch (error: unknown) {
        if (isAccessOrScopeFailure(error)) {
          await queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
        }
        throw error;
      }
    },
    enabled: allowed && settlementId.trim() !== '',
    retry: false,
  });
}
