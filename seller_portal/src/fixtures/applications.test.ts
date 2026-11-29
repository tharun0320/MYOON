import { beforeEach, describe, expect, it } from 'vitest';
import {
  EMPTY_APPLICATION_CONTENT,
  RepositoryError,
  SellerApplicationSchema,
  isRepositoryError,
  type ApplicationContent,
  type SellerApplication,
} from '@myoon/contracts';
import { createFixtureBackend } from './index';

let backend: ReturnType<typeof createFixtureBackend>;
let seq = 0;
const rid = () => `00000000-0000-4000-8000-${String(++seq).padStart(12, '0')}`;
const repo = () => backend.repositories.applications;
async function as(persona: string) {
  await backend.repositories.fixtureControls?.startSession(persona);
}
async function failure(promise: Promise<unknown>): Promise<RepositoryError> {
  try {
    await promise;
  } catch (error) {
    if (isRepositoryError(error)) return error;
    throw error;
  }
  throw new Error('expected the call to fail');
}
async function mine(): Promise<SellerApplication> {
  const app = await repo().get();
  if (app === null) throw new Error('no application');
  return app;
}

const COMPLETE: ApplicationContent = {
  ...EMPTY_APPLICATION_CONTENT,
  storeName: 'Fixture Newcomer Boutique',
  categoryLabel: 'Linen essentials',
  fashionGroups: ['womenswear', 'menswear'],
  description: 'Everyday linen shirts and dresses, cut and finished in our studio.',
  contactName: 'Fixture Newcomer',
  contactEmail: 'newcomer@fixture.invalid',
  contactPhone: '+10000000004',
  addressLine1: '4 Sample Street',
  city: 'Chennai',
  stateCode: '33',
  postalCode: '600004',
  legalName: 'Fixture Newcomer Boutique',
  businessType: 'sole_proprietorship',
  taxpayerType: 'unregistered',
  declarationAccepted: true,
};

beforeEach(async () => {
  window.sessionStorage.clear();
  backend = createFixtureBackend({ latencyMs: 0 });
  await as('newcomer');
});

describe('seeded applicants and seller context', () => {
  it('each persona sees only its own application, matching the context summary', async () => {
    const expected: Record<string, string | null> = {
      newcomer: null,
      'applicant-draft': 'draft',
      applicant: 'submitted',
      'applicant-changes': 'changes_requested',
      'applicant-rejected': 'rejected',
      'approved-owner': 'approved',
      'owner-multi': null,
      'staff-single': null,
    };
    for (const [persona, status] of Object.entries(expected)) {
      await as(persona);
      const app = await repo().get();
      expect(app?.status ?? null).toBe(status);
      const context = await backend.repositories.sellerContext.getContext();
      expect(context.application?.status ?? null).toBe(status);
      if (app !== null) expect(SellerApplicationSchema.safeParse(app).success).toBe(true);
    }
  });

  it('applicant-entered GSTINs and locations are never verified', async () => {
    for (const persona of ['applicant', 'applicant-changes', 'approved-owner']) {
      await as(persona);
      const app = await mine();
      expect(app.gstinVerification).toBe('unverified');
      expect(app.locationVerification).toBe('not_verified');
    }
  });

  it('the approved owner has a store whose own status is pending, not "approved"', async () => {
    await as('approved-owner');
    const app = await mine();
    expect(app.resultingStoreId).toBe('devfx-kalam-craft-house');
    const context = await backend.repositories.sellerContext.getContext();
    expect(context.memberships).toEqual([expect.objectContaining({ storeId: 'devfx-kalam-craft-house', role: 'owner', storeStatus: 'pending' })]);
  });
});

