import { GST_STATES, isOvernightInterval, type SellerApplication, type StoreHour } from '@myoon/contracts';
import { BUSINESS_TYPE_LABELS } from './presentation/application-labels';
import { answerFromContent, gstinVerificationState, stateOfGstin, VERIFICATION_LABELS } from './business-tax';
import type { BankDetails } from './domain/bank-details-repository';
import type { StoreLocationDetails } from './domain/store-location-repository';
import { STORE_CATEGORIES, type StoreImage, type StoreProfileExtras } from './domain/store-profile-repository';
import type { TaxIdentity } from './domain/tax-identity-repository';
import { WEEKDAYS } from './location-hours';

/**
 * Screen 6 (Agreement and review) summary, kept apart from the page so it can be tested directly.
 * Everything comes from what Screens 2–5 saved. Nothing is guessed: an unsaved value is
 * "Not provided", and a value no port can read is "Not available". Sensitive values arrive
 * masked from their ports (PAN, account number); the GSTIN is masked here.
 */

export type ReviewGroupId = 'account' | 'business' | 'store' | 'location' | 'bank';

export interface ReviewRow {
  readonly label: string;
  /** One or more lines; empty when `missing` is set. */
  readonly lines: readonly string[];
  readonly missing?: 'Not provided' | 'Not available';
}

export interface ReviewGroup {
  readonly id: ReviewGroupId;
  readonly title: string;
  /** The screen that edits this group; null when no screen can (the account itself). */
  readonly editTo: string | null;
  readonly rows: readonly ReviewRow[];
  /** False when something needed before submission is missing. */
  readonly complete: boolean;
}

export interface ReviewInput {
  readonly application: SellerApplication | null;
  readonly taxIdentity: TaxIdentity | null;
  readonly storeProfile: StoreProfileExtras | null;
  readonly storeLocation: StoreLocationDetails | null;
  readonly bankDetails: BankDetails | null;
  /** Step 03B (D7): bank details are collected after business approval, not during onboarding. */
  readonly bankDeferred?: boolean;
  /** The signed-in account's label, shown in the header. */
  readonly accountLabel: string;
}

const row = (label: string, value: string | null | undefined): ReviewRow =>
  value === null || value === undefined || value.trim() === '' ? { label, lines: [], missing: 'Not provided' } : { label, lines: [value] };
const unavailable = (label: string): ReviewRow => ({ label, lines: [], missing: 'Not available' });

/** Keeps the state code and the last three characters; hides the PAN inside a GSTIN. */
export function maskGstin(gstin: string): string {
  return `${gstin.slice(0, 2)}••••••••••${gstin.slice(12)}`;
}

const DAY_NAMES = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'] as const;
const dayName = (isoWeekday: number) => DAY_NAMES[isoWeekday - 1] ?? '';

function intervalText(hour: StoreHour): string {
  const opens = hour.opensAt.slice(0, 5);
  const closes = hour.closesAt.slice(0, 5);
  return isOvernightInterval(opens, closes) ? `${opens}–${closes} (next day)` : `${opens}–${closes}`;
}

/**
 * Open days grouped into runs with the same hours ("Monday to Friday: 09:00–21:00"), and the
 * closed days. Overnight hours say "(next day)".
 */
export function summariseHours(hours: readonly StoreHour[]): { open: string[]; closed: string[] } {
  const perDay = WEEKDAYS.map((isoWeekday) => ({
    isoWeekday,
    text: hours
      .filter((hour) => hour.isoWeekday === isoWeekday)
      .sort((a, b) => a.opensAt.localeCompare(b.opensAt))
      .map(intervalText)
      .join(', '),
  }));
  const open: string[] = [];
  let run: { first: number; last: number; text: string } | null = null;
  const flush = () => {
    if (run === null) return;
    const days = run.first === run.last ? dayName(run.first) : `${dayName(run.first)} to ${dayName(run.last)}`;
    open.push(`${days}: ${run.text}`);
    run = null;
  };
  for (const day of perDay) {
    if (day.text === '') {
      flush();
    } else if (run !== null && run.text === day.text && run.last === day.isoWeekday - 1) {
      run.last = day.isoWeekday;
    } else {
      flush();
      run = { first: day.isoWeekday, last: day.isoWeekday, text: day.text };
    }
  }
  flush();
  return { open, closed: perDay.filter((day) => day.text === '').map((day) => dayName(day.isoWeekday)) };
}

function imageStatus(image: StoreImage | null): string {
  if (image === null) return 'Not added';
  // Fixture images are browser previews only; the release build has no such wording.
  return import.meta.env.PROD && import.meta.env.MODE !== 'fixtures' ? 'Added' : 'Preview added, not uploaded';
}

