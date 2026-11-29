import { Outlet, useMatch } from 'react-router';
import { useRepositories } from '../../app/repositories';
import { useRequiredSession } from '../../app/session-context';
import { ButtonLink } from '../../shared/ui/Button';
import { PageHeader } from '../../shared/ui/PageHeader';
import { EmptyState } from '../../shared/ui/States';
import { useActiveStore } from '../stores/active-store';
import { canReadHelp, canViewSupport } from './domain/support-access';

export function SupportRoute() {
  const session = useRequiredSession();
  const { membership, basePath, session: activeSession } = useActiveStore();
  const { mode } = useRepositories();
  const createMatch = useMatch('/s/:storeId/support/new');
  const ticketMatch = useMatch('/s/:storeId/support/:ticketId');
  const canSeeHelp = session.userId === activeSession.userId && canReadHelp(membership);
  const isTicketRoute = ticketMatch !== null;
  if (canSeeHelp && (!isTicketRoute || (canViewSupport(membership) && mode === 'fixtures'))) {
    return <Outlet />;
  }

  return (
    <>
      <PageHeader title={createMatch === null ? 'Help & support' : 'Create a support request'} />
      <EmptyState
        icon="lock"
        title={!canSeeHelp ? 'Help & Support is unavailable' : createMatch === null ? 'This ticket is unavailable' : 'Request creation is unavailable'}
        detail={canSeeHelp && mode !== 'fixtures' ? <p>Support tickets are unavailable in this environment.</p> : undefined}
        actions={<ButtonLink to={canSeeHelp ? `${basePath}/support` : basePath} variant="secondary">{canSeeHelp ? 'Back to Help & Support' : 'Back to overview'}</ButtonLink>}
      />
    </>
  );
}
