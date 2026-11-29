import { RepositoryError } from '@myoon/contracts';
import {
  ACCOUNT_HOLDER_MAX,
  ACCOUNT_NUMBER_PATTERN,
  IFSC_PATTERN,
  maskAccountNumber,
  type BankDetails,
  type BankDetailsRepository,
  type SaveBankDetailsInput,
} from '../features/onboarding/domain/bank-details-repository';

/**
 * SYNTHETIC ONLY. Simulates the PROPOSED bank-details port for the fixture preview.
 *
 * - Values live in this object's memory for the life of the tab: never sessionStorage,
 *   localStorage, a URL, the console or any request. A reload forgets them.
 * - Only synthetic details are accepted, so real bank details are never kept even by mistake:
 *   the IFSC's bank code must be ZZZZ (not assigned to any Indian bank) and the account number
 *   must start with six zeros.
 * - Error messages never repeat the account number.
 */
export const FIXTURE_BANK_CODE = 'ZZZZ';
export const FIXTURE_ACCOUNT_PREFIX = '000000';
export const FIXTURE_SAMPLE_IFSC = 'ZZZZ0000001';
export const FIXTURE_SAMPLE_ACCOUNT = '000000123456';

interface Stored {
  accountHolderName: string;
  accountNumber: string;
  ifsc: string;
}

function invalid(message: string, code: string): RepositoryError {
  return new RepositoryError('invalid', message, { code });
}

export function createFixtureBankDetails(options: { wait: () => Promise<void>; currentUserId: () => string }): BankDetailsRepository {
  const byUser = new Map<string, Stored>();
  const view = (stored: Stored): BankDetails => ({
    accountHolderName: stored.accountHolderName,
    maskedAccountNumber: maskAccountNumber(stored.accountNumber),
    ifsc: stored.ifsc,
  });

  return {
    async get() {
      await options.wait();
      const stored = byUser.get(options.currentUserId());
      return stored === undefined ? null : view(stored);
    },
    async save(input: SaveBankDetailsInput) {
      await options.wait();
      const userId = options.currentUserId();
      const name = input.accountHolderName.trim();
      if (name === '' || name.length > ACCOUNT_HOLDER_MAX) throw invalid('Enter the account holder name.', 'INVALID_CONTENT');

      const ifsc = input.ifsc.trim().toUpperCase();
      if (!IFSC_PATTERN.test(ifsc)) throw invalid('Enter a valid 11-character IFSC code.', 'INVALID_CONTENT');
      if (!ifsc.startsWith(FIXTURE_BANK_CODE)) {
        throw invalid(
          'This preview accepts only synthetic test bank details (IFSC starting ZZZZ0, such as ZZZZ0000001). Never enter real bank details here.',
          'IFSC_NOT_SYNTHETIC',
        );
      }

      const previous = byUser.get(userId);
      let accountNumber: string;
      if (input.accountNumber === null) {
        if (previous === undefined) throw invalid('Enter your bank account number.', 'ACCOUNT_NUMBER_REQUIRED');
        accountNumber = previous.accountNumber;
      } else {
        accountNumber = input.accountNumber;
        if (!ACCOUNT_NUMBER_PATTERN.test(accountNumber)) throw invalid('Enter a bank account number of 9 to 18 digits.', 'INVALID_CONTENT');
        if (!accountNumber.startsWith(FIXTURE_ACCOUNT_PREFIX)) {
          throw invalid(
            'This preview accepts only synthetic test account numbers (starting 000000, such as 000000123456). Never enter real bank details here.',
            'ACCOUNT_NOT_SYNTHETIC',
          );
        }
      }

      const stored: Stored = { accountHolderName: name, accountNumber, ifsc };
      byUser.set(userId, stored);
      return view(stored);
    },
  };
}
