import { Outlet } from 'react-router';
import { useActiveStore } from '../stores/active-store';
import { ButtonLink } from '../../shared/ui/Button';
import { PageHeader } from '../../shared/ui/PageHeader';
import { EmptyState } from '../../shared/ui/States';
import { canViewAnalytics } from './domain/analytics-access';

export function AnalyticsRoute() {
  const { membership, basePath } = useActiveStore();
  if (canViewAnalytics(membership)) return <Outlet />;

  const awaitingApproval = membership.storeStatus === 'draft' || membership.storeStatus === 'pending';
  return (
    <>
      <PageHeader title="Analytics" />
      <div data-testid="analytics-denied">
        <EmptyState
          icon="lock"
          title={awaitingApproval ? 'Analytics is available after your store is approved' : 'Your role cannot open analytics for this store'}
          actions={<ButtonLink to={basePath} variant="secondary">Back to overview</ButtonLink>}
        />
      </div>
    </>
  );
}
