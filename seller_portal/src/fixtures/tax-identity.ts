import { RepositoryError } from '@myoon/contracts';
import {
  ENROLMENT_ID_PATTERN,
  PAN_NAME_MAX,
  PAN_PATTERN,
  maskPan,
  type SaveTaxIdentityInput,
  type TaxIdentity,
  type TaxIdentityRepository,
} from '../features/onboarding/domain/tax-identity-repository';

/**
 * SYNTHETIC ONLY. Simulates the PROPOSED tax-identity port for the fixture preview.
 *
 * - Values live in this object's memory for the life of the tab: never sessionStorage,
 *   localStorage or any request. A reload forgets them.
 * - Only synthetic values are accepted, so a real PAN is never kept even by mistake:
 *   a PAN's fourth letter is its holder type (P, C, H, F, A, T, B, L, J, G…); no real PAN uses
 *   Z there. Enrolment IDs must start with TEST.
 */
export const FIXTURE_SAMPLE_PAN = 'ABCZE1234F';
export const FIXTURE_ENROLMENT_PREFIX = 'TEST';
export const FIXTURE_SAMPLE_ENROLMENT_ID = 'TEST0000000001';
export const FIXTURE_SAMPLE_GSTIN = '33ABCDE1234F1Z7';

const isSyntheticPan = (pan: string) => PAN_PATTERN.test(pan) && pan.charAt(3) === 'Z';

interface Stored {
  nameAsPerPan: string;
  pan: string;
  enrolmentId: string;
}

function invalid(message: string, code: string): RepositoryError {
  return new RepositoryError('invalid', message, { code });
}

export function createFixtureTaxIdentity(options: { wait: () => Promise<void>; currentUserId: () => string }): TaxIdentityRepository {
  const byUser = new Map<string, Stored>();
  const view = (stored: Stored): TaxIdentity => ({
    nameAsPerPan: stored.nameAsPerPan,
    maskedPan: maskPan(stored.pan),
    enrolmentId: stored.enrolmentId,
  });

  return {
    async get() {
      await options.wait();
      const stored = byUser.get(options.currentUserId());
      return stored === undefined ? null : view(stored);
    },
    async save(input: SaveTaxIdentityInput) {
      await options.wait();
      const userId = options.currentUserId();
      const name = input.nameAsPerPan.trim();
      if (name === '' || name.length > PAN_NAME_MAX) throw invalid('Enter the name exactly as it is printed on the PAN card.', 'INVALID_CONTENT');

      const previous = byUser.get(userId);
      let pan: string;
      if (input.pan === null) {
        if (previous === undefined) throw invalid('Enter your PAN.', 'PAN_REQUIRED');
        pan = previous.pan;
      } else {
        pan = input.pan.trim().toUpperCase();
        if (!PAN_PATTERN.test(pan)) throw invalid('Enter a 10-character PAN: 5 letters, 4 digits, then a letter.', 'INVALID_CONTENT');
        if (!isSyntheticPan(pan)) {
          throw invalid(
            'This preview accepts only synthetic test PANs (fourth letter Z, such as ABCZE1234F). Never enter a real PAN here.',
            'PAN_NOT_SYNTHETIC',
          );
        }
      }

      const enrolmentId = input.enrolmentId.trim().toUpperCase();
      if (enrolmentId !== '') {
        if (!ENROLMENT_ID_PATTERN.test(enrolmentId)) throw invalid('Use letters and digits only, up to 20 characters.', 'INVALID_CONTENT');
        if (!enrolmentId.startsWith(FIXTURE_ENROLMENT_PREFIX)) {
          throw invalid(
            'This preview accepts only synthetic Enrolment IDs that start with TEST. Never enter a real one here.',
            'ENROLMENT_NOT_SYNTHETIC',
          );
        }
      }

      const stored: Stored = { nameAsPerPan: name, pan, enrolmentId };
      byUser.set(userId, stored);
      return view(stored);
    },
    async clear() {
      await options.wait();
      byUser.delete(options.currentUserId());
    },
  };
}
