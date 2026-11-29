/**
 * LOCAL DEVELOPMENT ONLY (Step 03B): the seven-screen onboarding against the local Supabase stack.
 * Implements the existing ports; the screens are unchanged except where the owner asked.
 *
 * Screens 3 and 4 save their extra details (categories, landmark, hours) before the main
 * application save. Those details are held here and sent INSIDE that one save, so the whole screen
 * is written in a single revision-checked, idempotent database call (no false "changed in another
 * tab" conflicts). PAN goes only to the seller-tax-identity Edge Function, which encrypts it first.
 * Bank details are not collected (D7): Screen 5 shows them as collected after approval.
 */
import { FunctionsHttpError, type SupabaseClient } from '@supabase/supabase-js';
import {
  RepositoryError,
  SellerAgreementSchema,
  SellerApplicationSchema,
  repositoryErrorFromSqlState,
  type RepositoryErrorKind,
  type SellerApplication,
  type StoreCategoryId,
  type StoreHour,
} from '@myoon/contracts';
import type { SellerApplicationRepository } from '../features/onboarding/domain/application-repository';
import type { SellerAgreementRepository } from '../features/onboarding/domain/agreement-repository';
import type { BankDetailsRepository } from '../features/onboarding/domain/bank-details-repository';
import type { StoreLocationRepository } from '../features/onboarding/domain/store-location-repository';
import { STORE_CATEGORY_IDS, type StoreProfileRepository } from '../features/onboarding/domain/store-profile-repository';
import type { TaxIdentity, TaxIdentityRepository } from '../features/onboarding/domain/tax-identity-repository';

const KIND_OF_CODE: Readonly<Record<string, RepositoryErrorKind>> = {
  REVISION_MISMATCH: 'conflict',
  LIVE_APPLICATION_EXISTS: 'conflict',
  IDEMPOTENCY_KEY_REUSED: 'conflict',
  NOT_FOUND: 'not_found',
  NOT_REGISTERED: 'unauthorised',
  INVALID_CONTENT: 'invalid',
  APPLICATION_INCOMPLETE: 'invalid',
  PAN_REQUIRED: 'invalid',
  PAN_NOT_SYNTHETIC: 'invalid',
  ENROLMENT_NOT_SYNTHETIC: 'invalid',
};
const LOCAL_MESSAGES: Readonly<Record<string, string>> = {
  PAN_NOT_SYNTHETIC: 'Local testing accepts only synthetic PANs (4th letter Z), such as ABCZE1234F.',
  ENROLMENT_NOT_SYNTHETIC: 'Local testing accepts only synthetic Enrolment IDs that start with TEST.',
  PAN_REQUIRED: 'Enter your PAN.',
};

/** PostgREST/Postgres codes meaning "no valid session": 42501 denied, PGRST301 bad JWT, PGRST303 expired JWT (Step 03D). */
export const SESSION_ERROR_CODES: ReadonlySet<string> = new Set(['42501', 'PGRST301', 'PGRST303']);

function outcomeError(outcome: Record<string, unknown>): RepositoryError {
  const code = typeof outcome.code === 'string' ? outcome.code : 'UNKNOWN';
  const issues = Array.isArray(outcome.issues) ? (outcome.issues as { message?: unknown }[]) : [];
  const detail = issues.map((issue) => (typeof issue.message === 'string' ? issue.message : '')).filter((m) => m !== '').join(' ');
  return new RepositoryError(KIND_OF_CODE[code] ?? 'business_rule', LOCAL_MESSAGES[code] ?? (detail !== '' ? detail : code), { code });
}

/** Unwraps the `{ result: 'ok' | 'error' }` envelope every Step 03B function returns. */
async function call(client: SupabaseClient, name: string, args?: Record<string, unknown>): Promise<Record<string, unknown>> {
  const response = await client.rpc(name, args);
  if (response.error) {
    if (SESSION_ERROR_CODES.has(response.error.code)) throw new RepositoryError('unauthenticated', 'Sign in to continue.');
    throw response.error.code === '' ? new RepositoryError('unreachable', 'MYOON could not be reached.') : repositoryErrorFromSqlState(response.error.code, 'The request failed.');
  }
  const data: unknown = response.data;
  if (typeof data !== 'object' || data === null) throw new RepositoryError('unknown', 'Unexpected answer from MYOON.');
  const outcome = data as Record<string, unknown>;
  if (outcome.result !== 'ok') throw outcomeError(outcome);
  return outcome;
}

