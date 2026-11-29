/**
 * Returning-seller sign-in by registered mobile number + OTP (Phase 13B §5.1, approved design).
 * A seller-portal port only: nothing is added to `@myoon/contracts`.
 *
 * Rules every implementation keeps:
 * - `requestOtp` answers the same way for every well-formed number, registered or not
 *   (no account enumeration), and never creates an account.
 * - `verifyOtp` proves the code. Signing in proves identity only; seller access is decided by
 *   the server (`seller_context()`), and a verified number without it gets `no_seller_account`
 *   and is signed out again.
 * - A wrong code and an expired code may be indistinguishable (`OTP_INCORRECT`).
 */
export interface SignInOtpChallenge {
  readonly challengeId: string;
  /** Masked number for display, e.g. "+91 ••••• •0101". */
  readonly maskedDestination: string;
  /** Seconds before another code may be requested. */
  readonly resendAfterSeconds: number;
  /** Seconds the code stays valid. */
  readonly expiresInSeconds: number;
  /** 'simulated': no SMS was sent (local test codes); the screen says so. */
  readonly delivery: 'sent' | 'simulated';
}

export type SignInVerificationOutcome = { readonly outcome: 'signed_in' } | { readonly outcome: 'no_seller_account' };

/** `RepositoryError.code` values these calls may return. */
export const SIGN_IN_ERROR_CODES = ['OTP_INCORRECT', 'OTP_RESEND_TOO_SOON', 'RATE_LIMITED'] as const;

export interface SignInRepository {
  /** `mobile` is the ten-digit Indian number, without the country code. */
  requestOtp(input: { mobile: string }): Promise<SignInOtpChallenge>;
  verifyOtp(input: { challengeId: string; code: string }): Promise<SignInVerificationOutcome>;
}
