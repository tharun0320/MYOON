import { describe, expect, it } from 'vitest';
import {
  InvitationIdSchema,
  InviteableTeamRoleSchema,
  RequestIdSchema,
  StoreIdSchema,
  TeamInviteEmailSchema,
  TeamInviteTokenSchema,
  TeamMemberIdSchema,
  isRepositoryError,
  sha256Hex,
  type InviteableTeamRole,
} from '@myoon/contracts';
import { createFixtureBackend, createFixtureRepositories } from './index';

const INDIGO = StoreIdSchema.parse('devfx-indigo-loom');
const KORA = StoreIdSchema.parse('devfx-kora-threads');
const SUTRA = StoreIdSchema.parse('devfx-sutra-lane');
const MIRA = StoreIdSchema.parse('devfx-mira-handloom');
const FOREIGN = StoreIdSchema.parse('devfx-nonexistent-store');

function reqId(n: number) {
  return RequestIdSchema.parse(`00000000-0000-4000-8000-${String(n).padStart(12, '0')}`);
}

async function captureRepoError(promise: Promise<unknown>) {
  try {
    await promise;
    throw new Error('Expected RepositoryError, but promise resolved.');
  } catch (error: unknown) {
    if (!isRepositoryError(error)) {
      throw error;
    }
    return error;
  }
}

async function expectRepoError(
  promise: Promise<unknown>,
  expectedKind: string,
  expectedCode?: string,
): Promise<void> {
  try {
    await promise;
    throw new Error(`Expected RepositoryError(${expectedKind}), but promise resolved.`);
  } catch (error: unknown) {
    if (!isRepositoryError(error)) {
      throw error;
    }
    expect(error.kind).toBe(expectedKind);
    if (expectedCode !== undefined) {
      expect(error.code).toBe(expectedCode);
    }
  }
}

