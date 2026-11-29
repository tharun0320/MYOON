import { roleHasCapabilityHint, stepOfField, type ApplicationFeedbackField, type ApplicationStatus, type SellerApplication, type SellerCapability, type SellerMembership } from '@myoon/contracts';
import type { IconName } from '../../shared/ui/Icon';
import type { ReviewGroup } from './review';

/**
 * Screen 7 (Getting started) logic, kept apart from the page so it can be tested directly.
 * Everything shown comes from the application record and the seller context; nothing here
 * changes an application or grants access.
 */

export interface StatusView {
  readonly icon: IconName;
  readonly heading: string;
  readonly description: string;
}

/** One view per contract status; `null` is "no application yet". */
export function statusView(status: ApplicationStatus | null): StatusView {
  switch (status) {
    case null:
    case 'draft':
      return { icon: 'info', heading: 'Your application is not submitted yet', description: 'Review your details before submitting your seller application.' };
    case 'submitted':
      return {
        icon: 'clock',
        heading: 'Your application is under review',
        description: 'MYOON will review your business and store details before activating your seller account.',
      };
    case 'changes_requested':
      return { icon: 'alert', heading: 'Your application needs some updates', description: 'MYOON asked for corrections to the details listed below.' };
    case 'approved':
      return { icon: 'check', heading: 'Your seller application has been approved', description: 'Your store is ready for the next steps.' };
    case 'rejected':
      return { icon: 'close', heading: 'Your application was not approved', description: 'MYOON reviewed your application and could not approve it.' };
    case 'withdrawn':
      return { icon: 'info', heading: 'You withdrew your application', description: 'MYOON is no longer reviewing it.' };
  }
}

const STEP_OF_GROUP: Partial<Record<ReviewGroup['id'], number>> = { business: 2, store: 3, location: 4, bank: 5 };

/**
 * Onboarding steps to show as done. Steps 1–6 only once the application has been submitted at
 * least once; for a draft, the account plus each screen whose details are complete. Step 6
 * (agreement and submission) is never done without a submission.
 */
export function completedSteps(application: SellerApplication | null, groups: readonly ReviewGroup[] | null): number[] {
  if (application !== null && application.submittedAt !== null) return [1, 2, 3, 4, 5, 6];
  const done = [1];
  if (application?.status === 'draft' && groups !== null) {
    for (const group of groups) {
      const step = STEP_OF_GROUP[group.id];
      if (step !== undefined && group.complete) done.push(step);
    }
  }
  return done.sort((a, b) => a - b);
}

const ONBOARDING_SCREEN_OF_FIELD: Partial<Record<ApplicationFeedbackField, string>> = {
  legalName: '/onboarding/business',
  pan: '/onboarding/business',
  enrolmentId: '/onboarding/business',
  gstin: '/onboarding/business',
  taxpayerType: '/onboarding/business',
  storeName: '/onboarding/store',
  contactName: '/onboarding/store',
  businessType: '/onboarding/store',
  addressLine1: '/onboarding/location',
  addressLine2: '/onboarding/location',
  city: '/onboarding/location',
  stateCode: '/onboarding/location',
  postalCode: '/onboarding/location',
  storeCategories: '/onboarding/store',
  landmark: '/onboarding/location',
  weeklyHours: '/onboarding/location',
};

/** Where a reviewer's field issue can be fixed: its onboarding screen, or the existing application form. */
export function fixLinkFor(field: ApplicationFeedbackField): { to: string; label: string } {
  const screen = ONBOARDING_SCREEN_OF_FIELD[field];
  return screen === undefined ? { to: `/apply?step=${stepOfField(field)}`, label: 'Edit in application form' } : { to: screen, label: 'Edit' };
}

/** What MYOON checks during review, in order. Not live progress: no per-step review status exists. */
export const REVIEW_AREAS = [
  'Business and tax details',
  'Store information',
  'Store location and business hours',
  'Bank account verification',
  'Seller account activation',
] as const;

/** Post-submission statuses keep the final-step presentation; a draft or no application does not. */
export function hasBeenSubmitted(application: SellerApplication | null): boolean {
  return application !== null && application.submittedAt !== null;
}

const STORE_READY_ACTIONS: readonly { path: string; label: string; icon: IconName; capability: SellerCapability }[] = [
  { path: 'store', label: 'Complete your store profile', icon: 'store', capability: 'store.edit_profile_hours' },
  { path: 'store/hours', label: 'Review your store hours', icon: 'clock', capability: 'store.edit_profile_hours' },
  { path: 'products/new', label: 'Add your first product', icon: 'products', capability: 'catalog.manage' },
  { path: 'inventory', label: 'Check your inventory', icon: 'inventory', capability: 'stock.adjust' },
];

/**
 * Next steps for an approved seller's store, only those the membership's role allows for the
 * store's own status (the same hint the dashboard uses; each route checks again).
 */
export function storeReadyActions(membership: SellerMembership): { to: string; label: string; icon: IconName }[] {
  return STORE_READY_ACTIONS.filter((action) => roleHasCapabilityHint(membership.role, action.capability, membership.storeStatus)).map((action) => ({
    to: `/s/${membership.storeId}/${action.path}`,
    label: action.label,
    icon: action.icon,
  }));
}
