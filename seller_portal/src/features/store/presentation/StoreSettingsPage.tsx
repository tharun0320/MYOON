import { Navigate, useParams } from 'react-router';
import { isRepositoryError } from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { EmptyState, ErrorState, LoadingState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { useStoreDetails } from '../store-queries';
import { StoreAvailability } from './StoreAvailability';
import { StoreBusinessAndTax } from './StoreConfigOverview';
import { StoreHoursForm } from './StoreHoursPage';
import { STORE_SETTINGS_SECTIONS } from '../store-settings-labels';
import { StoreNavTabs } from './StoreNavTabs';
import { StoreProfileForm } from './StoreProfilePage';
import { StoreStatusBanner } from './StoreStatusBanner';

export function StoreSettingsPage() {
  const { section = '' } = useParams<{ section: string }>();
  const { basePath, can, membership, session } = useActiveStore();
  const { mode } = useRepositories();
  const { storeId } = membership;
  const query = useStoreDetails(storeId);
  const details = query.data;
  const reload = () => { void query.refetch(); };
  const canViewTax = membership.role === 'owner' || membership.role === 'manager';
  const validSection = STORE_SETTINGS_SECTIONS.some((item) => item.path === section);

  if (!validSection) return <Navigate to={`${basePath}/store`} replace />;

  const unavailable = isRepositoryError(query.error)
    && ['unauthenticated', 'unauthorised', 'not_found', 'not_configured'].includes(query.error.kind);
  const canEdit = details !== undefined && details.profile.status !== 'suspended' && can('store.edit_profile_hours');
  const scopeKey = `${session.userId}:${storeId}:${section}`;

  return (
    <div className="store-settings" data-testid={section === '' ? 'store-profile-page' : `store-${section}-page`}>
      <PageHeader title="Store settings" lede="Manage your store information, operating hours and availability." />
      <div className="settings-panel">
        <StoreNavTabs canViewTax={canViewTax} />
        <div className="settings-content" key={scopeKey}>
          {query.isPending ? <LoadingState label="Loading store settings" lines={4} />
            : unavailable || details === undefined || details.profile.id !== storeId
              ? <ErrorState error={query.error} onRetry={reload} />
              : (
                <>
                  <StoreStatusBanner status={details.profile.status} canEdit={canEdit} />
                  {query.isError && (
                    <div className="store-alert store-alert--warning settings-feedback" role="status">
                      Settings could not be refreshed. Showing the last loaded version.
                    </div>
                  )}
                  {section === '' || section === 'location' ? (
                    <StoreProfileForm
                      details={details}
                      storeId={storeId}
                      section={section === '' ? 'profile' : 'location'}
                      canEdit={canEdit}
                      canViewTax={canViewTax}
                      fixture={mode === 'fixtures'}
                      onReload={reload}
                    />
                  ) : null}
                  {section === 'hours' && <StoreHoursForm details={details} storeId={storeId} canEdit={canEdit} fixture={mode === 'fixtures'} onReload={reload} />}
                  {section === 'availability' && <StoreAvailability details={details} storeId={storeId} canEdit={canEdit} fixture={mode === 'fixtures'} />}
                  {section === 'business' && (canViewTax
                    ? <StoreBusinessAndTax profile={details.taxProfile} fixture={mode === 'fixtures'} />
                    : <EmptyState icon="lock" title="Business and tax details are limited to owners and managers" />)}
                </>
              )}
        </div>
      </div>
    </div>
  );
}
