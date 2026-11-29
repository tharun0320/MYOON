/**
 * PROPOSED — NOT DEPLOYED. Tax identity for sellers who are NOT registered for GST
 * (Screen 2 of the seven-screen onboarding, "No, my business is not GST-registered").
 *
 * No backend implements this. The deployed seller application contract has no PAN, no
 * "name as per PAN" and no GST Enrolment ID, so this is a seller-portal port only: nothing is
 * added to `@myoon/contracts`, no RPC is named, and no SQL exists. The fixture adapter
 * simulates it (synthetic values only, kept in memory); every other build refuses with
 * `not_configured`.
 *
 * Rules a real implementation must keep:
 * - PAN is sensitive personal data. Store it encrypted, readable only by the applicant and
 *   MYOON reviewers, with a retention rule. `get` never returns the full PAN, only a mask.
 * - Format checks say nothing about whether a PAN or Enrolment ID exists. Verification needs a
 *   separate owner decision and is not part of this port.
 * - The server resolves the applicant from the session; no method takes a user id.
 */
export interface TaxIdentity {
  readonly nameAsPerPan: string;
  /** For example `••••••234F` (last four, Step 03D). The full PAN is never sent back. */
  readonly maskedPan: string;
  /** Empty when none was given. */
  readonly enrolmentId: string;
  /** The non-GST eligibility declaration version accepted, if the backend asks for one (Step 03D). */
  readonly eligibilityDeclarationVersion?: string | null;
}

/** Wording a seller without GST must accept before submitting (provisional, pending CA/legal review). */
export interface EligibilityDeclaration {
  readonly version: string;
  readonly text: string;
}

export interface SaveTaxIdentityInput {
  readonly nameAsPerPan: string;
  /** Full PAN. Null keeps the PAN already saved (the caller cannot read it back). */
  readonly pan: string | null;
  /** Empty for none. */
  readonly enrolmentId: string;
  /** The declaration version the seller ticked, or null/absent when none. */
  readonly eligibilityDeclarationVersion?: string | null;
}

/** `RepositoryError.code` values these calls may return. */
export const TAX_IDENTITY_ERROR_CODES = ['PAN_NOT_SYNTHETIC', 'ENROLMENT_NOT_SYNTHETIC', 'PAN_REQUIRED'] as const;
export type TaxIdentityErrorCode = (typeof TAX_IDENTITY_ERROR_CODES)[number];

export interface TaxIdentityRepository {
  /** Present when this backend requires the non-GST eligibility declaration (Step 03D). */
  readonly eligibilityDeclaration?: EligibilityDeclaration;
  /** The caller's saved tax identity, or null. */
  get(): Promise<TaxIdentity | null>;
  save(input: SaveTaxIdentityInput): Promise<TaxIdentity>;
  /** Removes it; used when the business turns out to be GST-registered. */
  clear(): Promise<void>;
}

/** Income Tax PAN: five letters, four digits, one letter. A format check only. */
export const PAN_PATTERN = /^[A-Z]{5}[0-9]{4}[A-Z]$/;
export const PAN_NAME_MAX = 200;
/** No public format is relied on; letters and digits only, up to 20. */
export const ENROLMENT_ID_PATTERN = /^[A-Z0-9]{1,20}$/;

export function maskPan(pan: string): string {
  return `••••••${pan.slice(6)}`;
}
