import { useLayoutEffect, useRef, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { isRepositoryError, RepositoryError } from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore, type ActiveStore } from '../stores/active-store';
import { canViewSupport } from './domain/support-access';
import type { SupportExpectedScope, SupportListRequest } from './domain/support-types';
import { normalizeSupportListRequest } from './domain/support-validation';

export function supportExpectedScope({ session, membership }: ActiveStore): SupportExpectedScope {
  const { role, storeStatus, isActive, joinedAt } = membership;
  return { userId: session.userId, role, storeStatus, isActive, joinedAt };
}

function supportKey({ session, membership }: ActiveStore) {
  return [
    'support', session.userId, membership.storeId, session.kind, membership.role, membership.storeStatus,
    membership.isActive, membership.joinedAt,
  ] as const;
}

export function useSupportScopeKey() {
  return JSON.stringify(supportKey(useActiveStore()));
}

export function useSupportTickets(request: SupportListRequest) {
  const { support, mode } = useRepositories();
  const active = useActiveStore();
  const { membership } = active;
  const scope = supportKey(active);
  const expectedScope = supportExpectedScope(active);
  const normalized = normalizeSupportListRequest(request);
  const { search, category, status, page, pageSize } = normalized;
  const enabled = mode === 'fixtures' && canViewSupport(membership);
  const run = useSupportRead();

  return useQuery({
    queryKey: [...scope, 'list', search, category, status, page, pageSize],
    enabled,
    gcTime: 0,
    retry: false,
    refetchOnWindowFocus: 'always',
    queryFn: ({ signal }) => run(enabled, () => support.list(membership.storeId, normalized, signal, expectedScope)),
  });
}

export function useSupportTicket(ticketId: string) {
  const { support, mode } = useRepositories();
  const active = useActiveStore();
  const { membership } = active;
  const scope = supportKey(active);
  const expectedScope = supportExpectedScope(active);
  const enabled = ticketId !== '' && mode === 'fixtures' && canViewSupport(membership);
  const run = useSupportRead();

  return useQuery({
    queryKey: [...scope, 'detail', ticketId],
    enabled,
    gcTime: 0,
    retry: false,
    refetchOnWindowFocus: 'always',
    queryFn: ({ signal }) => run(enabled, () => support.get(membership.storeId, ticketId, signal, expectedScope)),
  });
}

function useSupportRead() {
  const queryClient = useQueryClient();
  const { session } = useActiveStore();
  return async <T,>(enabled: boolean, read: () => Promise<T>) => {
    if (!enabled) throw new RepositoryError('unauthorised', 'Access to support tickets is unavailable.');
    try {
      return await read();
    } catch (error) {
      if (accessChanged(error)) {
        void queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
      }
      throw error;
    }
  };
}

/** Keep draft payloads out of the mutation cache. The keyed form owns and aborts its current submission. */
export function useSupportIntent() {
  const queryClient = useQueryClient();
  const scope = supportKey(useActiveStore());
  const inFlight = useRef<AbortController | null>(null);
  const intent = useRef<{ fingerprint: string; requestId: string } | null>(null);
  const [pending, setPending] = useState(false);

  useLayoutEffect(() => () => inFlight.current?.abort(), []);

  async function submit<T,>(payload: object, send: (id: string, signal: AbortSignal) => Promise<T>): Promise<T | undefined> {
    if (inFlight.current !== null) return undefined;
    const fingerprint = JSON.stringify(payload);
    if (intent.current?.fingerprint !== fingerprint) {
      intent.current = { fingerprint, requestId: crypto.randomUUID() };
    }
    const requestId = intent.current.requestId;
    const controller = new AbortController();
    inFlight.current = controller;
    setPending(true);
    try {
      const result = await send(requestId, controller.signal);
      if (controller.signal.aborted) return undefined;
      intent.current = null;
      void queryClient.invalidateQueries({ queryKey: scope });
      return result;
    } catch (error) {
      if (controller.signal.aborted) return undefined;
      if (accessChanged(error)) {
        void queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(scope[1]) });
      }
      throw error;
    } finally {
      inFlight.current = null;
      if (!controller.signal.aborted) setPending(false);
    }
  }

  return { pending, submit };
}

function accessChanged(error: unknown) {
  return isRepositoryError(error) && (error.kind === 'unauthorised' || error.kind === 'unauthenticated' || error.code === 'STORE_NOT_FOUND');
}