describe('drafts (seller_application_save)', () => {
  it('creates a partial draft, then updates it with compare-and-set', async () => {
    const draft = await repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Half done' }, requestId: rid() });
    expect(draft).toMatchObject({ status: 'draft', revision: 1 });
    const updated = await repo().save({ applicationId: draft.applicationId, expectedRevision: 1, content: { ...draft.content, city: ' Chennai ' }, requestId: rid() });
    expect(updated.revision).toBe(2);
    expect(updated.content.city).toBe('Chennai');
    const stale = await failure(repo().save({ applicationId: draft.applicationId, expectedRevision: 1, content: draft.content, requestId: rid() }));
    expect(stale).toMatchObject({ kind: 'conflict', code: 'REVISION_MISMATCH' });
  });

  it('refuses a second live application', async () => {
    await repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() });
    const second = await failure(repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() }));
    expect(second.code).toBe('LIVE_APPLICATION_EXISTS');
  });

  it('refuses malformed values in a draft and any field only MYOON may set', async () => {
    expect((await failure(repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, postalCode: '12' }, requestId: rid() }))).code).toBe('INVALID_CONTENT');
    for (const extra of [{ status: 'approved' }, { gstinVerification: 'verified' }, { resultingStoreId: 'devfx-x' }, { isVerified: true }]) {
      const error = await failure(repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, ...extra }, requestId: rid() }));
      expect(error.code).toBe('READ_ONLY_FIELD');
    }
    expect(await repo().get()).toBeNull();
  });

  it('identical retries return the first answer; a reused id with other content is refused', async () => {
    const requestId = rid();
    const input = { applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Once' }, requestId };
    const [a, b] = await Promise.all([repo().save(input), repo().save(input)]);
    expect(b).toEqual(a);
    expect((await repo().save(input)).applicationId).toBe(a.applicationId);
    const reused = await failure(repo().save({ ...input, content: { ...input.content, storeName: 'Twice' } }));
    expect(reused.code).toBe('IDEMPOTENCY_KEY_REUSED');
    expect((await mine()).revision).toBe(1);
  });

  it('two different saves on the same revision: exactly one wins', async () => {
    const draft = await repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() });
    const results = await Promise.allSettled([
      repo().save({ applicationId: draft.applicationId, expectedRevision: 1, content: { ...draft.content, city: 'Chennai' }, requestId: rid() }),
      repo().save({ applicationId: draft.applicationId, expectedRevision: 1, content: { ...draft.content, city: 'Madurai' }, requestId: rid() }),
    ]);
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(results.filter((r) => r.status === 'rejected')).toHaveLength(1);
    expect((await mine()).revision).toBe(2);
  });

  it('a save from another session of the same applicant makes this one stale', async () => {
    await as('applicant-draft');
    const app = await mine();
    backend.applicationReviewer.concurrentApplicantEdit(app.applicationId, { city: 'Chennai' });
    const stale = await failure(repo().save({ applicationId: app.applicationId, expectedRevision: app.revision, content: app.content, requestId: rid() }));
    expect(stale.code).toBe('REVISION_MISMATCH');
  });
});

