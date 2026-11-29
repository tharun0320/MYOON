import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  isRepositoryError,
  RepositoryError,
  type SellerStoreDetails,
  type StoreHour,
  type StoreHourException,
  type StoreId,
} from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import type { SellerSession } from '../auth/domain/session-repository';
import { useActiveStore } from '../stores/active-store';
import type { StoreExceptionSetOptions, StoreProfileUpdateInput } from './domain/store-repository';

export function useStoreDetails(storeId: StoreId) {
  const { store } = useRepositories();
  const { session } = useActiveStore();

  return useQuery({
    queryKey: queryKeys.storeDetails(session.userId, storeId),
    queryFn: async ({ signal }) => {
      const details = await store.getStore(storeId);
      signal.throwIfAborted();
      if (details.profile.id !== storeId) throw new RepositoryError('not_found', 'Store details are unavailable.');
      return details;
    },
  });
}

function useStoreWriteSync(storeId: StoreId) {
  const { session } = useActiveStore();
  const queryClient = useQueryClient();
  const detailKey = queryKeys.storeDetails(session.userId, storeId);

  function isCurrentAccount() {
    return queryClient.getQueryData<SellerSession | null>(queryKeys.session)?.userId === session.userId;
  }

  async function refresh(includeMembership = false) {
    if (!isCurrentAccount()) return;
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.store(session.userId, storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard(session.userId, storeId) }),
      ...(includeMembership ? [queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) })] : []),
    ]);
  }

  return {
    onError: async (error: unknown) => {
      if (isRepositoryError(error) && (error.code === 'REVISION_MISMATCH' || error.code === 'DUPLICATE_DATE')) {
        await refresh();
      }
    },
    applyResult: async (apply: (current: SellerStoreDetails) => SellerStoreDetails, includeMembership = false) => {
      if (!isCurrentAccount()) return;
      await queryClient.cancelQueries({ queryKey: detailKey, exact: true });
      if (!isCurrentAccount()) return;

      // Keep the successful write visible even if the subsequent refresh fails.
      queryClient.setQueryData<SellerStoreDetails>(detailKey, (current) => current === undefined ? undefined : apply(current));
      await refresh(includeMembership);
    },
  };
}

export function useUpdateProfileMutation(storeId: StoreId) {
  const { store } = useRepositories();
  const sync = useStoreWriteSync(storeId);

  return useMutation({
    mutationFn: (input: StoreProfileUpdateInput) => store.updateProfile(storeId, input),
    onSuccess: (profile) => sync.applyResult((current) =>
      profile.id === storeId && profile.revision >= current.profile.revision ? { ...current, profile } : current, true),
    onError: sync.onError,
  });
}

export function useReplaceHoursMutation(storeId: StoreId) {
  const { store } = useRepositories();
  const sync = useStoreWriteSync(storeId);

  return useMutation({
    mutationFn: (input: { expectedRevision: number; hours: readonly StoreHour[] }) =>
      store.replaceHours(storeId, input.expectedRevision, input.hours),
    onSuccess: ({ scheduleRevision, weeklyHours }) => sync.applyResult((current) =>
      scheduleRevision === current.scheduleRevision + 1 ? { ...current, scheduleRevision, weeklyHours: [...weeklyHours] } : current),
    onError: sync.onError,
  });
}

export function useSetExceptionMutation(storeId: StoreId) {
  const { store } = useRepositories();
  const sync = useStoreWriteSync(storeId);

  return useMutation({
    mutationFn: (input: {
      expectedRevision: number;
      exception: StoreHourException;
      options?: StoreExceptionSetOptions;
    }) => store.setException(storeId, input.expectedRevision, input.exception, input.options),
    onSuccess: ({ scheduleRevision, exception }) => sync.applyResult((current) => scheduleRevision === current.scheduleRevision + 1
      ? {
          ...current,
          scheduleRevision,
          exceptions: [...current.exceptions.filter((previous) => previous.localDate !== exception.localDate), exception]
            .sort((a, b) => a.localDate.localeCompare(b.localDate)),
        }
      : current),
    onError: sync.onError,
  });
}

export function useDeleteExceptionMutation(storeId: StoreId) {
  const { store } = useRepositories();
  const sync = useStoreWriteSync(storeId);

  return useMutation({
    mutationFn: (input: { expectedRevision: number; localDate: string }) =>
      store.deleteException(storeId, input.expectedRevision, input.localDate),
    onSuccess: ({ scheduleRevision, localDate }) => sync.applyResult((current) => scheduleRevision === current.scheduleRevision + 1
      ? { ...current, scheduleRevision, exceptions: current.exceptions.filter((exception) => exception.localDate !== localDate) }
      : current),
    onError: sync.onError,
  });
}
