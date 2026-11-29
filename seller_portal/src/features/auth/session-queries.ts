import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { clearStashedInviteIntent } from '../team/pending-invite-intent';

export function sanitizeReturnTo(raw: string | null | undefined): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed.startsWith('/') || trimmed.startsWith('//') || trimmed.startsWith('/sign-in')) {
    return null;
  }
  // Never propagate invitation bearer tokens in query parameters.
  if (/[?&#]token=/i.test(trimmed)) {
    return null;
  }
  return trimmed;
}

export function useSessionQuery() {
  const { session } = useRepositories();
  return useQuery({ queryKey: queryKeys.session, queryFn: () => session.getSession(), staleTime: Infinity });
}

/**
 * Signs out and drops every cached query so nothing from this account can be
 * shown to the next one (S0 §8.5, threat T8).
 */
export function useSignOut() {
  const { session } = useRepositories();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  return useMutation({
    mutationFn: () => session.signOut(),
    onSuccess: async () => {
      clearStashedInviteIntent();
      queryClient.clear();
      await navigate('/sign-in', { replace: true });
    },
  });
}

/** Fixture-only: start a synthetic session, then resolve the landing route. */
export function useStartFixtureSession(returnTo?: string | null) {
  const { fixtureControls } = useRepositories();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  return useMutation({
    mutationFn: async (personaId: string) => {
      if (fixtureControls === null) throw new Error('Fixture controls are not available in this build.');
      await fixtureControls.startSession(personaId);
    },
    onSuccess: async () => {
      queryClient.clear();
      const target = sanitizeReturnTo(returnTo) ?? '/';
      if (!target.startsWith('/accept-invite')) {
        clearStashedInviteIntent();
      }
      await navigate(target, { replace: true });
    },
  });
}
