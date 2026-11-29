import { Navigate } from 'react-router';
import { useSessionQuery } from '../features/auth/session-queries';
import { resolveLanding, useSellerContextQuery } from '../features/stores/context-queries';
import type { SellerSession } from '../features/auth/domain/session-repository';
import { ErrorState, LoadingState } from '../shared/ui/States';
import { CenteredLayout } from './layout/CenteredLayout';
import { useRepositories } from './repositories';

function Landing({ session }: { session: SellerSession }) {
  const { mode } = useRepositories();
  const contextQuery = useSellerContextQuery(session.userId);
  if (contextQuery.isPending) {
    return (
      <CenteredLayout>
        <LoadingState label="Finding your stores" />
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
  const target = resolveLanding(contextQuery.data);
  switch (target.kind) {
    case 'store':
      return <Navigate to={target.path} replace />;
    case 'select-store':
      return <Navigate to="/select-store" replace />;
    case 'application-status':
      return <Navigate to={mode === 'fixtures' ? '/apply/status' : '/onboarding/status'} replace />;
    case 'resume-registration':
      return <Navigate to="/register" replace />;
    case 'onboarding':
      return <Navigate to="/onboarding/business" replace />;
    case 'apply':
      return <Navigate to="/apply" replace />;
  }
}

/** `/`: sends the user where S0 §9.4 step 3 says they belong. */
export function RootRedirect() {
  const sessionQuery = useSessionQuery();
  if (sessionQuery.isPending) {
    return (
      <CenteredLayout>
        <LoadingState label="Checking your session" />
      </CenteredLayout>
    );
  }
  if (sessionQuery.isError) {
    return (
      <CenteredLayout>
        <ErrorState error={sessionQuery.error} onRetry={() => void sessionQuery.refetch()} />
      </CenteredLayout>
    );
  }
  if (sessionQuery.data === null) return <Navigate to="/sign-in" replace />;
  return <Landing session={sessionQuery.data} />;
}
