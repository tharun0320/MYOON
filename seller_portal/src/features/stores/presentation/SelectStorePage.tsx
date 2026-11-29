import { Link } from 'react-router';
import { CenteredLayout } from '../../../app/layout/CenteredLayout';
import { useRequiredSession } from '../../../app/session-context';
import { useSignOut } from '../../auth/session-queries';
import { ROLE_LABELS, STORE_STATUS_LABELS, STORE_STATUS_TONE } from '../../../shared/lib/labels';
import { Badge } from '../../../shared/ui/Badge';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState, ErrorState, LoadingState } from '../../../shared/ui/States';
import { useSellerContextQuery } from '../context-queries';

/** `/select-store`: pick which store to work in. The choice is explicit and passed to every call. */
export function SelectStorePage() {
  const session = useRequiredSession();
  const contextQuery = useSellerContextQuery(session.userId);
  const signOut = useSignOut();
  const memberships = contextQuery.data?.memberships.filter((m) => m.isActive) ?? [];

  return (
    <CenteredLayout>
      <PageHeader
        title="Choose a store"
        lede={`Signed in as ${session.displayLabel}.`}
        actions={
          <Button
            variant="ghost"
            size="sm"
            onClick={() => {
              signOut.mutate();
            }}
          >
            <Icon name="signOut" size={18} />
            Sign out
          </Button>
        }
      />
      {contextQuery.isPending ? <LoadingState label="Loading your stores" /> : null}
      {contextQuery.isError ? <ErrorState error={contextQuery.error} onRetry={() => void contextQuery.refetch()} /> : null}
      {contextQuery.isSuccess && memberships.length === 0 ? (
        <Panel>
          <EmptyState
            icon="store"
            title="You are not part of any store yet"
            detail={<p>Apply to open a store, or ask a store owner to invite you.</p>}
            actions={<ButtonLink to="/apply">Apply to sell</ButtonLink>}
          />
        </Panel>
      ) : null}
      {memberships.length > 0 ? (
        <ul className="store-list">
          {memberships.map((m) => (
            <li key={m.storeId}>
              <Link to={`/s/${m.storeId}`} className="store-card">
                <span className="store-card__initial" aria-hidden="true">
                  {m.storeName.slice(0, 1)}
                </span>
                <span className="store-card__body">
                  <span className="store-card__name">{m.storeName}</span>
                  <span className="store-card__meta">
                    <Badge tone={STORE_STATUS_TONE[m.storeStatus]}>{STORE_STATUS_LABELS[m.storeStatus]}</Badge>
                    <span>{ROLE_LABELS[m.role]}</span>
                  </span>
                </span>
                <Icon name="chevronRight" />
              </Link>
            </li>
          ))}
        </ul>
      ) : null}
    </CenteredLayout>
  );
}
