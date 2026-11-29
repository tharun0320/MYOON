/**
 * Fixture implementation of the PROPOSED seller application RPCs (Stage S1B-4B-2).
 *
 * Simulates the server so the onboarding screens are built against the intended rules:
 * caller from the session only; one live application per applicant (checked across every
 * record, not just the latest); no application for an account that already belongs to a
 * store; edits only in draft and changes_requested; strict input (no self-set status,
 * verification or approval); completeness checked on submit; compare-and-set revisions;
 * idempotent request ids scoped by caller, operation and request id, deduplicated while
 * in flight, with fingerprints that cover the whole payload and the expected revision.
 *
 * Decisions come only from `FixtureApplicationReviewer`, which stands in for the admin-side
 * `admin_seller_applications_decide` (Proposal 030). No seller screen can reach it.
 */
import {
  ApplicationIdSchema,
  RepositoryError,
  SellerApplicationRpc,
  SellerApplicationSchema,
  applicationContentIssues,
  isLiveApplication,
  normaliseApplicationContent,
  type ApplicationContent,
  type ApplicationFieldIssue,
  type ApplicationHistoryEntry,
  type ApplicationStatus,
  type ReviewerFeedback,
  type SellerApplication,
  type SellerContext,
} from '@myoon/contracts';
import type {
  ApplicationStepInput,
  SaveApplicationInput,
  SellerApplicationRepository,
} from '../features/onboarding/domain/application-repository';
import { APPLICATION_SEED } from './application-seed';
import type { FixturePersona } from './data';

interface ApplicationRecord {
  applicantUserId: string;
  /** Insertion order: the tie-breaker when two records share a timestamp (M1). */
  seq: number;
  value: SellerApplication;
}

interface ApplicationAccess {
  getPersona(): FixturePersona | null;
  simulate(): Promise<'ready' | 'empty' | 'error' | 'slow'>;
  now(): Date;
  /** Active store memberships of a user (from the team backend). */
  getMemberships(userId: string): readonly { storeId: string }[];
}

/** Simulated MYOON reviewer (admin side). Tests and demos only. */
export interface FixtureApplicationReviewer {
  requestChanges(applicationId: string, message: string, fieldIssues: ApplicationFieldIssue[]): void;
  approve(applicationId: string, message: string): void;
  reject(applicationId: string, message: string): void;
  /** Another session of the same applicant saving at the same time (concurrency tests). */
  concurrentApplicantEdit(applicationId: string, patch: Partial<ApplicationContent>): void;
}

export interface FixtureApplicationBackend {
  readonly repository: SellerApplicationRepository;
  readonly reviewer: FixtureApplicationReviewer;
  /** The `application` part of `seller_context()` for a user. */
  contextSummary(userId: string): SellerContext['application'];
}

type Operation = 'save' | 'submit' | 'withdraw';

const uuid = (prefix: string, n: number) => `00000000-0000-4000-8000-${prefix}${String(n).padStart(12 - prefix.length, '0')}`;

function invalid(message: string, code?: string): RepositoryError {
  return new RepositoryError('invalid', message, { sqlState: '22023', ...(code !== undefined ? { code } : {}) });
}
function businessRule(message: string, code: string): RepositoryError {
  return new RepositoryError('business_rule', message, { sqlState: '55000', code, retryable: false });
}
function conflict(message: string, code: string): RepositoryError {
  return new RepositoryError('conflict', message, { sqlState: '40001', code, retryable: false });
}
const reusedRequestId = () => conflict('This request id was already used for a different change.', 'IDEMPOTENCY_KEY_REUSED');

