import { ACCOUNT_HOLDER_MAX, ACCOUNT_NUMBER_MAX, ACCOUNT_NUMBER_PATTERN, IFSC_LENGTH, IFSC_PATTERN } from './domain/bank-details-repository';

/**
 * Screen 5 (Bank and payouts) logic, kept apart from the page so it can be tested directly.
 * See docs/superpowers/specs/2026-11-17-onboarding-screen-5-bank-payouts-design.md.
 * Messages never repeat an account number.
 */

export interface BankValues {
  accountHolderName: string;
  accountNumber: string;
  confirmAccountNumber: string;
  ifsc: string;
}
export type BankField = keyof BankValues;
export type BankErrors = Partial<Record<BankField, string>>;

export const BANK_FIELD_ORDER: readonly BankField[] = ['accountHolderName', 'accountNumber', 'confirmAccountNumber', 'ifsc'];

/** Digits only (spaces and separators dropped as typed), at most 18. */
export function normaliseAccountNumber(value: string): string {
  return value.replace(/\D/g, '').slice(0, ACCOUNT_NUMBER_MAX);
}

/** Uppercase letters and digits only, at most 11. */
export function normaliseIfsc(value: string): string {
  return value
    .toUpperCase()
    .replace(/[^0-9A-Z]/g, '')
    .slice(0, IFSC_LENGTH);
}

/**
 * `hasSavedAccount`: a number is already saved, so leaving both number fields blank keeps it.
 */
export function validateBank(values: BankValues, hasSavedAccount: boolean): BankErrors {
  const errors: BankErrors = {};
  const name = values.accountHolderName.trim();
  if (name === '') errors.accountHolderName = 'Enter the account holder name.';
  else if (name.length > ACCOUNT_HOLDER_MAX) errors.accountHolderName = `Use ${String(ACCOUNT_HOLDER_MAX)} characters or fewer.`;

  const keepSaved = hasSavedAccount && values.accountNumber === '' && values.confirmAccountNumber === '';
  if (!keepSaved) {
    if (values.accountNumber === '') errors.accountNumber = 'Enter your bank account number.';
    else if (!ACCOUNT_NUMBER_PATTERN.test(values.accountNumber)) errors.accountNumber = 'Enter a bank account number of 9 to 18 digits.';
    if (values.confirmAccountNumber === '') errors.confirmAccountNumber = 'Re-enter your bank account number.';
    else if (errors.accountNumber === undefined && values.confirmAccountNumber !== values.accountNumber) {
      errors.confirmAccountNumber = 'Account numbers do not match.';
    }
  }

  if (values.ifsc === '') errors.ifsc = 'Enter your IFSC code.';
  else if (!IFSC_PATTERN.test(values.ifsc)) errors.ifsc = 'Enter a valid IFSC code: 4 letters, then 0, then 6 letters or numbers.';
  return errors;
}
