import type { SellerAgreement } from '@myoon/contracts';

/**
 * The seller agreement an applicant must accept before submitting (Step 03B, D8). No method takes
 * a user id. Returns null when no agreement is published, in which case Submit stays disabled.
 */
export interface SellerAgreementRepository {
  current(): Promise<SellerAgreement | null>;
}
