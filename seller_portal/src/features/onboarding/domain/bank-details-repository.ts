/**
 * PROPOSED — NOT DEPLOYED. The bank account a seller wants payouts sent to (Screen 5).
 *
 * Nothing about banks or payouts exists in `@myoon/contracts`, the seller portal or SQL, so this
 * is a seller-portal port only: no contract field, no RPC, no table, no storage. The fixture
 * adapter simulates it with synthetic values in memory; every other build refuses with
 * `not_configured`, so no build can claim bank details were saved.
 *
 * Rules a real implementation must keep:
 * - Bank details are sensitive. Store them encrypted, readable only by the seller and authorised
 *   MYOON staff, with a retention and deletion rule. `get` never returns the full account
 *   number, only a mask.
 * - Format checks say nothing about the account. Verification needs an approved provider and
 *   real states; until one exists nothing is "verified" or "pending".
 * - Changing details after verification needs re-verification and an audit trail before any
 *   payout uses them. No method here moves money.
 * - The server resolves the seller from the session; no method takes a user id.
 */
export interface BankDetails {
  readonly accountHolderName: string;
  /** For example `•••• 3456`. The full number is never sent back. */
  readonly maskedAccountNumber: string;
  readonly ifsc: string;
}

export interface SaveBankDetailsInput {
  readonly accountHolderName: string;
  /** Full account number. Null keeps the one already saved (the caller cannot read it back). */
  readonly accountNumber: string | null;
  readonly ifsc: string;
}

/** `RepositoryError.code` values these calls may return. */
export const BANK_DETAILS_ERROR_CODES = ['ACCOUNT_NOT_SYNTHETIC', 'IFSC_NOT_SYNTHETIC', 'ACCOUNT_NUMBER_REQUIRED'] as const;

export interface BankDetailsRepository {
  /**
   * Step 03B (D7): 'after_approval' means bank details are not collected during onboarding; Screen 5
   * shows its inputs disabled and explains they are collected after business approval. Missing = 'now'.
   */
  readonly collection?: 'now' | 'after_approval';
  get(): Promise<BankDetails | null>;
  save(input: SaveBankDetailsInput): Promise<BankDetails>;
}

export const ACCOUNT_HOLDER_MAX = 100;
/** Indian bank account numbers are 9 to 18 digits. A format check only. */
export const ACCOUNT_NUMBER_PATTERN = /^[0-9]{9,18}$/;
export const ACCOUNT_NUMBER_MAX = 18;
/** IFSC: four-letter bank code, a zero, then six letters or digits for the branch. */
export const IFSC_PATTERN = /^[A-Z]{4}0[A-Z0-9]{6}$/;
export const IFSC_LENGTH = 11;

export function maskAccountNumber(accountNumber: string): string {
  return `•••• ${accountNumber.slice(-4)}`;
}
