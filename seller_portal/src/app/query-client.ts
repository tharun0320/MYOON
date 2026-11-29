import { QueryClient } from '@tanstack/react-query';
import { isRepositoryError } from '@myoon/contracts';

export function createQueryClient(): QueryClient {
  return new QueryClient({
    defaultOptions: {
      queries: {
        // Retry only failures the error mapper marks as retryable, at most twice.
        retry: (failureCount, error) => failureCount < 2 && isRepositoryError(error) && error.retryable,
        refetchOnWindowFocus: false,
      },
      // Mutations are never retried automatically (S0 §9.5).
      mutations: { retry: false },
    },
  });
}