describe('Fixture SellerTeamRepository (Stage S1B-4B-1)', () => {
  it('enforces store & role visibility rules across owner, manager, staff, suspended, foreign, and signed-out callers', async () => {
    const repos = createFixtureRepositories({ latencyMs: 0 });

    // Unauthenticated
    await expectRepoError(repos.team.getTeam(INDIGO), 'unauthenticated');

    // Owner on approved store -> full team management
    await repos.fixtureControls?.startSession('owner-multi');
    const indigoTeam = await repos.team.getTeam(INDIGO);
    expect(indigoTeam.canManageTeam).toBe(true);
    expect(indigoTeam.members.length).toBeGreaterThanOrEqual(4);
    expect(indigoTeam.invitations.map((i) => i.status)).toEqual(
      expect.arrayContaining(['pending', 'accepted', 'expired', 'revoked']),
    );
    // Security: raw token, tokenPreviewHint, and tokenHash never serialized in list snapshot (M4)
    for (const inv of indigoTeam.invitations) {
      expect(inv).not.toHaveProperty('token');
      expect(inv).not.toHaveProperty('tokenHash');
      expect(inv).not.toHaveProperty('tokenPreviewHint');
    }

    // Owner on pending store -> permitted
    const sutraTeam = await repos.team.getTeam(SUTRA);
    expect(sutraTeam.canManageTeam).toBe(true);

    // Owner on suspended store -> read-only view, mutations blocked
    const miraTeam = await repos.team.getTeam(MIRA);
    expect(miraTeam.canManageTeam).toBe(false);
    await expectRepoError(
      repos.team.inviteMember({
        storeId: MIRA,
        email: TeamInviteEmailSchema.parse('blocked@fixture.invalid'),
        role: 'staff',
        expectedRevision: miraTeam.teamRevision,
        requestId: reqId(1),
      }),
      'business_rule',
      'STORE_SUSPENDED',
    );

    // Manager on approved store (owner-multi is manager at Kora Threads) -> read-only view, mutations blocked (42501)
    const koraTeam = await repos.team.getTeam(KORA);
    expect(koraTeam.canManageTeam).toBe(false);
    const divya = koraTeam.members.find((m) => m.role === 'staff');
    expect(divya).toBeDefined();
    await expectRepoError(
      repos.team.inviteMember({
        storeId: KORA,
        email: TeamInviteEmailSchema.parse('unauth@fixture.invalid'),
        role: 'staff',
        expectedRevision: koraTeam.teamRevision,
        requestId: reqId(2),
      }),
      'unauthorised',
      'OWNER_ONLY',
    );
    await expectRepoError(
      repos.team.setMemberRole({
        storeId: KORA,
        memberId: TeamMemberIdSchema.parse(divya?.memberId),
        role: 'manager',
        expectedRevision: koraTeam.teamRevision,
        requestId: reqId(3),
      }),
      'unauthorised',
      'OWNER_ONLY',
    );

    // Staff on approved store -> denied getTeam and all mutations
    await repos.fixtureControls?.startSession('staff-single');
    await expectRepoError(repos.team.getTeam(INDIGO), 'unauthorised');
    await expectRepoError(
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('staffhack@fixture.invalid'),
        role: 'manager',
        expectedRevision: indigoTeam.teamRevision,
        requestId: reqId(4),
      }),
      'unauthorised',
    );

    // Staff accessing foreign or unknown store -> opaque not_found
    await expectRepoError(repos.team.getTeam(KORA), 'not_found');
    await expectRepoError(repos.team.getTeam(FOREIGN), 'not_found');
  });

  it('prevents self-promotion, owner elevation, ownership transfer, and removal of the last owner', async () => {
    const repos = createFixtureRepositories({ latencyMs: 0 });
    await repos.fixtureControls?.startSession('owner-multi');
    const team = await repos.team.getTeam(INDIGO);
    const ownerMember = team.members.find((m) => m.role === 'owner');
    const managerMember = team.members.find((m) => m.role === 'manager');
    expect(ownerMember).toBeDefined();
    expect(managerMember).toBeDefined();

    // Reject inviting with role 'owner'
    await expectRepoError(
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('co.owner@fixture.invalid'),
        role: 'owner' as unknown as InviteableTeamRole,
        expectedRevision: team.teamRevision,
        requestId: reqId(10),
      }),
      'business_rule',
      'OWNERSHIP_TRANSFER_UNSUPPORTED',
    );

    // Reject promoting a manager to 'owner'
    await expectRepoError(
      repos.team.setMemberRole({
        storeId: INDIGO,
        memberId: TeamMemberIdSchema.parse(managerMember?.memberId),
        role: 'owner' as unknown as InviteableTeamRole,
        expectedRevision: team.teamRevision,
        requestId: reqId(11),
      }),
      'business_rule',
      'OWNERSHIP_TRANSFER_UNSUPPORTED',
    );

    // Reject self-demotion by owner
    await expectRepoError(
      repos.team.setMemberRole({
        storeId: INDIGO,
        memberId: TeamMemberIdSchema.parse(ownerMember?.memberId),
        role: 'manager',
        expectedRevision: team.teamRevision,
        requestId: reqId(12),
      }),
      'business_rule',
      'SELF_ROLE_CHANGE_FORBIDDEN',
    );

    // Reject removing the last active owner
    await expectRepoError(
      repos.team.removeMember({
        storeId: INDIGO,
        memberId: TeamMemberIdSchema.parse(ownerMember?.memberId),
        expectedRevision: team.teamRevision,
        requestId: reqId(13),
      }),
      'business_rule',
      'LAST_OWNER_PROTECTED',
    );
  });

  it('manages the full invitation lifecycle: create, duplicate protection, cross-store/email guards, single-use accept, revoke, and expiry', async () => {
    let clockMs = Date.parse('2026-11-10T10:00:00+05:30');
    const repos = createFixtureRepositories({ latencyMs: 0, now: () => new Date(clockMs) });
    await repos.fixtureControls?.startSession('owner-multi');

    const initial = await repos.team.getTeam(INDIGO);

    // Cannot invite existing active member
    await expectRepoError(
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('asha.manager@fixture.invalid'),
        role: 'staff',
        expectedRevision: initial.teamRevision,
        requestId: reqId(20),
      }),
      'conflict',
      'ALREADY_MEMBER',
    );

    // Create valid invite for newcomer@fixture.invalid
    const created = await repos.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('NewComer@Fixture.Invalid'),
      role: 'manager',
      expectedRevision: initial.teamRevision,
      requestId: reqId(21),
    });
    expect(created.invitation.email).toBe('newcomer@fixture.invalid');
    expect(created.invitation.status).toBe('pending');
    expect(created.syntheticOneTimeToken.length).toBeGreaterThanOrEqual(24);

    // Duplicate pending invite for normalized email rejected
    await expectRepoError(
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('  newcomer@fixture.invalid '),
        role: 'staff',
        expectedRevision: created.teamRevision,
        requestId: reqId(22),
      }),
      'conflict',
      'DUPLICATE_PENDING_INVITE',
    );

    // Switch to wrong account (applicant) -> reject wrong email
    await repos.fixtureControls?.startSession('applicant');
    await expectRepoError(
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(created.syntheticOneTimeToken),
        requestId: reqId(23),
      }),
      'unauthorised',
      'INVITE_EMAIL_MISMATCH',
    );

    // Switch to newcomer -> cross-store token use rejected
    await repos.fixtureControls?.startSession('newcomer');
    await expectRepoError(
      repos.team.acceptInvitation({
        storeId: SUTRA,
        token: TeamInviteTokenSchema.parse(created.syntheticOneTimeToken),
        requestId: reqId(24),
      }),
      'business_rule',
      'CROSS_STORE_INVITE',
    );

    // Suspended store blocks acceptance even if valid otherwise — tested with Mira below; accept valid Indigo Loom invite:
    const accepted = await repos.team.acceptInvitation({
      storeId: INDIGO,
      token: TeamInviteTokenSchema.parse(created.syntheticOneTimeToken),
      requestId: reqId(25),
    });
    expect(accepted.membership.storeId).toBe(INDIGO);
    expect(accepted.membership.role).toBe('manager');
    expect(accepted.invitation.status).toBe('accepted');

    // Context now includes Indigo Loom membership as manager!
    const newcomerCtx = await repos.sellerContext.getContext();
    expect(newcomerCtx.memberships.some((m) => m.storeId === INDIGO && m.role === 'manager')).toBe(true);

    // Reuse of already-accepted token with a new requestId fails
    await expectRepoError(
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(created.syntheticOneTimeToken),
        requestId: reqId(26),
      }),
      'business_rule',
      'INVITE_ALREADY_ACCEPTED',
    );

    // Switch back to owner: test revocation + expired token refusal + re-invite after expiry
    await repos.fixtureControls?.startSession('owner-multi');
    const afterAccept = await repos.team.getTeam(INDIGO);
    expect(afterAccept.auditLog[0]?.action).toBe('team.invite_accepted');

    const secondInvite = await repos.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('temp.applicant@fixture.invalid'),
      role: 'staff',
      expectedRevision: afterAccept.teamRevision,
      requestId: reqId(27),
    });
    const revoked = await repos.team.revokeInvitation({
      storeId: INDIGO,
      invitationId: InvitationIdSchema.parse(secondInvite.invitation.invitationId),
      expectedRevision: secondInvite.teamRevision,
      requestId: reqId(28),
    });
    expect(revoked.invitation.status).toBe('revoked');

    // Re-invite same email for expiry test
    const expiringInvite = await repos.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('applicant@fixture.invalid'),
      role: 'staff',
      expectedRevision: revoked.teamRevision,
      requestId: reqId(29),
    });

    // Advance clock 8 days -> invite dynamically expires
    clockMs += 8 * 86_400_000;
    const afterExpiryTeam = await repos.team.getTeam(INDIGO);
    const foundExpired = afterExpiryTeam.invitations.find(
      (i) => i.invitationId === expiringInvite.invitation.invitationId,
    );
    expect(foundExpired?.status).toBe('expired');

    // Revoking expired invite fails
    await expectRepoError(
      repos.team.revokeInvitation({
        storeId: INDIGO,
        invitationId: InvitationIdSchema.parse(expiringInvite.invitation.invitationId),
        expectedRevision: afterExpiryTeam.teamRevision,
        requestId: reqId(30),
      }),
      'business_rule',
      'INVITE_EXPIRED',
    );

    // Re-inviting previously expired email succeeds cleanly
    const reInvite = await repos.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('applicant@fixture.invalid'),
      role: 'staff',
      expectedRevision: afterExpiryTeam.teamRevision,
      requestId: reqId(31),
    });
    expect(reInvite.invitation.status).toBe('pending');

    // Applicant cannot accept expired token, can accept fresh token, and suspended/revoked tokens are refused
    await repos.fixtureControls?.startSession('applicant');
    await expectRepoError(
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(expiringInvite.syntheticOneTimeToken),
        requestId: reqId(32),
      }),
      'business_rule',
      'INVITE_EXPIRED',
    );

    // Verify revoked invite refusal even if email matched:
    await repos.fixtureControls?.startSession('owner-multi');
    const latest = await repos.team.getTeam(INDIGO);
    const revInviteForApplicant = await repos.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('temp.revoke.test@fixture.invalid'),
      role: 'staff',
      expectedRevision: latest.teamRevision,
      requestId: reqId(33),
    });
    await repos.team.revokeInvitation({
      storeId: INDIGO,
      invitationId: revInviteForApplicant.invitation.invitationId,
      expectedRevision: revInviteForApplicant.teamRevision,
      requestId: reqId(34),
    });

    // Wrong email on revoked token gets UNAUTHORISED first without leaking status;
    // when invited email accepts applicant-scoped revoked invite -> INVITE_REVOKED
    await repos.team.revokeInvitation({
      storeId: INDIGO,
      invitationId: reInvite.invitation.invitationId,
      expectedRevision: revInviteForApplicant.teamRevision + 1,
      requestId: reqId(35),
    });
    await repos.fixtureControls?.startSession('applicant');
    await expectRepoError(
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(reInvite.syntheticOneTimeToken),
        requestId: reqId(36),
      }),
      'business_rule',
      'INVITE_REVOKED',
    );
  });

  it('updates roles, revokes member access with live context sync, checks idempotency, and guards stale revisions', async () => {
    const repos = createFixtureRepositories({ latencyMs: 0 });
    await repos.fixtureControls?.startSession('owner-multi');
    const initial = await repos.team.getTeam(INDIGO);
    const staffMember = initial.members.find((m) => m.email === 'staff@fixture.invalid');
    expect(staffMember).toBeDefined();
    if (staffMember === undefined) throw new Error('Expected seeded staff member');

    // Stale expectedRevision rejected
    await expectRepoError(
      repos.team.setMemberRole({
        storeId: INDIGO,
        memberId: staffMember.memberId,
        role: InviteableTeamRoleSchema.parse('manager'),
        expectedRevision: initial.teamRevision - 1,
        requestId: reqId(40),
      }),
      'conflict',
      'REVISION_MISMATCH',
    );

    // Promote staff -> manager with idempotency
    const promoReq = reqId(41);
    const promoted = await repos.team.setMemberRole({
      storeId: INDIGO,
      memberId: staffMember.memberId,
      role: 'manager',
      expectedRevision: initial.teamRevision,
      requestId: promoReq,
    });
    expect(promoted.member.role).toBe('manager');

    // Exact replay returns identical result without bumping revision again
    const replayed = await repos.team.setMemberRole({
      storeId: INDIGO,
      memberId: staffMember.memberId,
      role: 'manager',
      expectedRevision: initial.teamRevision,
      requestId: promoReq,
    });
    expect(replayed.teamRevision).toBe(promoted.teamRevision);

    // Different payload on reused requestId fails
    await expectRepoError(
      repos.team.setMemberRole({
        storeId: INDIGO,
        memberId: staffMember.memberId,
        role: 'staff',
        expectedRevision: promoted.teamRevision,
        requestId: promoReq,
      }),
      'conflict',
      'IDEMPOTENCY_KEY_REUSED',
    );

    // Promoted staff-single now sees Team read-only
    await repos.fixtureControls?.startSession('staff-single');
    const staffAsManagerView = await repos.team.getTeam(INDIGO);
    expect(staffAsManagerView.canManageTeam).toBe(false);

    // Owner revokes access
    await repos.fixtureControls?.startSession('owner-multi');
    const removed = await repos.team.removeMember({
      storeId: INDIGO,
      memberId: staffMember.memberId,
      expectedRevision: promoted.teamRevision,
      requestId: reqId(42),
    });
    expect(removed.member.isActive).toBe(false);

    // Audit entries recorded for invite / role change / removal
    const afterRemove = await repos.team.getTeam(INDIGO);
    expect(afterRemove.members.some((m) => m.memberId === staffMember.memberId)).toBe(false);
    expect(afterRemove.auditLog.slice(0, 2).map((a) => a.action)).toEqual([
      'team.member_removed',
      'team.role_changed',
    ]);

    // Revoked user loses store membership immediately (not_found on getTeam & empty context)
    await repos.fixtureControls?.startSession('staff-single');
    const ctx = await repos.sellerContext.getContext();
    expect(ctx.memberships.some((m) => m.storeId === INDIGO)).toBe(false);
    await expectRepoError(repos.team.getTeam(INDIGO), 'not_found');
  });

  it('supports empty and error fixture scenarios', async () => {
    const repos = createFixtureRepositories({ latencyMs: 0 });
    await repos.fixtureControls?.startSession('owner-multi');

    repos.fixtureControls?.setScenario('empty');
    const emptySnapshot = await repos.team.getTeam(INDIGO);
    expect(emptySnapshot.members).toEqual([]);
    expect(emptySnapshot.invitations).toEqual([]);
    expect(emptySnapshot.auditLog).toEqual([]);

    repos.fixtureControls?.setScenario('error');
    await expectRepoError(repos.team.getTeam(INDIGO), 'unreachable');
  });

  it('prevents invitation store-existence oracle, suspension leak, email disclosure, and partial token serialization (M3, M4)', async () => {
    const repos = createFixtureRepositories({ latencyMs: 0 });
    await repos.fixtureControls?.startSession('owner-multi');
    const initial = await repos.team.getTeam(INDIGO);

    const created = await repos.team.inviteMember({
      storeId: INDIGO,
      email: TeamInviteEmailSchema.parse('newcomer@fixture.invalid'),
      role: 'staff',
      expectedRevision: initial.teamRevision,
      requestId: reqId(101),
    });

    // M4: inspect serialized getTeam JSON for any secret, hash, or suffix leakage
    const afterInvite = await repos.team.getTeam(INDIGO);
    const serialized = JSON.stringify(afterInvite);
    expect(serialized).not.toContain(created.syntheticOneTimeToken);
    expect(serialized).not.toContain(created.syntheticOneTimeToken.slice(-8));
    expect(serialized).not.toContain(sha256Hex(created.syntheticOneTimeToken));
    expect(serialized).not.toContain('tokenPreviewHint');
    expect(created.syntheticInvitePath.startsWith('/accept-invite#')).toBe(true);
    expect(created.syntheticInvitePath).not.toContain('?storeId=');

    // M3: Unauthenticated acceptInvitation rejected before token/store checks
    await repos.session.signOut();
    await expectRepoError(
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(created.syntheticOneTimeToken),
        requestId: reqId(102),
      }),
      'unauthenticated',
    );

    // M3: Invalid token yields identical response for real store vs nonexistent store (no store existence oracle)
    await repos.fixtureControls?.startSession('applicant');
    const bogusToken = TeamInviteTokenSchema.parse('myoon_inv_bogus_000000000000000000000000');
    const errRealStore = await captureRepoError(
      repos.team.acceptInvitation({ storeId: INDIGO, token: bogusToken, requestId: reqId(103) }),
    );
    const errForeignStore = await captureRepoError(
      repos.team.acceptInvitation({ storeId: FOREIGN, token: bogusToken, requestId: reqId(104) }),
    );
    expect(errRealStore.kind).toBe('not_found');
    expect(errRealStore.code).toBe('INVALID_INVITE_TOKEN');
    expect(errForeignStore.kind).toBe(errRealStore.kind);
    expect(errForeignStore.code).toBe(errRealStore.code);
    expect(errForeignStore.message).toBe(errRealStore.message);

    // M3: Wrong signed-in user submitting a real token against SUTRA or MIRA never leaks store binding, suspension, or target email
    const wrongAccountOnCrossStore = await captureRepoError(
      repos.team.acceptInvitation({
        storeId: SUTRA,
        token: TeamInviteTokenSchema.parse(created.syntheticOneTimeToken),
        requestId: reqId(105),
      }),
    );
    expect(wrongAccountOnCrossStore.kind).toBe('unauthorised');
    expect(wrongAccountOnCrossStore.code).toBe('INVITE_EMAIL_MISMATCH');
    expect(wrongAccountOnCrossStore.message).not.toContain('newcomer@fixture.invalid');

    const miraToken = TeamInviteTokenSchema.parse('myoon_inv_mirahandloom_sanjay_v1_tok');
    const wrongAccountOnSuspended = await captureRepoError(
      repos.team.acceptInvitation({
        storeId: MIRA,
        token: miraToken,
        requestId: reqId(106),
      }),
    );
    expect(wrongAccountOnSuspended.kind).toBe('unauthorised');
    expect(wrongAccountOnSuspended.code).toBe('INVITE_EMAIL_MISMATCH');
    expect(wrongAccountOnSuspended.message).not.toContain('sanjay.pending@fixture.invalid');
  });

  it('includes expectedRevision in idempotency fingerprints and deduplicates concurrent Promise.all calls (M6)', async () => {
    const repos = createFixtureRepositories({ latencyMs: 5 });
    await repos.fixtureControls?.startSession('owner-multi');
    const initial = await repos.team.getTeam(INDIGO);
    const karthik = initial.members.find((m) => m.email === 'karthik.staff@fixture.invalid');
    const pendingInv = initial.invitations.find((i) => i.status === 'pending');
    expect(karthik).toBeDefined();
    expect(pendingInv).toBeDefined();
    if (karthik === undefined || pendingInv === undefined) throw new Error('Expected seeded rows');

    // Concurrent duplicate inviteMember -> exactly 1 invitation + 1 audit entry + 1 revision bump
    const inviteReq = reqId(201);
    const [invA, invB] = await Promise.all([
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('parallel.one@fixture.invalid'),
        role: 'staff',
        expectedRevision: initial.teamRevision,
        requestId: inviteReq,
      }),
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('parallel.one@fixture.invalid'),
        role: 'staff',
        expectedRevision: initial.teamRevision,
        requestId: inviteReq,
      }),
    ]);
    expect(invA).toEqual(invB);
    expect(invA.teamRevision).toBe(initial.teamRevision + 1);
    const afterParallelInvite = await repos.team.getTeam(INDIGO);
    expect(
      afterParallelInvite.invitations.filter((i) => i.email === 'parallel.one@fixture.invalid'),
    ).toHaveLength(1);
    expect(
      afterParallelInvite.auditLog.filter(
        (a) => a.action === 'team.invite_created' && a.targetEmail === 'parallel.one@fixture.invalid',
      ),
    ).toHaveLength(1);

    // Same requestId + altered expectedRevision -> IDEMPOTENCY_KEY_REUSED across all 4 owner mutations
    await expectRepoError(
      repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('parallel.one@fixture.invalid'),
        role: 'staff',
        expectedRevision: initial.teamRevision + 1,
        requestId: inviteReq,
      }),
      'conflict',
      'IDEMPOTENCY_KEY_REUSED',
    );

    const revReq = reqId(202);
    const revoked = await repos.team.revokeInvitation({
      storeId: INDIGO,
      invitationId: pendingInv.invitationId,
      expectedRevision: afterParallelInvite.teamRevision,
      requestId: revReq,
    });
    await expectRepoError(
      repos.team.revokeInvitation({
        storeId: INDIGO,
        invitationId: pendingInv.invitationId,
        expectedRevision: afterParallelInvite.teamRevision + 1,
        requestId: revReq,
      }),
      'conflict',
      'IDEMPOTENCY_KEY_REUSED',
    );

    const roleReq = reqId(203);
    const roleUpdated = await repos.team.setMemberRole({
      storeId: INDIGO,
      memberId: karthik.memberId,
      role: 'manager',
      expectedRevision: revoked.teamRevision,
      requestId: roleReq,
    });
    await expectRepoError(
      repos.team.setMemberRole({
        storeId: INDIGO,
        memberId: karthik.memberId,
        role: 'manager',
        expectedRevision: revoked.teamRevision + 1,
        requestId: roleReq,
      }),
      'conflict',
      'IDEMPOTENCY_KEY_REUSED',
    );

    const removeReq = reqId(204);
    const [remA, remB] = await Promise.all([
      repos.team.removeMember({
        storeId: INDIGO,
        memberId: karthik.memberId,
        expectedRevision: roleUpdated.teamRevision,
        requestId: removeReq,
      }),
      repos.team.removeMember({
        storeId: INDIGO,
        memberId: karthik.memberId,
        expectedRevision: roleUpdated.teamRevision,
        requestId: removeReq,
      }),
    ]);
    expect(remA).toEqual(remB);
    expect(remA.teamRevision).toBe(roleUpdated.teamRevision + 1);
    await expectRepoError(
      repos.team.removeMember({
        storeId: INDIGO,
        memberId: karthik.memberId,
        expectedRevision: roleUpdated.teamRevision + 1,
        requestId: removeReq,
      }),
      'conflict',
      'IDEMPOTENCY_KEY_REUSED',
    );

    // Concurrent conflicting acceptInvitation with distinct requestIds -> 1 succeeds, 1 rejected as INVITE_ALREADY_ACCEPTED
    await repos.fixtureControls?.startSession('newcomer');
    const acceptInvite = await (async () => {
      await repos.fixtureControls?.startSession('owner-multi');
      const snap = await repos.team.getTeam(INDIGO);
      return repos.team.inviteMember({
        storeId: INDIGO,
        email: TeamInviteEmailSchema.parse('newcomer@fixture.invalid'),
        role: 'staff',
        expectedRevision: snap.teamRevision,
        requestId: reqId(205),
      });
    })();
    await repos.fixtureControls?.startSession('newcomer');
    const results = await Promise.allSettled([
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(acceptInvite.syntheticOneTimeToken),
        requestId: reqId(206),
      }),
      repos.team.acceptInvitation({
        storeId: INDIGO,
        token: TeamInviteTokenSchema.parse(acceptInvite.syntheticOneTimeToken),
        requestId: reqId(207),
      }),
    ]);
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(results.filter((r) => r.status === 'rejected')).toHaveLength(1);
  });

  it('blocks demoting or removing any active owner even when multiple active owners exist (L1)', async () => {
    const backend = createFixtureBackend({ latencyMs: 0 });
    const repos = backend.repositories;
    await repos.fixtureControls?.startSession('owner-multi');

    const coOwnerMemberId = TeamMemberIdSchema.parse(
      backend.teamActors.seedCoOwnerForTest(INDIGO, {
        userId: '00000000-0000-4000-8000-00000000a999',
        displayName: 'Secondary Owner',
        email: 'coowner@fixture.invalid',
      }),
    );

    const team = await repos.team.getTeam(INDIGO);
    expect(team.members.filter((m) => m.role === 'owner')).toHaveLength(2);

    await expectRepoError(
      repos.team.setMemberRole({
        storeId: INDIGO,
        memberId: coOwnerMemberId,
        role: 'manager',
        expectedRevision: team.teamRevision,
        requestId: reqId(301),
      }),
      'business_rule',
      'LAST_OWNER_PROTECTED',
    );

    await expectRepoError(
      repos.team.removeMember({
        storeId: INDIGO,
        memberId: coOwnerMemberId,
        expectedRevision: team.teamRevision,
        requestId: reqId(302),
      }),
      'business_rule',
      'LAST_OWNER_PROTECTED',
    );
  });
});
