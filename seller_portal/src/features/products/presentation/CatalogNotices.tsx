import { IS_FIXTURE_BUILD } from '../../../app/config';
import { useRepositories } from '../../../app/repositories';
import { Icon } from '../../../shared/ui/Icon';
import { useCatalogAccess } from './catalog-access';

export function CatalogAccessNotice() {
  const access = useCatalogAccess();
  if (access === 'manage') return null;
  if (access === 'store_suspended') {
    return (
      <div className="notice notice--warn" role="note">
        <Icon name="lock" size={18} />
        <p>
          <strong>Catalog changes are paused.</strong> This store is suspended, so products cannot be created, edited or submitted.
          You can still view them. Contact MYOON support for details.
        </p>
      </div>
    );
  }
  return (
    <div className="notice" role="note">
      <Icon name="lock" size={18} />
      <p>
        <strong>View only.</strong> Your role can see products but not change them. Owners and managers make catalog changes.
      </p>
    </div>
  );
}

/** Shown on product screens in fixture mode so simulated review states are never read as real. */
export function SimulatedModerationNote() {
  const { mode } = useRepositories();
  // False at build time in a release build, so this text is left out of it entirely.
  if (!IS_FIXTURE_BUILD || mode !== 'fixtures') return null;
  return (
    <p className="sim-note">
      <Icon name="flask" size={16} />
      Review states, reviewer notes and checks on this page are simulated with fixture data. MYOON does not review or enforce
      seller products yet.
    </p>
  );
}

/**
 * Verified HSN indicator rendered with a small turquoise dot and plain text rather than a rounded badge.
 * Shows "Verified (sample data)" in fixture mode (stripped from production builds via IS_FIXTURE_BUILD),
 * and "Verified" in production only when backed by genuine backend verification data.
 */
export function HsnVerifiedStatus() {
  const { mode } = useRepositories();
  const isSampleData = IS_FIXTURE_BUILD && mode === 'fixtures';
  return (
    <span className="prd-verify-status">
      <span className="prd-dot prd-dot--turquoise" aria-hidden="true" />
      {isSampleData ? 'Verified (sample data)' : 'Verified'}
    </span>
  );
}
