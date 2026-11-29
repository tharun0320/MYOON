import { useEffect } from 'react';
import { Outlet, useLocation, useNavigate } from 'react-router';
import { useSessionQuery } from '../../features/auth/session-queries';
import {
  parseInviteParamsFromUrl,
  sanitizeSearchWithoutToken,
  scrubAcceptInviteBrowserUrl,
  stashInviteIntent,
} from '../../features/team/pending-invite-intent';
import { AuthRequiredState, ErrorState, LoadingState } from '../../shared/ui/States';
import { CenteredLayout } from '../layout/CenteredLayout';
import { SessionContext } from '../session-context';

/**
 * Shows the authentication-required state instead of the page when nobody is
 * signed in. This decides what to render; it is not a security boundary.
 */
export function RequireSession() {
  const sessionQuery = useSessionQuery();
  const location = useLocation();
  const navigate = useNavigate();

  useEffect(() => {
    if (sessionQuery.data !== null) return;
    if (location.pathname !== '/accept-invite') return;
    const parsed = parseInviteParamsFromUrl(location.search, location.hash);
    if (!parsed.hasUrlParams) return;

    stashInviteIntent({ storeId: parsed.storeId, token: parsed.token });
    scrubAcceptInviteBrowserUrl();
    void navigate('/accept-invite', { replace: true });
  }, [sessionQuery.data, location.pathname, location.search, location.hash, navigate]);

  if (sessionQuery.isPending) {
    return (
      <CenteredLayout workspace={location.pathname.startsWith('/s/')}>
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
  if (sessionQuery.data === null) {
    const returnTo =
      location.pathname === '/accept-invite'
        ? '/accept-invite'
        : `${location.pathname}${sanitizeSearchWithoutToken(location.search)}`;
    return (
      <CenteredLayout>
        <AuthRequiredState returnTo={returnTo} />
      </CenteredLayout>
    );
  }
  return (
    <SessionContext value={sessionQuery.data}>
      <Outlet />
    </SessionContext>
  );
}
