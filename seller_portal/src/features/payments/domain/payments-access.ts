import type { StoreStaffRole, StoreStatus } from '@myoon/contracts';

export type PaymentsDenialKind = 'role_denied' | 'store_not_approved';

/**
 * Owner-only finance access (Phase 9 Model B — UI rendering hint only; the
 * repository and future server RPCs must re-check membership, role and store status).
 *
 * - Approved store: Owner only (Manager & Staff excluded).
 * - Suspended store: Owner retains read-only historical visibility.
 * - Draft / Pending store: no finance access prior to store approval.
 */
export function canViewPaymentsHint(role: StoreStaffRole, storeStatus: StoreStatus): boolean {
  if (role !== 'owner') return false;
  return storeStatus === 'approved' || storeStatus === 'suspended';
}

export function paymentsDenialKind(role: StoreStaffRole, storeStatus: StoreStatus): PaymentsDenialKind | null {
  if (role !== 'owner') return 'role_denied';
  if (storeStatus === 'draft' || storeStatus === 'pending') return 'store_not_approved';
  return null;
}
