import {
  GSTIN_PATTERN,
  GST_STATES,
  isFormatValidGstin,
  type ApplicationContent,
  type SellerApplication,
} from '@myoon/contracts';
import { ENROLMENT_ID_PATTERN, PAN_NAME_MAX, PAN_PATTERN } from './domain/tax-identity-repository';

/**
 * Screen 2 (Business and tax) logic, kept apart from the page so it can be tested directly.
 * See docs/superpowers/specs/2026-11-16-onboarding-screen-2-business-tax-design.md.
 */

export type GstAnswer = '' | 'yes' | 'no';

export interface BusinessTaxValues {
  gstin: string;
  legalName: string;
  nameAsPerPan: string;
  pan: string;
  enrolmentId: string;
}
export type BusinessTaxField = keyof BusinessTaxValues | 'answer' | 'declaration';
export type BusinessTaxErrors = Partial<Record<BusinessTaxField, string>>;

export const LEGAL_NAME_MAX = 200;
export const GSTIN_LENGTH = 15;

/** The answer already on the application, so a returning seller sees their choice. */
export function answerFromContent(content: ApplicationContent | null): GstAnswer {
  if (content === null) return '';
  if (content.taxpayerType === 'unregistered') return 'no';
  if (content.gstin !== '' || content.taxpayerType !== '') return 'yes';
  return '';
}

export type GstinStatus = 'empty' | 'typing' | 'bad_pattern' | 'bad_check' | 'ok';

/** Live status while typing. A correct format says nothing about registration. */
export function gstinStatus(value: string): GstinStatus {
  if (value === '') return 'empty';
  if (value.length < GSTIN_LENGTH) return 'typing';
  if (!GSTIN_PATTERN.test(value)) return 'bad_pattern';
  return isFormatValidGstin(value) ? 'ok' : 'bad_check';
}

const GSTIN_INCOMPLETE = 'Enter all 15 characters of the GSTIN shown on your certificate.';

/**
 * What is wrong with a complete (15-character) GSTIN, or undefined if it passes the same pattern
 * and check-digit test as the contract. Used live while typing and again on save, so both say
 * the same thing. Passing says nothing about registration.
 */
export function gstinFormatError(value: string): string | undefined {
  const status = gstinStatus(value);
  if (status === 'bad_pattern') return 'This is not a valid GSTIN pattern. Check it against your GST certificate.';
  if (status === 'bad_check') return 'The last character of this GSTIN does not match its check digit. Check it for typing mistakes.';
  if (status === 'typing') return GSTIN_INCOMPLETE;
  return undefined;
}

/** The state a GSTIN is registered in, read from its first two digits; null if unknown. */
export function stateOfGstin(value: string): { code: string; name: string } | null {
  if (value.length < 2) return null;
  return GST_STATES.find((state) => state.code === value.slice(0, 2)) ?? null;
}

/** Uppercase letters and digits only, cut to `max`: what the GSTIN, PAN and Enrolment ID fields accept. */
export function normaliseId(value: string, max: number): string {
  return value
    .toUpperCase()
    .replace(/[^0-9A-Z]/g, '')
    .slice(0, max);
}

/** Field order on screen, so the first problem can take focus. */
export const FIELD_ORDER: readonly BusinessTaxField[] = ['answer', 'gstin', 'legalName', 'nameAsPerPan', 'pan', 'enrolmentId', 'declaration'];

/** `declarationMissing`: the backend asks for the non-GST eligibility declaration and it is not ticked (Step 03D). */
export function validateBusinessTax(answer: GstAnswer, values: BusinessTaxValues, hasSavedPan: boolean, declarationMissing = false): BusinessTaxErrors {
  const errors: BusinessTaxErrors = {};
  if (answer === '') {
    errors.answer = 'Choose whether your business has a GSTIN.';
    return errors;
  }
  if (answer === 'yes') {
    if (values.gstin === '') errors.gstin = 'Enter your GSTIN.';
    else if (values.gstin.length < GSTIN_LENGTH) errors.gstin = GSTIN_INCOMPLETE;
    else {
      const problem = gstinFormatError(values.gstin);
      if (problem !== undefined) errors.gstin = problem;
    }
    const legalName = values.legalName.trim();
    if (legalName === '') errors.legalName = 'Enter your legal business name.';
    else if (legalName.length > LEGAL_NAME_MAX) errors.legalName = `Use ${String(LEGAL_NAME_MAX)} characters or fewer.`;
    return errors;
  }
  const name = values.nameAsPerPan.trim();
  if (name === '') errors.nameAsPerPan = 'Enter the name exactly as it is printed on the PAN card.';
  else if (name.length > PAN_NAME_MAX) errors.nameAsPerPan = `Use ${String(PAN_NAME_MAX)} characters or fewer.`;
  if (values.pan === '') {
    if (!hasSavedPan) errors.pan = 'Enter your PAN.';
  } else if (!PAN_PATTERN.test(values.pan)) {
    errors.pan = 'Enter a 10-character PAN: 5 letters, 4 digits, then a letter.';
  }
  if (values.enrolmentId !== '' && !ENROLMENT_ID_PATTERN.test(values.enrolmentId)) {
    errors.enrolmentId = 'Use letters and digits only, up to 20 characters.';
  }
  if (declarationMissing) errors.declaration = 'Confirm the declaration to continue without a GSTIN.';
  return errors;
}

/**
 * The application content after this screen, changing only the fields Screen 2 owns.
 * Nothing is invented: for "yes" the GST registration type (regular, composition or SEZ) is
 * not asked here, so a previous "unregistered" is cleared rather than guessed, and any type
 * already chosen is kept. Trade name, business type and registration number are untouched.
 */
export function applyBusinessTax(content: ApplicationContent, answer: Exclude<GstAnswer, ''>, values: BusinessTaxValues): ApplicationContent {
  if (answer === 'yes') {
    return {
      ...content,
      gstin: values.gstin,
      legalName: values.legalName.trim(),
      taxpayerType: content.taxpayerType === 'unregistered' ? '' : content.taxpayerType,
    };
  }
  // The contract refuses a GSTIN on an unregistered business, exactly as /apply's switch does.
  // Step 03D: the GST legal name goes too, so a stale one never reaches review (the server agrees).
  return { ...content, gstin: '', legalName: '', taxpayerType: 'unregistered' };
}

/**
 * Government or MYOON verification, kept apart from the format check. 'pending' only once a
 * review has actually started (the application was submitted); a result counts only for the
 * GSTIN it was recorded against. PAN details have no verification yet, so they are always
 * 'not_started'.
 */
export type VerificationState = 'not_started' | 'pending' | 'verified' | 'failed';

export const VERIFICATION_LABELS: Readonly<Record<VerificationState, string>> = {
  not_started: 'Not yet verified',
  pending: 'Pending verification',
  verified: 'Verified',
  failed: 'Could not be verified',
};

export function gstinVerificationState(application: SellerApplication | null, gstin: string): VerificationState {
  if (application === null || application.content.gstin === '' || application.content.gstin !== gstin) return 'not_started';
  if (application.gstinVerification === 'verified') return 'verified';
  if (application.gstinVerification === 'rejected') return 'failed';
  return application.status === 'submitted' ? 'pending' : 'not_started';
}
