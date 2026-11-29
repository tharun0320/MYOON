import type { StoreStatus } from '@myoon/contracts';

import { STORE_APPROVAL } from '../store-settings-labels';

export function StoreStatusBanner({ status, canEdit }: { status: StoreStatus; canEdit: boolean }) {
  if (status === 'suspended') {
    return (
      <div className="store-alert store-alert--danger settings-feedback" role="alert" data-testid="store-suspended-alert">
        <span><strong>Store suspended.</strong> Settings are read-only while MYOON has suspended the store.</span>
      </div>
    );
  }
  if (!canEdit) {
    return (
      <div className="store-alert store-alert--info settings-feedback" role="note" data-testid="store-staff-alert">
        <span><strong>Read-only access.</strong> Owners and managers can edit store settings.</span>
      </div>
    );
  }
  if (status === 'pending' || status === 'draft') {
    return (
      <div className="store-alert store-alert--info settings-feedback" role="note">
        <span><strong>{STORE_APPROVAL[status].label}.</strong> You can prepare store settings while MYOON approval is pending.</span>
      </div>
    );
  }
  return null;
}
