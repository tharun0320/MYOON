/**
 * PROPOSED seller application RPCs (Stage S1B-4B-2, S0 §7.2 Proposal 025).
 *
 * NONE OF THESE FUNCTIONS EXIST IN SQL. Names follow the S0 list
 * (`seller_application_save`, `_submit`, `_withdraw`) plus `seller_application_get`.
 *
 * Server rules each call must enforce:
 * - the caller comes from auth.uid(); no parameter names an applicant, so nobody can read
 *   or change another applicant's application (an unknown or foreign id is not-found);
 * - one live application (draft, submitted, changes_requested) per applicant;
 *   an account that already belongs to a store cannot apply (EXISTING_SELLER, pending owner decision);
 * - content may change only in draft and changes_requested; `submitted` is under review and
 *   approved, rejected and withdrawn are final;
 * - `p_content` is a strict object: status, verification, reviewer and store fields are refused;
 * - submit re-runs `applicationContentIssues(content, 'submit')` and refuses incomplete content;
 * - `p_expected_revision` is compare-and-set; `p_request_id` is idempotent per caller with a
 *   payload fingerprint that includes the expected revision.
 * Contract v2 (Step 03B, local implementation): the SQL functions answer `{ result: 'ok', application }` or
 * `{ result: 'error', code, issues? }` so request records and counters always commit; the seller
 * portal adapter unwraps that envelope into these `returns` shapes or a RepositoryError.
 * Decisions (approve, reject, request changes) are admin-side only
 * (`admin_seller_applications_decide`, Proposal 030), never callable by an applicant.
 */
import { z } from 'zod';
import { ApplicationIdSchema, RequestIdSchema } from '../domain/ids';
import { ApplicationContentSchema, SellerApplicationSchema } from '../domain/seller-application';

const revision = z.number().int().min(1);

export const SellerApplicationRpc = {
  seller_application_get: {
    params: z.object({}).strict(),
    returns: z.object({ application: SellerApplicationSchema.nullable() }),
  },
  seller_application_save: {
    params: z
      .object({
        /** null creates the caller's draft; otherwise the caller's own live application. */
        p_application_id: ApplicationIdSchema.nullable(),
        p_expected_revision: revision.nullable(),
        p_content: ApplicationContentSchema,
        p_request_id: RequestIdSchema,
      })
      .strict()
      .refine((p) => (p.p_application_id === null) === (p.p_expected_revision === null), {
        message: 'A new draft has no revision; an existing application needs its expected revision',
        path: ['p_expected_revision'],
      }),
    returns: SellerApplicationSchema,
  },
  seller_application_submit: {
    params: z
      .object({
        p_application_id: ApplicationIdSchema,
        p_expected_revision: revision,
        p_request_id: RequestIdSchema,
        /** Contract v2 (Step 03B, D8): the seller agreement version the applicant accepted. */
        p_agreement_version: z.string().min(1).max(40).optional(),
      })
      .strict(),
    returns: SellerApplicationSchema,
  },
  seller_application_withdraw: {
    params: z
      .object({
        p_application_id: ApplicationIdSchema,
        p_expected_revision: revision,
        p_reason: z.string().trim().max(500).nullable(),
        p_request_id: RequestIdSchema,
      })
      .strict(),
    returns: SellerApplicationSchema,
  },
} as const;

export type SellerApplicationRpcName = keyof typeof SellerApplicationRpc;