export function buildReview(input: ReviewInput): ReviewGroup[] {
  const content = input.application?.content ?? null;

  const account: ReviewGroup = {
    id: 'account',
    title: 'Account',
    editTo: null,
    // The verified login phone and business email when the backend reports them (Step 03B); otherwise
    // no port reads them back.
    rows:
      input.application?.contactVerified === true
        ? [row('Mobile number', input.application.content.contactPhone), row('Business email', input.application.content.contactEmail), row('Verification', 'Mobile number and email verified')]
        : [unavailable('Mobile number'), row('Email', input.accountLabel.includes('@') ? input.accountLabel : null), unavailable('Email verification')],
    complete: true,
  };

  const answer = answerFromContent(content);
  let business: ReviewGroup;
  if (answer === 'yes' && content !== null) {
    const state = content.gstin === '' ? null : stateOfGstin(content.gstin);
    business = {
      id: 'business',
      title: 'Business and tax',
      editTo: '/onboarding/business',
      rows: [
        { label: 'GST registration', lines: ['Registered for GST'] },
        row('Legal business name', content.legalName),
        row('GSTIN', content.gstin === '' ? null : maskGstin(content.gstin)),
        row('State of registration', state?.name),
        { label: 'GSTIN verification', lines: [VERIFICATION_LABELS[gstinVerificationState(input.application, content.gstin)]] },
      ],
      complete: content.gstin !== '' && content.legalName.trim() !== '',
    };
  } else if (answer === 'no') {
    business = {
      id: 'business',
      title: 'Business and tax',
      editTo: '/onboarding/business',
      rows: [
        { label: 'GST registration', lines: ['Not registered for GST'] },
        row('Name as per PAN', input.taxIdentity?.nameAsPerPan),
        row('PAN', input.taxIdentity?.maskedPan),
        row('GST Enrolment ID', input.taxIdentity?.enrolmentId),
      ],
      complete: input.taxIdentity !== null,
    };
  } else {
    business = { id: 'business', title: 'Business and tax', editTo: '/onboarding/business', rows: [row('GST registration', null)], complete: false };
  }

  const categories = (input.storeProfile?.categories ?? []).map((id) => STORE_CATEGORIES.find((category) => category.id === id)?.label ?? id);
  const store: ReviewGroup = {
    id: 'store',
    title: 'Store profile',
    editTo: '/onboarding/store',
    rows: [
      row('Store name', content?.storeName),
      row('Owner name', content?.contactName),
      row('Business type', content === null || content.businessType === '' ? null : BUSINESS_TYPE_LABELS[content.businessType]),
      categories.length === 0 ? row('Categories', null) : { label: 'Categories', lines: [categories.join(', ')] },
      { label: 'Store logo', lines: [imageStatus(input.storeProfile?.logo ?? null)] },
      { label: 'Storefront photo', lines: [imageStatus(input.storeProfile?.storefront ?? null)] },
    ],
    complete:
      content !== null && content.storeName.trim() !== '' && content.contactName.trim() !== '' && content.businessType !== '' && categories.length > 0,
  };

  const hours = input.storeLocation === null ? null : summariseHours(input.storeLocation.weeklyHours);
  const address = content === null ? '' : [content.addressLine1, content.addressLine2].map((line) => line.trim()).filter((line) => line !== '').join(', ');
  const landmark = input.storeLocation?.landmark.trim() ?? '';
  const location: ReviewGroup = {
    id: 'location',
    title: 'Location and hours',
    editTo: '/onboarding/location',
    rows: [
      row('Address', address),
      ...(landmark === '' ? [] : [row('Landmark', landmark)]),
      row('City', content?.city),
      row('State', GST_STATES.find((state) => state.code === content?.stateCode)?.name),
      row('PIN code', content?.postalCode),
      hours === null || hours.open.length === 0 ? row('Business hours', null) : { label: 'Business hours', lines: hours.open },
      ...(hours === null || hours.open.length === 0 ? [] : [{ label: 'Closed', lines: [hours.closed.length === 0 ? 'Open every day' : hours.closed.join(', ')] }]),
    ],
    complete:
      content !== null &&
      content.addressLine1.trim() !== '' &&
      content.city.trim() !== '' &&
      content.stateCode !== '' &&
      content.postalCode.trim() !== '' &&
      hours !== null &&
      hours.open.length > 0,
  };

  const bank: ReviewGroup = {
    id: 'bank',
    title: 'Bank and payouts',
    editTo: '/onboarding/bank',
    rows:
      input.bankDeferred === true
        ? [row('Bank account', 'Collected after your business is approved')]
        : [row('Account holder', input.bankDetails?.accountHolderName), row('Account number', input.bankDetails?.maskedAccountNumber), row('IFSC code', input.bankDetails?.ifsc)],
    complete: input.bankDeferred === true || input.bankDetails !== null,
  };

  return [account, business, store, location, bank];
}
