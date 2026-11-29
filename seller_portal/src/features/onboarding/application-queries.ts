import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { RequestIdSchema, type RequestId, type SellerApplication } from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { useRequiredSession } from '../../app/session-context';
import { queryKeys } from '../../shared/lib/query-keys';
import type { ApplicationStepInput, SaveApplicationInput } from './domain/application-repository';

export function newApplicationRequestId(): RequestId {
  return RequestIdSchema.parse(crypto.randomUUID());
}

/** The signed-in user's own application. Keyed by user id, so accounts never share it. */
export function useApplication() {
  const { applications } = useRepositories();
  const session = useRequiredSession();
  return useQuery({
    queryKey: queryKeys.application(session.userId),
    queryFn: () => applications.get(),
    retry: false,
  });
}

/**
 * For Screens 2–6 (Step 03D): a rejected or withdrawn application is history, so the screens act as
 * if there were none and the next save starts a new application. The record itself is kept.
 */
export function useEditableApplication() {
  const { applications } = useRepositories();
  const session = useRequiredSession();
  return useQuery({
    queryKey: queryKeys.application(session.userId),
    queryFn: () => applications.get(),
    retry: false,
    select: (application: SellerApplication | null) =>
      application !== null && (application.status === 'rejected' || application.status === 'withdrawn') ? null : application,
  });
}

/**
 * After any application write — success or refusal — re-read the application and the seller
 * context (landing and store list depend on it). The cache is updated from the server answer
 * only; nothing is written optimistically.
 */
function useApplicationRefresh() {
  const queryClient = useQueryClient();
  const session = useRequiredSession();
  return {
    settle: async () => {
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: queryKeys.application(session.userId) }),
        queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) }),
      ]);
    },
    store: (application: SellerApplication) => {
      queryClient.setQueryData(queryKeys.application(session.userId), application);
    },
  };
}

export function useSaveApplication() {
  const { applications } = useRepositories();
  const refresh = useApplicationRefresh();
  return useMutation({
    mutationFn: (input: SaveApplicationInput) => applications.save(input),
    onSuccess: refresh.store,
    onSettled: refresh.settle,
  });
}

export function useSubmitApplication() {
  const { applications } = useRepositories();
  const refresh = useApplicationRefresh();
  return useMutation({
    mutationFn: (input: ApplicationStepInput) => applications.submit(input),
    onSuccess: refresh.store,
    onSettled: refresh.settle,
  });
}

export function useWithdrawApplication() {
  const { applications } = useRepositories();
  const refresh = useApplicationRefresh();
  return useMutation({
    mutationFn: (input: ApplicationStepInput & { reason: string | null }) => applications.withdraw(input),
    onSuccess: refresh.store,
    onSettled: refresh.settle,
  });
}
