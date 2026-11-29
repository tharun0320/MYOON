import { STORE_STAFF_ROLES, STORE_STATUSES, type SellerMembership } from '@myoon/contracts';
import {
  SUPPORT_ACCOUNT_REASONS,
  SUPPORT_CATEGORIES,
  type SupportAccountReason,
  type SupportCategory,
  type SupportStatus,
} from './support-types';

export type SupportMembership = Pick<SellerMembership, 'isActive' | 'role' | 'storeStatus'> & Partial<Pick<SellerMembership, 'joinedAt'>>;
type MaybeSupportMembership = SupportMembership | null | undefined;

export function canReadHelp(membership: MaybeSupportMembership): boolean {
  if (membership?.isActive !== true) return false;
  const { role, storeStatus } = membership;
  return STORE_STAFF_ROLES.includes(role) && STORE_STATUSES.includes(storeStatus);
}

export function canViewSupport(membership: MaybeSupportMembership): boolean {
  if (!membership || !canReadHelp(membership)) return false;
  return membership.role === 'owner' || (membership.role === 'manager' && membership.storeStatus === 'approved');
}

export function canUseSupportCategory(
  membership: MaybeSupportMembership,
  category: SupportCategory,
  accountReason?: SupportAccountReason,
): boolean {
  if (!membership || !canViewSupport(membership)) return false;
  const { role, storeStatus } = membership;
  switch (category) {
    case 'account':
      return role === 'owner' && (accountReason === 'lifecycle' || (accountReason === 'ownership' && storeStatus === 'approved'));
    case 'payments':
    case 'team':
      return role === 'owner' && storeStatus === 'approved';
    case 'orders':
    case 'products':
    case 'exceptional':
    case 'technical':
      return storeStatus === 'approved';
    default:
      return false;
  }
}

export function allowedSupportCategories(membership: MaybeSupportMembership): SupportCategory[] {
  return SUPPORT_CATEGORIES.filter((category) => category === 'account'
    ? SUPPORT_ACCOUNT_REASONS.some((reason) => canUseSupportCategory(membership, category, reason))
    : canUseSupportCategory(membership, category));
}

export function canReplyToSupportStatus(status: SupportStatus): boolean {
  return status === 'open' || status === 'under_review' || status === 'awaiting_seller';
}
