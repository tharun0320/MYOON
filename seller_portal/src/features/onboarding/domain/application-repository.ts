import type { SellerApplication } from '@myoon/contracts';

export interface SaveApplicationInput {
  /** null creates the caller's draft. */
  applicationId: string | null;
  expectedRevision: number | null;
  /** Checked by the server against the strict `ApplicationContentSchema`. */
  content: unknown;
  requestId: string;
}

export interface ApplicationStepInput {
  applicationId: string;
  expectedRevision: number;
  requestId: string;
  /** Submit only (Step 03B, D8): the seller agreement version the applicant accepted. */
  agreementVersion?: string;
}

/**
 * The signed-in user's own seller application (PROPOSED Proposal 025 RPCs).
 * No method takes an applicant id: the server resolves the caller from the session.
 */
export interface SellerApplicationRepository {
  /** `seller_application_get`: the caller's latest application, or null. */
  get(): Promise<SellerApplication | null>;
  /** `seller_application_save`. */
  save(input: SaveApplicationInput): Promise<SellerApplication>;
  /** `seller_application_submit`. */
  submit(input: ApplicationStepInput): Promise<SellerApplication>;
  /** `seller_application_withdraw`. */
  withdraw(input: ApplicationStepInput & { reason: string | null }): Promise<SellerApplication>;
}