describe('submission and review (seller_application_submit / reviewer)', () => {
  it('refuses an incomplete application; accepts a complete one exactly once', async () => {
    const draft = await repo().save({ applicationId: null, expectedRevision: null, content: { ...COMPLETE, declarationAccepted: false }, requestId: rid() });
    expect((await failure(repo().submit({ applicationId: draft.applicationId, expectedRevision: 1, requestId: rid() }))).code).toBe('APPLICATION_INCOMPLETE');
    const ready = await repo().save({ applicationId: draft.applicationId, expectedRevision: 1, content: COMPLETE, requestId: rid() });
    const requestId = rid();
    const submitted = await repo().submit({ applicationId: ready.applicationId, expectedRevision: ready.revision, requestId });
    expect(submitted.status).toBe('submitted');
    expect(await repo().submit({ applicationId: ready.applicationId, expectedRevision: ready.revision, requestId })).toEqual(submitted);
    // A second submission with a new request id is refused, whatever revision it carries.
    expect((await failure(repo().submit({ applicationId: ready.applicationId, expectedRevision: ready.revision, requestId: rid() }))).code).toBe('APPLICATION_UNDER_REVIEW');
    expect((await failure(repo().submit({ applicationId: ready.applicationId, expectedRevision: submitted.revision, requestId: rid() }))).code).toBe('APPLICATION_UNDER_REVIEW');
    expect((await mine()).history.filter((h) => h.status === 'submitted')).toHaveLength(1);
  });

  it('a submitted application is locked; finalized ones cannot change', async () => {
    await as('applicant');
    const submitted = await mine();
    expect((await failure(repo().save({ applicationId: submitted.applicationId, expectedRevision: submitted.revision, content: submitted.content, requestId: rid() }))).code).toBe('APPLICATION_UNDER_REVIEW');
    for (const persona of ['applicant-rejected', 'approved-owner']) {
      await as(persona);
      const app = await mine();
      expect((await failure(repo().save({ applicationId: app.applicationId, expectedRevision: app.revision, content: app.content, requestId: rid() }))).code).toMatch(/APPLICATION_FINALIZED|EXISTING_SELLER/);
      // An approved owner is now an existing seller, refused first like save and submit (L2).
      expect((await failure(repo().withdraw({ applicationId: app.applicationId, expectedRevision: app.revision, reason: null, requestId: rid() }))).code).toMatch(/APPLICATION_FINALIZED|EXISTING_SELLER/);
    }
  });

  it('changes requested → corrected → resubmitted → approved by the reviewer only', async () => {
    await as('applicant-changes');
    const asked = await mine();
    expect(asked.feedback?.fieldIssues.map((i) => i.field)).toEqual(['addressLine1', 'legalName']);
    const fixed = await repo().save({
      applicationId: asked.applicationId,
      expectedRevision: asked.revision,
      content: { ...asked.content, addressLine1: 'Shop 12, Sample Road', legalName: 'Saffron Stitch Enterprises' },
      requestId: rid(),
    });
    expect(fixed.status).toBe('changes_requested');
    const resubmitted = await repo().submit({ applicationId: fixed.applicationId, expectedRevision: fixed.revision, requestId: rid() });
    expect(resubmitted.status).toBe('submitted');
    expect(resubmitted.history.at(-1)?.note).toBe('Resubmitted with corrections');
    backend.applicationReviewer.approve(resubmitted.applicationId, 'Approved after corrections.');
    const approved = await mine();
    expect(approved).toMatchObject({ status: 'approved', resultingStoreId: null, gstinVerification: 'unverified' });
    expect(approved.history.at(-1)).toMatchObject({ actor: 'myoon_reviewer', status: 'approved' });
  });

  it('the reviewer cannot decide an application that is not submitted', async () => {
    await as('applicant-draft');
    const draft = await mine();
    expect(() => {
      backend.applicationReviewer.approve(draft.applicationId, 'Self approval attempt');
    }).toThrow(RepositoryError);
    expect((await mine()).status).toBe('draft');
  });

  it('after a rejection a new draft may be started; after approval it may not', async () => {
    await as('applicant-rejected');
    const fresh = await repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() });
    expect(fresh.status).toBe('draft');
    expect((await mine()).applicationId).toBe(fresh.applicationId);
    await as('applicant-changes');
    const asked = await mine();
    const resubmitted = await repo().submit({ applicationId: asked.applicationId, expectedRevision: asked.revision, requestId: rid() });
    backend.applicationReviewer.approve(resubmitted.applicationId, 'Welcome.');
    expect((await failure(repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() }))).code).toBe('ALREADY_APPROVED');
  });

  it('withdraw closes a live application', async () => {
    await as('applicant');
    const app = await mine();
    const withdrawn = await repo().withdraw({ applicationId: app.applicationId, expectedRevision: app.revision, reason: 'Opening later', requestId: rid() });
    expect(withdrawn.status).toBe('withdrawn');
    expect(withdrawn.history.at(-1)?.note).toBe('Opening later');
  });
});

