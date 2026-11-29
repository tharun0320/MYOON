import { roleHasCapabilityHint, type SellerMembership } from '@myoon/contracts';

export type AnalyticsMembership = Pick<SellerMembership, 'isActive' | 'role' | 'storeStatus'>;

/** Fixture Analytics is a separate read rule. The Overview revenue capability stays as-is. */
export function canViewAnalytics(membership: AnalyticsMembership): boolean {
  const { isActive, role, storeStatus } = membership;
  return isActive && (role === 'owner' || role === 'manager') &&
    (storeStatus === 'approved' || storeStatus === 'suspended') &&
    roleHasCapabilityHint(role, 'dashboard.view_revenue', storeStatus);
}
