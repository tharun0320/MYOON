/**
 * PROPOSED seller registration by mobile number (Screen 1 of the seven-screen onboarding).
 *
 * NO BACKEND IMPLEMENTS THIS. The sign-in method is still an open owner decision, so this
 * interface is a seller-portal port only: nothing is added to `@myoon/contracts`, no RPC is
 * named, and no SQL exists. The fixture adapter simulates it; every other build refuses with
 * `not_configured`.
 *
 * Rules a real implementation must keep:
 * - `requestOtp` answers the same way for every well-formed number. It never says whether
 *   the number already has an account (no account enumeration).
 * - An existing account is recognised only by `verifyOtp`, after the code is proved. The
 *   caller is then signed in to that account; a second account is never created.
 * - `complete` needs the token `verifyOtp` issued, so an email can only be attached to a
 *   number that was verified in this attempt.
 * - Email (added 2026-11-16, also PROPOSED, NOT DEPLOYED): `requestEmailCode` sends a code to
 *   the address for that registration token; `verifyEmailCode` proves it. `complete` refuses
 *   (`EMAIL_NOT_VERIFIED`) unless that exact address was verified under the same token, so an
 *   account is never created with an unverified email. Changing the address needs a new code.
 * - A build without a real sender must refuse `requestEmailCode` (`not_configured`); it must
 *   never mark an address verified. `delivery: 'simulated'` is for the fixture preview only and
 *   tells the screen to say that no email was sent.
 * - Codes expire, and a wrong or expired code is refused with a code the UI can tell apart.
 */
export interface OtpChallenge {
  readonly challengeId: string;
  /** Seconds before another code may be requested. */
  readonly resendAfterSeconds: number;
  /** Seconds the code stays valid. */
  readonly expiresInSeconds: number;
}

export type OtpVerification =
  /** The number is verified and has no account: continue to the email step. */
  | { readonly outcome: 'new_account'; readonly registrationToken: string }
  /** The number belongs to an account. The caller now has that account's session. */
  | { readonly outcome: 'existing_account' };

export interface EmailCodeChallenge {
  readonly challengeId: string;
  /** Seconds before another code may be requested. */
  readonly resendAfterSeconds: number;
  /** Seconds the code stays valid. */
  readonly expiresInSeconds: number;
  /** 'sent': an email went out. 'simulated': nothing was sent (fixture preview); say so. */
  readonly delivery: 'sent' | 'simulated';
}

/** `RepositoryError.code` values these calls may return. */
export const REGISTRATION_ERROR_CODES = [
  'OTP_INCORRECT',
  'OTP_EXPIRED',
  'OTP_RESEND_TOO_SOON',
  'REGISTRATION_EXPIRED',
  'EMAIL_CODE_INCORRECT',
  'EMAIL_CODE_EXPIRED',
  'EMAIL_CODE_RESEND_TOO_SOON',
  'EMAIL_NOT_VERIFIED',
  // Step 02B (local Supabase): limits and delivery, all enforced on the server.
  'EMAIL_CODE_LOCKED',
  'EMAIL_CODE_LIMIT_REACHED',
  'EMAIL_DELIVERY_FAILED',
] as const;
export type RegistrationErrorCode = (typeof REGISTRATION_ERROR_CODES)[number];

/** A registration interrupted after the phone step (Step 02B): continue at the email step. */
export interface RegistrationResume {
  readonly registrationToken: string;
  /** The caller's own verified ten-digit mobile number, for the "verified" note. */
  readonly mobile: string | null;
  /** The verified address, or the one a still-valid code was sent to; null when none. */
  readonly email: string | null;
  readonly emailVerified: boolean;
}

export interface RegistrationRepository {
  /** `mobile` is the ten-digit Indian number, without the country code. */
  requestOtp(input: { mobile: string }): Promise<OtpChallenge>;
  verifyOtp(input: { challengeId: string; code: string }): Promise<OtpVerification>;
  /** Sends a code to `email` for the number verified under `registrationToken`. */
  requestEmailCode(input: { registrationToken: string; email: string }): Promise<EmailCodeChallenge>;
  verifyEmailCode(input: { challengeId: string; code: string }): Promise<void>;
  /** Creates the account for the verified number and verified email, and starts its session. */
  complete(input: { registrationToken: string; email: string }): Promise<void>;
  /**
   * For an already signed-in caller: the unfinished registration to continue, or null when there
   * is none (then the normal landing rule applies). Never creates anything for a non-seller.
   */
  resume(): Promise<RegistrationResume | null>;
}

export const INDIAN_MOBILE_PATTERN = /^[6-9][0-9]{9}$/;
export const OTP_LENGTH = 6;