describe('access control', () => {
  it('an existing seller cannot open an application', async () => {
    for (const persona of ['owner-multi', 'staff-single']) {
      await as(persona);
      const error = await failure(repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() }));
      expect(error.code).toBe('EXISTING_SELLER');
    }
  });

  it("nobody can read, edit, submit or withdraw another applicant's application", async () => {
    await as('applicant-draft');
    const victim = await mine();
    for (const persona of ['newcomer', 'applicant', 'staff-single']) {
      await as(persona);
      const target = { applicationId: victim.applicationId, expectedRevision: victim.revision, requestId: rid() };
      const edit = await failure(repo().save({ ...target, content: { ...victim.content, storeName: 'Hijacked' } }));
      expect(edit.kind).toMatch(/not_found|business_rule/);
      if (persona !== 'staff-single') expect(edit.kind).toBe('not_found');
      expect((await failure(repo().submit({ ...target, requestId: rid() }))).kind).toMatch(/not_found|business_rule/);
      const withdraw = await failure(repo().withdraw({ ...target, reason: null, requestId: rid() }));
      expect(withdraw.kind).toBe(persona === 'staff-single' ? 'business_rule' : 'not_found');
      expect((await repo().get())?.applicationId).not.toBe(victim.applicationId);
    }
    await as('applicant-draft');
    expect((await mine()).content.storeName).toBe('Thread and Loom Atelier');
  });

  it('request ids are scoped to the caller', async () => {
    const requestId = rid();
    await repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId });
    await as('applicant-rejected');
    const theirs = await repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId });
    await as('newcomer');
    expect((await mine()).applicationId).not.toBe(theirs.applicationId);
  });

  it('signed-out calls are refused', async () => {
    await backend.repositories.session.signOut();
    expect((await failure(repo().get())).kind).toBe('unauthenticated');
  });
});

describe('S1B-4B-2 remediation: latest application and uniqueness (M1)', () => {
  const FIXED = new Date('2026-11-12T10:00:00.000Z');

  it('with a fixed clock, a draft created right after a withdrawal is the current application', async () => {
    backend = createFixtureBackend({ latencyMs: 0, now: () => FIXED });
    await as('newcomer');
    const first = await repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'First' }, requestId: rid() });
    const withdrawn = await repo().withdraw({ applicationId: first.applicationId, expectedRevision: first.revision, reason: null, requestId: rid() });
    expect(withdrawn.createdAt).toBe(FIXED.toISOString());
    const second = await repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Second' }, requestId: rid() });
    expect(second.createdAt).toBe(first.createdAt);
    expect((await mine()).applicationId).toBe(second.applicationId);
    expect((await backend.repositories.sellerContext.getContext()).application).toMatchObject({ status: 'draft', proposedStoreName: 'Second' });
    // A third draft is refused even though every record shares the same timestamp.
    expect((await failure(repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() }))).code).toBe('LIVE_APPLICATION_EXISTS');
    // The withdrawn record is kept, unchanged.
    expect((await failure(repo().save({ applicationId: first.applicationId, expectedRevision: withdrawn.revision, content: first.content, requestId: rid() }))).code).toBe('APPLICATION_FINALIZED');
  });

  it('concurrent first drafts from two views: exactly one is created', async () => {
    backend = createFixtureBackend({ latencyMs: 15, now: () => FIXED });
    await as('newcomer');
    const results = await Promise.allSettled([
      repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Tab A' }, requestId: rid() }),
      repo().save({ applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Tab B' }, requestId: rid() }),
    ]);
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    const refused = results.find((r) => r.status === 'rejected');
    expect(refused?.status === 'rejected' && isRepositoryError(refused.reason) ? refused.reason.code : null).toBe('LIVE_APPLICATION_EXISTS');
  });
});

