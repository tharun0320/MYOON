import { useQuery, useQueryClient } from '@tanstack/react-query';
import { isRepositoryError, RepositoryError } from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore } from '../stores/active-store';
import { canViewAnalytics } from './domain/analytics-access';
import type { AnalyticsRequest } from './domain/analytics-types';

export function useAnalyticsReport(request: AnalyticsRequest | null) {
  const { analytics } = useRepositories();
  const { session, membership } = useActiveStore();
  const queryClient = useQueryClient();
  const allowed = canViewAnalytics(membership);

  return useQuery({
    queryKey: [
      ...queryKeys.analytics(session.userId, membership.storeId), membership.role, membership.storeStatus, membership.isActive,
      request?.startDate, request?.endDate, request?.compare,
    ] as const,
    enabled: allowed && request !== null,
    gcTime: 0,
    retry: false,
    refetchOnWindowFocus: 'always',
    queryFn: async ({ signal }) => {
      if (!allowed) throw new RepositoryError('unauthorised', 'Analytics access is unavailable.');
      if (request === null) throw new RepositoryError('invalid', 'Choose a reporting period.');
      try {
        return await analytics.getReport(membership.storeId, request, signal);
      } catch (error) {
        if (isRepositoryError(error) &&
            (error.kind === 'unauthorised' || error.kind === 'unauthenticated' || error.kind === 'not_found')) {
          void queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
        }
        throw error;
      }
    },
  });
}
