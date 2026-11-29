import { useState, type ReactNode } from 'react';
import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { createQueryClient } from './query-client';
import { RepositoriesContext, type SellerRepositories } from './repositories';

export function AppProviders({
  repositories,
  children,
  queryClient,
}: {
  repositories: SellerRepositories;
  children: ReactNode;
  queryClient?: QueryClient;
}) {
  const [client] = useState(() => queryClient ?? createQueryClient());
  return (
    <QueryClientProvider client={client}>
      <RepositoriesContext value={repositories}>{children}</RepositoriesContext>
    </QueryClientProvider>
  );
}