describe('S1B-4B-2 remediation: in-flight idempotency (L2)', () => {
  beforeEach(async () => {
    backend = createFixtureBackend({ latencyMs: 15 });
    await as('newcomer');
  });

  it('identical concurrent saves share one result; a conflicting payload on the same id is refused at once', async () => {
    const requestId = rid();
    const input = { applicationId: null, expectedRevision: null, content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Once' }, requestId };
    const [a, b, c] = await Promise.allSettled([
      repo().save(input),
      repo().save(input),
      repo().save({ ...input, content: { ...input.content, storeName: 'Other' } }),
    ]);
    expect(a.status).toBe('fulfilled');
    expect(b.status).toBe('fulfilled');
    if (a.status === 'fulfilled' && b.status === 'fulfilled') expect(b.value).toBe(a.value);
    expect(c.status === 'rejected' && isRepositoryError(c.reason) ? c.reason.code : null).toBe('IDEMPOTENCY_KEY_REUSED');
    expect((await mine()).revision).toBe(1);
  });

  it('identical concurrent submits and withdrawals write one history entry each', async () => {
    const draft = await repo().save({ applicationId: null, expectedRevision: null, content: { ...COMPLETE }, requestId: rid() });
    const submit = { applicationId: draft.applicationId, expectedRevision: draft.revision, requestId: rid() };
    const [s1, s2] = await Promise.all([repo().submit(submit), repo().submit(submit)]);
    expect(s2).toBe(s1);
    const withdraw = { applicationId: s1.applicationId, expectedRevision: s1.revision, reason: 'Later', requestId: rid() };
    const [w1, w2] = await Promise.all([repo().withdraw(withdraw), repo().withdraw(withdraw)]);
    expect(w2).toBe(w1);
    expect((await mine()).history.map((h) => h.status)).toEqual(['draft', 'submitted', 'withdrawn']);
  });

  it('a reviewer decision during an applicant withdrawal leaves exactly one outcome', async () => {
    await as('applicant');
    const app = await mine();
    const pending = repo().withdraw({ applicationId: app.applicationId, expectedRevision: app.revision, reason: null, requestId: rid() });
    backend.applicationReviewer.approve(app.applicationId, 'Approved while the withdrawal was in flight.');
    expect((await failure(pending)).code).toBe('APPLICATION_FINALIZED');
    const after = await mine();
    expect(after.status).toBe('approved');
    expect(after.history.filter((h) => h.status === 'withdrawn' || h.status === 'approved')).toHaveLength(1);
  });

  it('request ids are scoped by operation as well as caller', async () => {
    const requestId = rid();
    const draft = await repo().save({ applicationId: null, expectedRevision: null, content: { ...COMPLETE }, requestId });
    const submitted = await repo().submit({ applicationId: draft.applicationId, expectedRevision: draft.revision, requestId });
    expect(submitted.status).toBe('submitted');
  });

  it('a call whose session changes before it runs is refused', async () => {
    const pending = repo().save({ applicationId: null, expectedRevision: null, content: EMPTY_APPLICATION_CONTENT, requestId: rid() });
    await as('applicant-rejected');
    expect((await failure(pending)).kind).toBe('unauthenticated');
  });
});

describe('S1B-4B-2 remediation: server-side content rules (H2, L1, M2)', () => {
  it('refuses a GSTIN with "not registered", a bad check digit, and an over-long address', async () => {
    const contents: ApplicationContent[] = [
      { ...EMPTY_APPLICATION_CONTENT, taxpayerType: 'unregistered', gstin: '33ABCDE1234F1Z7' },
      { ...EMPTY_APPLICATION_CONTENT, gstin: '33ABCDE1234F1Z5' },
      { ...EMPTY_APPLICATION_CONTENT, addressLine1: 'a'.repeat(200), addressLine2: 'b'.repeat(60) },
    ];
    for (const content of contents) {
      const error = await failure(repo().save({ applicationId: null, expectedRevision: null, content, requestId: rid() }));
      expect(error.code).toBe('INVALID_CONTENT');
    }
    expect(await repo().get()).toBeNull();
  });

  it('accepts "not registered" with no GSTIN, keeping the other tax answers', async () => {
    const saved = await repo().save({
      applicationId: null,
      expectedRevision: null,
      content: { ...EMPTY_APPLICATION_CONTENT, legalName: 'Fixture Newcomer Boutique', businessType: 'sole_proprietorship', taxpayerType: 'unregistered', gstin: '' },
      requestId: rid(),
    });
    expect(saved.content).toMatchObject({ taxpayerType: 'unregistered', gstin: '', legalName: 'Fixture Newcomer Boutique', businessType: 'sole_proprietorship' });
    expect(saved.gstinVerification).toBe('unverified');
  });
});
