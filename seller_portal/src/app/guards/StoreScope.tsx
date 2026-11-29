import { useMemo } from 'react';
import { useParams } from 'react-router';
import { StoreIdSchema } from '@myoon/contracts';
import { ActiveStoreContext, createActiveStore } from '../../features/stores/active-store';
import { useSellerContextQuery } from '../../features/stores/context-queries';
import { ButtonLink } from '../../shared/ui/Button';
import { EmptyState, ErrorState, LoadingState } from '../../shared/ui/States';
import { AppShell } from '../layout/AppShell';
import { CenteredLayout } from '../layout/CenteredLayout';
import { useRequiredSession } from '../session-context';

function StoreUnavailable() {
  return (
    <CenteredLayout>
      <EmptyState
        icon="store"
        title="This store is not available to your account"
        detail={<p>The link may be wrong, or your access to this store may have ended.</p>}
        actions={
          <ButtonLink to="/select-store" variant="secondary">
            See your stores
          </ButtonLink>
        }
      />
    </CenteredLayout>
  );
}

/**
 * Resolves `/s/:storeId` against the caller's memberships. A store the caller
 * does not belong to looks exactly like one that does not exist (S0 §8.1,
 * principle 5). The role found here only chooses what to render.
 */
export function StoreScope() {
  const session = useRequiredSession();
  const params = useParams();
  const contextQuery = useSellerContextQuery(session.userId);
  const parsedStoreId = StoreIdSchema.safeParse(params.storeId);

  const activeStore = useMemo(() => {
    if (!parsedStoreId.success || contextQuery.data === undefined) return null;
    const membership = contextQuery.data.memberships.find((m) => m.isActive && m.storeId === parsedStoreId.data);
    return membership === undefined ? null : createActiveStore(session, contextQuery.data, membership);
  }, [contextQuery.data, parsedStoreId.success, parsedStoreId.data, session]);

  if (!parsedStoreId.success) return <StoreUnavailable />;
  if (contextQuery.isPending) {
    return (
      <CenteredLayout workspace>
        <LoadingState label="Loading your store access" />
      </CenteredLayout>
    );
  }
  if (contextQuery.isError) {
    return (
      <CenteredLayout>
        <ErrorState error={contextQuery.error} onRetry={() => void contextQuery.refetch()} />
      </CenteredLayout>
    );
  }
  if (activeStore === null) return <StoreUnavailable />;

  return (
    <ActiveStoreContext value={activeStore}>
      <AppShell />
    </ActiveStoreContext>
  );
}