export function createFixtureApplicationBackend(access: ApplicationAccess): FixtureApplicationBackend {
  const records = new Map<string, ApplicationRecord>();
  const executed = new Map<string, { fingerprint: string; result: SellerApplication }>();
  const inFlight = new Map<string, { fingerprint: string; promise: Promise<SellerApplication> }>();
  let sequence = 100;
  let recordSequence = 0;
  let historySequence = 0;
  const nowIso = () => access.now().toISOString();
  const daysAgo = (days: number) => new Date(access.now().getTime() - days * 86_400_000).toISOString();

  function history(status: ApplicationStatus, actor: ApplicationHistoryEntry['actor'], note: string | null, at: string): ApplicationHistoryEntry {
    historySequence += 1;
    return { id: `apph-${String(historySequence)}`, status, actor, note, at };
  }

  function insert(applicantUserId: string, value: SellerApplication): void {
    recordSequence += 1;
    records.set(value.applicationId, { applicantUserId, seq: recordSequence, value });
  }

  for (const seed of APPLICATION_SEED) {
    const createdAt = daysAgo(seed.createdDaysAgo);
    const submittedAt = seed.submittedDaysAgo === null ? null : daysAgo(seed.submittedDaysAgo);
    const decidedAt = seed.decidedDaysAgo === null ? null : daysAgo(seed.decidedDaysAgo);
    const entries = [history('draft', 'applicant', 'Application started', createdAt)];
    if (submittedAt !== null) entries.push(history('submitted', 'applicant', 'Submitted for review', submittedAt));
    if (decidedAt !== null && seed.feedback !== null) entries.push(history(seed.status, 'myoon_reviewer', seed.feedback.message, decidedAt));
    insert(
      seed.applicantUserId,
      SellerApplicationSchema.parse({
        applicationId: uuid('000000aa', seed.seq),
        status: seed.status,
        revision: entries.length,
        content: seed.content,
        gstinVerification: 'unverified',
        locationVerification: 'not_verified',
        feedback: seed.feedback === null || decidedAt === null ? null : { ...seed.feedback, decidedAt },
        history: entries,
        resultingStoreId: seed.resultingStoreId,
        createdAt,
        updatedAt: decidedAt ?? submittedAt ?? createdAt,
        submittedAt,
        decidedAt,
      }),
    );
  }

  function requirePersona(): FixturePersona {
    const persona = access.getPersona();
    if (persona === null) throw new RepositoryError('unauthenticated', 'Sign in to continue your application.');
    return persona;
  }

  function recordsOf(userId: string): ApplicationRecord[] {
    return [...records.values()].filter((record) => record.applicantUserId === userId);
  }

  /**
   * The applicant's current application: the live one if there is one (there can be at most
   * one), otherwise the newest by creation time, ties broken by insertion order (M1).
   */
  function latestFor(userId: string): ApplicationRecord | null {
    const mine = recordsOf(userId);
    const newestFirst = (a: ApplicationRecord, b: ApplicationRecord) => b.value.createdAt.localeCompare(a.value.createdAt) || b.seq - a.seq;
    const live = mine.filter((record) => isLiveApplication(record.value.status)).sort(newestFirst);
    return live[0] ?? mine.sort(newestFirst)[0] ?? null;
  }

  /** The caller's own application by id. Anything else is not-found, never forbidden. */
  function ownRecord(userId: string, applicationId: string): ApplicationRecord {
    const record = records.get(applicationId);
    if (record === undefined || record.applicantUserId !== userId) {
      throw new RepositoryError('not_found', 'Application not found.', { sqlState: 'P0002' });
    }
    return record;
  }

  function requireEditable(record: ApplicationRecord): void {
    const status = record.value.status;
    if (status === 'submitted') {
      throw businessRule('This application is being reviewed, so it cannot be changed now.', 'APPLICATION_UNDER_REVIEW');
    }
    if (status === 'approved' || status === 'rejected' || status === 'withdrawn') {
      throw businessRule('This application is closed and cannot be changed.', 'APPLICATION_FINALIZED');
    }
  }

  function requireRevision(record: ApplicationRecord, expected: number): void {
    if (record.value.revision !== expected) {
      throw conflict('This application was changed somewhere else after you opened it.', 'REVISION_MISMATCH');
    }
  }

  function replace(record: ApplicationRecord, next: Partial<SellerApplication>, entry: ApplicationHistoryEntry | null): SellerApplication {
    const value = SellerApplicationSchema.parse({
      ...record.value,
      ...next,
      revision: record.value.revision + 1,
      history: entry === null ? record.value.history : [...record.value.history, entry],
      updatedAt: nowIso(),
    });
    record.value = value;
    return value;
  }

  function refuseExistingSeller(persona: FixturePersona): void {
    if (access.getMemberships(persona.userId).length > 0) {
      throw businessRule('This account already manages a store on MYOON, so it cannot open a new application here.', 'EXISTING_SELLER');
    }
  }

  /**
   * One mutation, idempotent per (caller, operation, request id).
   * - A finished request with the same fingerprint returns its first answer.
   * - The same request still in flight shares its promise, so concurrent duplicates never
   *   apply twice or write two history entries (L2).
   * - The same key with a different fingerprint is refused at once, finished or in flight.
   * Only successes are remembered; a refusal can be retried after the cause is fixed.
   */
  async function mutate(op: Operation, requestId: string, payload: unknown, body: (persona: FixturePersona) => SellerApplication): Promise<SellerApplication> {
    const persona = requirePersona();
    const key = `${persona.userId}:${op}:${requestId}`;
    const fingerprint = JSON.stringify(payload);
    const finished = executed.get(key);
    if (finished !== undefined) {
      if (finished.fingerprint !== fingerprint) throw reusedRequestId();
      return finished.result;
    }
    const pending = inFlight.get(key);
    if (pending !== undefined) {
      if (pending.fingerprint !== fingerprint) throw reusedRequestId();
      return pending.promise;
    }
    const promise = (async () => {
      await access.simulate();
      // The session must still be the same caller when the "server" runs the call.
      if (access.getPersona()?.userId !== persona.userId) {
        throw new RepositoryError('unauthenticated', 'Sign in to continue your application.');
      }
      return body(persona);
    })();
    inFlight.set(key, { fingerprint, promise });
    try {
      const result = await promise;
      executed.set(key, { fingerprint, result });
      return result;
    } finally {
      inFlight.delete(key);
    }
  }

  const repository: SellerApplicationRepository = {
    async get() {
      const scenario = await access.simulate();
      const persona = requirePersona();
      if (scenario === 'empty') return null;
      return latestFor(persona.userId)?.value ?? null;
    },

    save(input: SaveApplicationInput) {
      const parsed = SellerApplicationRpc.seller_application_save.params.safeParse({
        p_application_id: input.applicationId,
        p_expected_revision: input.expectedRevision,
        p_content: input.content,
        p_request_id: input.requestId,
      });
      if (!parsed.success) {
        const readOnly = parsed.error.issues.some((issue) => issue.code === 'unrecognized_keys');
        return Promise.reject(
          invalid(
            readOnly ? 'Some of these fields can only be set by MYOON.' : 'The application contains values that are not allowed.',
            readOnly ? 'READ_ONLY_FIELD' : 'INVALID_CONTENT',
          ),
        );
      }
      const { p_application_id: applicationId, p_expected_revision: expectedRevision } = parsed.data;
      const content = normaliseApplicationContent(parsed.data.p_content);
      return mutate('save', input.requestId, [applicationId, expectedRevision, content], (persona) => {
        refuseExistingSeller(persona);
        const formatIssue = applicationContentIssues(content, 'draft')[0];
        if (formatIssue !== undefined) throw invalid(formatIssue.message, 'INVALID_CONTENT');

        if (applicationId === null) {
          // Uniqueness is checked across every record of the applicant (M1).
          const mine = recordsOf(persona.userId);
          if (mine.some((record) => isLiveApplication(record.value.status))) {
            throw conflict('You already have an application in progress. Continue that one instead.', 'LIVE_APPLICATION_EXISTS');
          }
          if (mine.some((record) => record.value.status === 'approved')) {
            throw businessRule('Your application was already approved.', 'ALREADY_APPROVED');
          }
          sequence += 1;
          const t = nowIso();
          const value = SellerApplicationSchema.parse({
            applicationId: ApplicationIdSchema.parse(uuid('000000aa', sequence)),
            status: 'draft',
            revision: 1,
            content,
            gstinVerification: 'unverified',
            locationVerification: 'not_verified',
            feedback: null,
            history: [history('draft', 'applicant', 'Application started', t)],
            resultingStoreId: null,
            createdAt: t,
            updatedAt: t,
            submittedAt: null,
            decidedAt: null,
          });
          insert(persona.userId, value);
          return value;
        }

        const record = ownRecord(persona.userId, applicationId);
        requireEditable(record);
        requireRevision(record, expectedRevision ?? 0);
        return replace(record, { content }, null);
      });
    },

    submit(input: ApplicationStepInput) {
      const parsed = SellerApplicationRpc.seller_application_submit.params.safeParse({
        p_application_id: input.applicationId,
        p_expected_revision: input.expectedRevision,
        p_request_id: input.requestId,
      });
      if (!parsed.success) return Promise.reject(invalid('The submission request is not valid.'));
      return mutate('submit', input.requestId, [input.applicationId, input.expectedRevision], (persona) => {
        refuseExistingSeller(persona);
        const record = ownRecord(persona.userId, input.applicationId);
        requireEditable(record);
        requireRevision(record, input.expectedRevision);
        const issues = applicationContentIssues(record.value.content, 'submit');
        if (issues.length > 0) {
          throw invalid(
            `The application is not complete yet: ${String(issues.length)} ${issues.length === 1 ? 'answer needs' : 'answers need'} attention.`,
            'APPLICATION_INCOMPLETE',
          );
        }
        const resubmission = record.value.status === 'changes_requested';
        const t = nowIso();
        return replace(
          record,
          { status: 'submitted', submittedAt: t },
          history('submitted', 'applicant', resubmission ? 'Resubmitted with corrections' : 'Submitted for review', t),
        );
      });
    },

    withdraw(input) {
      const parsed = SellerApplicationRpc.seller_application_withdraw.params.safeParse({
        p_application_id: input.applicationId,
        p_expected_revision: input.expectedRevision,
        p_reason: input.reason,
        p_request_id: input.requestId,
      });
      if (!parsed.success) return Promise.reject(invalid('The withdrawal request is not valid.'));
      const reason = parsed.data.p_reason === null || parsed.data.p_reason === '' ? null : parsed.data.p_reason;
      return mutate('withdraw', input.requestId, [input.applicationId, input.expectedRevision, reason], (persona) => {
        // Same caller check as save and submit (L2).
        refuseExistingSeller(persona);
        const record = ownRecord(persona.userId, input.applicationId);
        if (!isLiveApplication(record.value.status)) {
          throw businessRule('This application is closed and cannot be changed.', 'APPLICATION_FINALIZED');
        }
        requireRevision(record, input.expectedRevision);
        return replace(record, { status: 'withdrawn' }, history('withdrawn', 'applicant', reason ?? 'Withdrawn by the applicant', nowIso()));
      });
    },
  };

  function decide(applicationId: string, status: 'changes_requested' | 'approved' | 'rejected', message: string, fieldIssues: ApplicationFieldIssue[]) {
    const record = records.get(applicationId);
    if (record === undefined) throw new RepositoryError('not_found', 'Application not found.');
    if (record.value.status !== 'submitted') {
      throw businessRule('Only a submitted application can be decided.', 'NOT_SUBMITTED');
    }
    if (message.trim() === '') throw invalid('A decision needs a message for the applicant.');
    const t = nowIso();
    const feedback: ReviewerFeedback = { decision: status, message: message.trim(), fieldIssues, decidedAt: t };
    // In-session approval does not create a store in this preview (design summary §3).
    replace(record, { status, feedback, decidedAt: t, resultingStoreId: null }, history(status, 'myoon_reviewer', message.trim(), t));
  }

  const reviewer: FixtureApplicationReviewer = {
    requestChanges: (id, message, fieldIssues) => {
      if (fieldIssues.length === 0) throw invalid('Say which answers need correcting.');
      decide(id, 'changes_requested', message, fieldIssues);
    },
    approve: (id, message) => {
      decide(id, 'approved', message, []);
    },
    reject: (id, message) => {
      decide(id, 'rejected', message, []);
    },
    concurrentApplicantEdit(id, patch) {
      const record = records.get(id);
      if (record === undefined) throw new RepositoryError('not_found', 'Application not found.');
      replace(record, { content: normaliseApplicationContent({ ...record.value.content, ...patch }) }, null);
    },
  };

  return {
    repository,
    reviewer,
    contextSummary(userId) {
      const latest = latestFor(userId);
      if (latest === null) return null;
      return {
        status: latest.value.status,
        proposedStoreName: latest.value.content.storeName === '' ? 'Untitled boutique' : latest.value.content.storeName,
        updatedAt: latest.value.updatedAt,
      };
    },
  };
}