function parseApplication(raw: unknown): SellerApplication | null {
  if (raw === null || raw === undefined) return null;
  const parsed = SellerApplicationSchema.safeParse(raw);
  if (!parsed.success) throw new RepositoryError('unknown', 'Your application could not be read.');
  return parsed.data;
}

export function createLocalOnboarding(client: SupabaseClient): {
  applications: SellerApplicationRepository;
  storeProfile: StoreProfileRepository;
  storeLocation: StoreLocationRepository;
  taxIdentity: TaxIdentityRepository;
  bankDetails: BankDetailsRepository;
  agreements: SellerAgreementRepository;
} {
  // Screen 3/4 details waiting for that screen's application save (memory only).
  let pending: { storeCategories?: StoreCategoryId[]; landmark?: string; weeklyHours?: StoreHour[] } = {};
  // The tax identity revision last read; a PAN change must quote it (compare-and-set).
  let taxRevision = 0;
  // Step 03D: held details belong to one signed-in person. Sign-out or a different account drops them.
  let pendingUser: string | null = null;
  client.auth.onAuthStateChange((event, authSession) => {
    const user = authSession?.user.id ?? null;
    if (event === 'SIGNED_OUT' || user !== pendingUser) {
      pending = {};
      taxRevision = 0;
    }
    pendingUser = user;
  });

  const applications: SellerApplicationRepository = {
    async get() {
      return parseApplication((await call(client, 'seller_application_get')).application);
    },
    async save({ applicationId, expectedRevision, content, requestId }) {
      const merged = { ...(content as Record<string, unknown>), ...pending };
      // Step 03D: drop held details whether the save worked or not; each screen re-sends them on retry.
      pending = {};
      const outcome = await call(client, 'seller_application_save', {
        p_application_id: applicationId,
        p_expected_revision: expectedRevision,
        p_content: merged,
        p_request_id: requestId,
      });
      const saved = parseApplication(outcome.application);
      if (saved === null) throw new RepositoryError('unknown', 'Your application could not be read.');
      return saved;
    },
    async submit({ applicationId, expectedRevision, requestId, agreementVersion }) {
      const outcome = await call(client, 'seller_application_submit', {
        p_application_id: applicationId,
        p_expected_revision: expectedRevision,
        p_agreement_version: agreementVersion ?? null,
        p_request_id: requestId,
      });
      const saved = parseApplication(outcome.application);
      if (saved === null) throw new RepositoryError('unknown', 'Your application could not be read.');
      return saved;
    },
    async withdraw({ applicationId, expectedRevision, requestId, reason }) {
      const outcome = await call(client, 'seller_application_withdraw', {
        p_application_id: applicationId,
        p_expected_revision: expectedRevision,
        p_reason: reason,
        p_request_id: requestId,
      });
      const saved = parseApplication(outcome.application);
      if (saved === null) throw new RepositoryError('unknown', 'Your application could not be read.');
      return saved;
    },
  };

  // Step 03D: a rejected or withdrawn application is history; its details do not prefill a new one.
  const editableApplication = async () => {
    const application = await applications.get();
    return application === null || application.status === 'rejected' || application.status === 'withdrawn' ? null : application;
  };

  const storeProfile: StoreProfileRepository = {
    async get() {
      const application = await editableApplication();
      return application === null ? null : { categories: application.content.storeCategories ?? [], logo: null, storefront: null };
    },
    save({ categories, logo, storefront }) {
      // D6: photo uploads are deferred; Screen 3 already hides the picker outside fixture mode.
      if (logo.kind === 'replace' || storefront.kind === 'replace') {
        return Promise.reject(new RepositoryError('not_configured', 'Photo uploads are not available yet.'));
      }
      if (categories.some((id) => !STORE_CATEGORY_IDS.has(id))) {
        return Promise.reject(new RepositoryError('invalid', 'Choose categories from the list.', { code: 'CATEGORY_UNKNOWN' }));
      }
      pending = { ...pending, storeCategories: [...categories] };
      return Promise.resolve({ categories: [...categories], logo: null, storefront: null });
    },
  };

  const storeLocation: StoreLocationRepository = {
    async get() {
      const application = await editableApplication();
      const landmark = application?.content.landmark ?? '';
      const weeklyHours = application?.content.weeklyHours ?? [];
      // Nothing saved yet: null keeps Screen 4's approved starting state (every day open, times blank).
      return landmark === '' && weeklyHours.length === 0 ? null : { landmark, weeklyHours };
    },
    save(details) {
      pending = { ...pending, landmark: details.landmark, weeklyHours: [...details.weeklyHours] };
      return Promise.resolve(details);
    },
  };

  const toTaxIdentity = (raw: unknown): TaxIdentity | null => {
    if (raw === null || typeof raw !== 'object') {
      taxRevision = 0;
      return null;
    }
    const value = raw as Record<string, unknown>;
    taxRevision = typeof value.revision === 'number' ? value.revision : 0;
    return {
      nameAsPerPan: String(value.nameAsPerPan),
      maskedPan: String(value.maskedPan),
      enrolmentId: String(value.enrolmentId),
      eligibilityDeclarationVersion: typeof value.eligibilityDeclarationVersion === 'string' ? value.eligibilityDeclarationVersion : null,
    };
  };

  const taxIdentity: TaxIdentityRepository = {
    async get() {
      return toTaxIdentity((await call(client, 'seller_tax_identity_get')).taxIdentity);
    },
    // Step 03D: provisional local wording, pending CA and legal review. The database checks the version.
    eligibilityDeclaration: {
      version: 'LOCAL-NONGST-0',
      text: 'I confirm my business is not required to register for GST for the goods I will sell on MYOON, and I will tell MYOON if that changes.',
    },
    async save({ nameAsPerPan, pan, enrolmentId, eligibilityDeclarationVersion }) {
      // The PAN travels only to the Edge Function, which encrypts it before the database sees it.
      const invoked = await client.functions.invoke<Record<string, unknown> | null>('seller-tax-identity', {
        body: { expectedRevision: taxRevision, requestId: crypto.randomUUID(), nameAsPerPan, pan, enrolmentId, eligibilityDeclarationVersion: eligibilityDeclarationVersion ?? null },
      });
      const error: unknown = invoked.error;
      if (error !== null) {
        if (error instanceof FunctionsHttpError && [401, 403].includes((error.context as Response).status)) {
          throw new RepositoryError('unauthenticated', 'Sign in again to continue.');
        }
        throw new RepositoryError(error instanceof FunctionsHttpError ? 'unknown' : 'unreachable', 'PAN details could not be saved.');
      }
      const outcome = invoked.data ?? {};
      if (outcome.result !== 'ok') throw outcomeError(outcome);
      const saved = toTaxIdentity(outcome.taxIdentity);
      if (saved === null) throw new RepositoryError('unknown', 'PAN details could not be read back.');
      return saved;
    },
    async clear() {
      await call(client, 'seller_tax_identity_clear', { p_expected_revision: taxRevision, p_request_id: crypto.randomUUID() });
      taxRevision = 0;
    },
  };

  const bankDetails: BankDetailsRepository = {
    collection: 'after_approval',
    get: () => Promise.resolve(null),
    save: () => Promise.reject(new RepositoryError('not_configured', 'Bank details are collected after your business is approved.')),
  };

  const agreements: SellerAgreementRepository = {
    async current() {
      const raw = (await call(client, 'seller_agreement_current')).agreement;
      if (raw === null || raw === undefined) return null;
      const parsed = SellerAgreementSchema.safeParse(raw);
      if (!parsed.success) throw new RepositoryError('unknown', 'The seller agreement could not be read.');
      return parsed.data;
    },
  };

  return { applications, storeProfile, storeLocation, taxIdentity, bankDetails, agreements };
}
