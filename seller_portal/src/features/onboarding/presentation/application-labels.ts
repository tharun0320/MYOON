import {
  GST_STATES,
  isRepositoryError,
  type ApplicationFeedbackField,
  type ApplicationField,
  type ApplicationStatus,
  type BusinessType,
  type StoreFashionGroup,
  type TaxpayerType,
} from '@myoon/contracts';
import type { BadgeTone } from '../../../shared/ui/Badge';

/**
 * Application wording. Deliberately different from store status words
 * ("Awaiting approval", "Approved", "Suspended") so the two are never confused.
 */
export const APPLICATION_STATUS_COPY: Readonly<Record<ApplicationStatus, { label: string; tone: BadgeTone; detail: string }>> = {
  draft: { label: 'Draft', tone: 'muted', detail: 'You have not submitted this application yet. Your answers are saved as a draft.' },
  submitted: { label: 'Under review', tone: 'warn', detail: 'The MYOON team is reviewing your application. You cannot change it while it is being reviewed.' },
  changes_requested: {
    label: 'Changes requested',
    tone: 'warn',
    detail: 'The MYOON team asked for corrections. Update the answers below and submit the application again.',
  },
  approved: { label: 'Application approved', tone: 'ok', detail: 'Your application was approved.' },
  rejected: { label: 'Not approved', tone: 'danger', detail: 'This application was not approved. You can start a new application.' },
  withdrawn: { label: 'Withdrawn', tone: 'muted', detail: 'You withdrew this application. You can start a new one at any time.' },
};

export const FIELD_LABELS: Readonly<Record<ApplicationField, string>> = {
  storeName: 'Boutique name',
  categoryLabel: 'Speciality',
  fashionGroups: 'Who you sell to',
  description: 'About your boutique',
  contactName: 'Contact person',
  contactEmail: 'Contact email',
  contactPhone: 'Contact phone',
  addressLine1: 'Shop or building and street',
  addressLine2: 'Area or landmark',
  city: 'City',
  stateCode: 'State',
  postalCode: 'PIN code',
  legalName: 'Legal business name',
  tradeName: 'Trade name',
  businessType: 'Type of business',
  registrationNumber: 'Registration number',
  taxpayerType: 'GST registration',
  gstin: 'GSTIN',
  logoTone: 'Logo',
  coverTone: 'Cover image',
  declarationAccepted: 'Declaration',
  storeCategories: 'Store categories',
  landmark: 'Landmark',
  weeklyHours: 'Opening hours',
};

/** Step 03D: reviewer feedback may also point at the separately stored PAN details. */
export const FEEDBACK_FIELD_LABELS: Readonly<Record<ApplicationFeedbackField, string>> = {
  ...FIELD_LABELS,
  pan: 'PAN',
  enrolmentId: 'GST Enrolment ID',
};

export const FASHION_GROUP_LABELS: Readonly<Record<StoreFashionGroup, string>> = {
  womenswear: 'Womenswear',
  menswear: 'Menswear',
  streetwear: 'Streetwear',
  footwear: 'Footwear',
  luxury: 'Luxury',
  accessories: 'Accessories',
};

export const BUSINESS_TYPE_LABELS: Readonly<Record<BusinessType, string>> = {
  sole_proprietorship: 'Sole proprietorship',
  partnership: 'Partnership',
  llp: 'Limited liability partnership (LLP)',
  private_limited: 'Private limited company',
  other: 'Other',
};

export const TAXPAYER_LABELS: Readonly<Record<TaxpayerType, string>> = {
  regular: 'Registered (regular GST)',
  composition: 'Registered (composition scheme)',
  sez: 'Registered (SEZ unit)',
  unregistered: 'Not registered for GST',
};

export function stateName(code: string): string {
  return GST_STATES.find((s) => s.code === code)?.name ?? '';
}

const ERROR_MESSAGES: Readonly<Record<string, string>> = {
  REVISION_MISMATCH: 'This application was changed in another tab or session after you opened it.',
  IDEMPOTENCY_KEY_REUSED: 'That save could not be matched to your earlier attempt. Nothing was changed; try again.',
  LIVE_APPLICATION_EXISTS:
    'An application for this account was already started in another tab or session. Load it to continue; your unsaved answers here stay on screen until you do.',
  ALREADY_APPROVED: 'Your application was already approved.',
  EXISTING_SELLER: 'This account already manages a store on MYOON, so it cannot open a new application here.',
  APPLICATION_UNDER_REVIEW: 'This application is being reviewed, so it cannot be changed now.',
  APPLICATION_FINALIZED: 'This application is closed and cannot be changed.',
  APPLICATION_INCOMPLETE: 'Some answers are missing or need correcting. They are listed below.',
  READ_ONLY_FIELD: 'Some details can only be set by MYOON.',
  // Step 03B (local Supabase)
  NOT_FOUND: 'This application could not be found for your account.',
  NOT_REGISTERED: 'Finish creating your seller account before starting an application.',
  INVALID_CONTENT: 'Some details are not in the expected form. Check them and try again.',
  RATE_LIMITED: 'Too many changes in a short time. Wait a few minutes, then try again.',
  AGREEMENT_NOT_CURRENT: 'The seller agreement changed. Review the current version and accept it again.',
  CONTACT_NOT_VERIFIED: 'Verify your mobile number and business email before submitting.',
};

export interface ApplicationErrorView {
  message: string;
  conflict: boolean;
  /** false when nothing was confirmed (network); retrying the same request is safe. */
  final: boolean;
}

export function describeApplicationError(error: unknown): ApplicationErrorView {
  if (!isRepositoryError(error)) return { message: 'Something went wrong and nothing was saved. Try again.', conflict: false, final: false };
  // Both are recoverable: another view saved first, so offer to load what it saved (M4).
  if (error.code === 'REVISION_MISMATCH' || error.code === 'LIVE_APPLICATION_EXISTS') {
    return { message: ERROR_MESSAGES[error.code] ?? error.message, conflict: true, final: true };
  }
  if (error.code !== undefined && error.code in ERROR_MESSAGES) return { message: ERROR_MESSAGES[error.code] ?? error.message, conflict: false, final: true };
  if (error.kind === 'unreachable' || error.kind === 'unknown') {
    return { message: 'MYOON could not be reached, so nothing was saved. Try again; repeating the same save is safe.', conflict: false, final: false };
  }
  return { message: error.message, conflict: false, final: true };
}

/** Moves focus to the first control of a field (every control carries its field name). */
export function focusField(field: ApplicationField): void {
  document.querySelector<HTMLElement>(`[name="${field}"]`)?.focus();
}
