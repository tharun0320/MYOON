/**
 * Fixture implementation of SellerTeamRepository (Stage S1B-4B-1).
 *
 * Models proposed Proposal 025 RPCs and Proposal 011 `store_staff` constraints:
 * - Server-derived caller identity (`persona`), membership lookup & role checks
 * - Opaque `not_found` (`P0002`) for foreign/unknown stores
 * - Owner-only mutations on non-suspended stores (`42501 unauthorised` for manager/staff, `STORE_SUSPENDED` on suspended stores)
 * - Read-only team view for manager (and owner on suspended stores); `staff` denied (`team.view = false`)
 * - Self-promotion/self-demotion prevention, owner demotion/removal protection, and ownership-transfer refusal
 * - Hashed invitation tokens (`sha256Hex`), 7-day expiry, single-use, store & email binding, duplicate pending prevention
 * - Request ID + canonical payload-fingerprint (including `expectedRevision`) idempotency with in-flight deduplication & CAS `teamRevision` checks
 * - Audit log entries for all sensitive team actions
 */
import {
  AcceptTeamInvitationResultSchema,
  CreateTeamInvitationResultSchema,
  DEFAULT_INVITATION_TTL_DAYS,
  InvitationIdSchema,
  InviteableTeamRoleSchema,
  RepositoryError,
  RequestIdSchema,
  SellerTeamSnapshotSchema,
  StoreIdSchema,
  TeamInvitationRevokeResultSchema,
  TeamInviteEmailSchema,
  TeamInviteTokenSchema,
  TeamMemberIdSchema,
  TeamMemberSchema,
  TeamMemberUpdateResultSchema,
  normalizeTeamEmail,
  roleHasCapabilityHint,
  sha256Hex,
  type AcceptTeamInvitationResult,
  type CreateTeamInvitationResult,
  type SellerMembership,
  type SellerTeamSnapshot,
  type StoreId,
  type StoreStaffRole,
  type StoreStatus,
  type TeamInvitation,
  type TeamInvitationRevokeResult,
  type TeamMember,
  type TeamMemberUpdateResult,
} from '@myoon/contracts';
import type { z } from 'zod';
import type {
  AcceptTeamInvitationParams,
  InviteTeamMemberParams,
  RemoveTeamMemberParams,
  RevokeTeamInvitationParams,
  SellerTeamRepository,
  SetTeamMemberRoleParams,
} from '../features/team/domain/team-repository';
import { FIXTURE_STORES, type FixturePersona, type FixtureStore } from './data';
import {
  createInitialTeamSeeds,
  type StoreTeamState,
  type TeamAuditRecord,
  type TeamInvitationRecord,
  type TeamMemberRecord,
} from './team-seed';

export interface TeamAccess {
  getPersona(): FixturePersona | null;
  simulate(): Promise<'ready' | 'empty' | 'error' | 'slow'>;
  now?: () => Date;
  getStoreStatus?: (storeId: StoreId) => StoreStatus | undefined;
  setStoreStatus?: (storeId: StoreId, status: StoreStatus) => void;
}

interface IdempotentExecution {
  fingerprint: string;
  result: unknown;
}

interface InFlightExecution {
  fingerprint: string;
  promise: Promise<unknown>;
}

export interface LiveMembershipSummary {
  storeId: string;
  role: StoreStaffRole;
  isActive: boolean;
  joinedAt: string;
}

/** External/platform actions used by tests to simulate concurrent sessions and auth state changes. */
export interface FixtureTeamActors {
  bumpRevision(storeId: StoreId): number;
  setStoreStatus(storeId: StoreId, status: StoreStatus): void;
  externalSetMemberRole(storeId: StoreId, memberId: string, role: StoreStaffRole): number;
  externalRemoveMember(storeId: StoreId, memberId: string): number;
  seedCoOwnerForTest(
    storeId: StoreId,
    input: { userId: string; displayName: string; email: string },
  ): string;
}

export interface FixtureTeamBackend {
  readonly repository: SellerTeamRepository;
  getMembershipsForUser(userId: string): LiveMembershipSummary[];
  readonly actors: FixtureTeamActors;
}

const ROLE_ORDER: Readonly<Record<StoreStaffRole, number>> = {
  owner: 0,
  manager: 1,
  staff: 2,
};

function makeDeterministicUuid(prefixHex: string, sequence: number): string {
  const seqHex = sequence.toString(16).padStart(12, '0');
  return `00000000-0000-4000-${prefixHex}-${seqHex}`;
}

function generateSyntheticToken(sequence: number): string {
  const rawUuid = typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
    ? crypto.randomUUID().replace(/-/g, '')
    : `${sequence.toString(16).padStart(8, '0')}a1b2c3d4e5f6a7b8c9d0e1f2`;
  // Avoid random long digit runs (>=10 digits) so bundle/PII scanners never see a synthetic mobile-like token.
  const safeBody = rawUuid.replace(/\d{6,}/g, (digits) => `${digits.slice(0, 4)}x${digits.slice(4)}`);
  return `myoon_inv_${String(sequence)}_${safeBody}`;
}

function effectiveInvitationStatus(record: TeamInvitationRecord, nowMs: number): TeamInvitationRecord['status'] {
  if (record.status === 'pending' && Date.parse(record.expiresAt) <= nowMs) {
    return 'expired';
  }
  return record.status;
}

function toMemberContract(record: TeamMemberRecord): TeamMember {
  return TeamMemberSchema.parse({
    memberId: record.memberId,
    userId: record.userId,
    storeId: record.storeId,
    displayName: record.displayName,
    email: record.email,
    role: record.role,
    isActive: record.isActive,
    joinedAt: record.joinedAt,
    updatedAt: record.updatedAt,
  });
}

function toInvitationContract(record: TeamInvitationRecord, nowMs: number): TeamInvitation {
  return {
    invitationId: InvitationIdSchema.parse(record.invitationId),
    storeId: StoreIdSchema.parse(record.storeId),
    email: TeamInviteEmailSchema.parse(record.email),
    role: InviteableTeamRoleSchema.parse(record.role),
    status: effectiveInvitationStatus(record, nowMs),
    invitedByUserId: record.invitedByUserId as TeamInvitation['invitedByUserId'],
    invitedByName: record.invitedByName,
    createdAt: record.createdAt,
    expiresAt: record.expiresAt,
    acceptedAt: record.acceptedAt,
    revokedAt: record.revokedAt,
    revokedByName: record.revokedByName,
  };
}

function conflict(message: string, code: string): RepositoryError {
  return new RepositoryError('conflict', message, { code, sqlState: '40001', retryable: false });
}

function businessRule(message: string, code: string, sqlState = '55000'): RepositoryError {
  return new RepositoryError('business_rule', message, { code, sqlState });
}

function unauthorised(message: string, code = 'UNAUTHORISED'): RepositoryError {
  return new RepositoryError('unauthorised', message, { sqlState: '42501', code });
}

function invalid(message: string): RepositoryError {
  return new RepositoryError('invalid', message, { sqlState: '22023' });
}

export function createFixtureTeamBackend(access: TeamAccess): FixtureTeamBackend {
  const clock = access.now ?? (() => new Date());
  const storeTeams = createInitialTeamSeeds(clock());
  const localStoreStatusOverrides = new Map<StoreId, StoreStatus>();
  const executedMutations = new Map<string, IdempotentExecution>();
  const inFlightMutations = new Map<string, InFlightExecution>();
  let sequence = 100;

  function nextSeq(): number {
    sequence += 1;
    return sequence;
  }

  function effectiveStoreStatus(fixtureStore: FixtureStore): StoreStatus {
    const storeId = fixtureStore.id as StoreId;
    return access.getStoreStatus?.(storeId) ?? localStoreStatusOverrides.get(storeId) ?? fixtureStore.status;
  }

  function requirePersona(): FixturePersona {
    const persona = access.getPersona();
    if (persona === null) {
      throw new RepositoryError('unauthenticated', 'Signed out. Sign in to manage store teams.');
    }
    return persona;
  }

  function requireStoreMeta(storeId: string): { fixtureStore: FixtureStore; state: StoreTeamState; storeStatus: StoreStatus } {
    const parsedStore = StoreIdSchema.safeParse(storeId);
    if (!parsedStore.success) {
      throw new RepositoryError('not_found', 'Store not found.', { sqlState: 'P0002' });
    }
    const fixtureStore = FIXTURE_STORES.find((s) => s.id === parsedStore.data);
    const state = storeTeams.get(parsedStore.data);
    if (fixtureStore === undefined || state === undefined) {
      throw new RepositoryError('not_found', 'Store not found.', { sqlState: 'P0002' });
    }
    return { fixtureStore, state, storeStatus: effectiveStoreStatus(fixtureStore) };
  }

  function requireActiveMembership(storeId: string, persona: FixturePersona) {
    const { fixtureStore, state, storeStatus } = requireStoreMeta(storeId);
    const callerMember = state.members.find((m) => m.userId === persona.userId && m.isActive);
    if (callerMember === undefined) {
      // Foreign or deactivated user must see opaque not-found (P0002), never forbidden.
      throw new RepositoryError('not_found', 'Store not found.', { sqlState: 'P0002' });
    }
    return { fixtureStore, state, storeStatus, callerMember };
  }

  function requireOwnerCanManage(storeId: string, persona: FixturePersona) {
    const { fixtureStore, state, storeStatus, callerMember } = requireActiveMembership(storeId, persona);
    if (storeStatus === 'suspended') {
      throw businessRule('Store is suspended. Team modifications are disabled.', 'STORE_SUSPENDED', '42501');
    }
    if (!roleHasCapabilityHint(callerMember.role, 'team.manage', storeStatus)) {
      throw unauthorised('Only the store owner can manage team roles and invitations.', 'OWNER_ONLY');
    }
    return { fixtureStore, state, storeStatus, callerMember };
  }

  function requireRequestId(requestId: string): void {
    if (!RequestIdSchema.safeParse(requestId).success) {
      throw invalid('Request id must be a valid UUID.');
    }
  }

  async function runIdempotent<T>(
    userId: string,
    operation: string,
    requestId: string,
    fingerprint: string,
    schema: z.ZodType<T>,
    work: () => Promise<T>,
  ): Promise<T> {
    const key = `${userId}:${operation}:${requestId}`;
    const completed = executedMutations.get(key);
    if (completed !== undefined) {
      if (completed.fingerprint !== fingerprint) {
        throw new RepositoryError('conflict', 'This request id was already used for a different team change.', {
          code: 'IDEMPOTENCY_KEY_REUSED',
          retryable: false,
        });
      }
      return schema.parse(completed.result);
    }

    const inFlight = inFlightMutations.get(key);
    if (inFlight !== undefined) {
      if (inFlight.fingerprint !== fingerprint) {
        throw new RepositoryError('conflict', 'This request id was already used for a different team change.', {
          code: 'IDEMPOTENCY_KEY_REUSED',
          retryable: false,
        });
      }
      const resolved = await inFlight.promise;
      return schema.parse(resolved);
    }

    const promise = (async () => {
      try {
        const result = await work();
        const parsed = schema.parse(result);
        executedMutations.set(key, { fingerprint, result: parsed });
        return parsed;
      } finally {
        inFlightMutations.delete(key);
      }
    })();

    inFlightMutations.set(key, { fingerprint, promise });
    return schema.parse(await promise);
  }

  function assertTeamRevision(state: StoreTeamState, expectedRevision: number): void {
    if (state.revision !== expectedRevision) {
      throw conflict(
        `Team settings changed elsewhere (current revision v${String(state.revision)}). Review the updated team and retry.`,
        'REVISION_MISMATCH',
      );
    }
  }

  function appendAudit(
    state: StoreTeamState,
    entry: Omit<TeamAuditRecord, 'auditId' | 'storeId' | 'createdAt'>,
    nowIso: string,
  ): void {
    const audit: TeamAuditRecord = {
      auditId: makeDeterministicUuid('9a00', nextSeq()),
      storeId: state.storeId,
      createdAt: nowIso,
      ...entry,
    };
    state.auditLog.unshift(audit);
  }

  function reconcileExpired(state: StoreTeamState, nowMs: number): void {
    for (const inv of state.invitations) {
      if (inv.status === 'pending' && Date.parse(inv.expiresAt) <= nowMs) {
        inv.status = 'expired';
      }
    }
  }

  function getMembershipsForUser(userId: string): LiveMembershipSummary[] {
    const out: LiveMembershipSummary[] = [];
    for (const state of storeTeams.values()) {
      const member = state.members.find((m) => m.userId === userId && m.isActive);
      if (member !== undefined) {
        out.push({
          storeId: state.storeId,
          role: member.role,
          isActive: true,
          joinedAt: member.joinedAt,
        });
      }
    }
    return out;
  }

  const actors: FixtureTeamActors = {
    bumpRevision(storeId: StoreId): number {
      const { state } = requireStoreMeta(storeId);
      state.revision += 1;
      appendAudit(
        state,
        {
          action: 'team.role_changed',
          actorUserId: '00000000-0000-4000-8000-00000000f001',
          actorName: 'Concurrent Session',
          targetEmail: null,
          targetName: null,
          previousRole: null,
          nextRole: null,
          summary: `External team update advanced revision to v${String(state.revision)}.`,
        },
        clock().toISOString(),
      );
      return state.revision;
    },
    setStoreStatus(storeId: StoreId, status: StoreStatus): void {
      requireStoreMeta(storeId);
      if (access.setStoreStatus !== undefined) {
        access.setStoreStatus(storeId, status);
      } else {
        localStoreStatusOverrides.set(storeId, status);
      }
    },
    externalSetMemberRole(storeId: StoreId, memberId: string, role: StoreStaffRole): number {
      const { state } = requireStoreMeta(storeId);
      const member = state.members.find((m) => m.memberId === memberId && m.isActive);
      if (member === undefined) {
        throw new RepositoryError('not_found', 'Team member not found.');
      }
      const previousRole = member.role;
      const nowIso = clock().toISOString();
      member.role = role;
      member.updatedAt = nowIso;
      state.revision += 1;
      appendAudit(
        state,
        {
          action: 'team.role_changed',
          actorUserId: '00000000-0000-4000-8000-00000000f001',
          actorName: 'Concurrent Owner',
          targetEmail: member.email,
          targetName: member.displayName,
          previousRole,
          nextRole: role,
          summary: `Concurrent update changed ${member.displayName} role to ${role}.`,
        },
        nowIso,
      );
      return state.revision;
    },
    externalRemoveMember(storeId: StoreId, memberId: string): number {
      const { state } = requireStoreMeta(storeId);
      const member = state.members.find((m) => m.memberId === memberId && m.isActive);
      if (member === undefined) {
        throw new RepositoryError('not_found', 'Team member not found.');
      }
      const nowIso = clock().toISOString();
      const previousRole = member.role;
      member.isActive = false;
      member.updatedAt = nowIso;
      state.revision += 1;
      appendAudit(
        state,
        {
          action: 'team.member_removed',
          actorUserId: '00000000-0000-4000-8000-00000000f001',
          actorName: 'Concurrent Owner',
          targetEmail: member.email,
          targetName: member.displayName,
          previousRole,
          nextRole: null,
          summary: `Concurrent update revoked ${member.displayName} access.`,
        },
        nowIso,
      );
      return state.revision;
    },
    seedCoOwnerForTest(
      storeId: StoreId,
      input: { userId: string; displayName: string; email: string },
    ): string {
      const { state } = requireStoreMeta(storeId);
      const nowIso = clock().toISOString();
      const memberId = makeDeterministicUuid('9d00', nextSeq());
      state.members.push({
        memberId,
        userId: input.userId,
        storeId,
        displayName: input.displayName,
        email: normalizeTeamEmail(input.email),
        role: 'owner',
        isActive: true,
        joinedAt: nowIso,
        updatedAt: nowIso,
      });
      state.revision += 1;
      return memberId;
    },
  };

  const repository: SellerTeamRepository = {
    async getTeam(storeId: StoreId): Promise<SellerTeamSnapshot> {
      const scenario = await access.simulate();
      const persona = requirePersona();
      const { fixtureStore, state, storeStatus, callerMember } = requireActiveMembership(storeId, persona);

      if (!roleHasCapabilityHint(callerMember.role, 'team.view', storeStatus)) {
        throw unauthorised('Your role cannot open team management.');
      }

      if (scenario === 'empty') {
        return SellerTeamSnapshotSchema.parse({
          storeId: state.storeId,
          storeName: fixtureStore.name,
          storeStatus,
          teamRevision: state.revision,
          canManageTeam: roleHasCapabilityHint(callerMember.role, 'team.manage', storeStatus),
          members: [],
          invitations: [],
          auditLog: [],
        });
      }

      const nowMs = clock().getTime();
      const activeMembers = state.members
        .filter((m) => m.isActive)
        .sort((a, b) => ROLE_ORDER[a.role] - ROLE_ORDER[b.role] || a.displayName.localeCompare(b.displayName))
        .map(toMemberContract);

      const invitations = [...state.invitations]
        .sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt))
        .map((inv) => toInvitationContract(inv, nowMs));

      const auditLog = [...state.auditLog].sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));

      return SellerTeamSnapshotSchema.parse({
        storeId: state.storeId,
        storeName: fixtureStore.name,
        storeStatus,
        teamRevision: state.revision,
        canManageTeam: roleHasCapabilityHint(callerMember.role, 'team.manage', storeStatus),
        members: activeMembers,
        invitations,
        auditLog,
      });
    },

    async inviteMember(params: InviteTeamMemberParams): Promise<CreateTeamInvitationResult> {
      const persona = requirePersona();
      requireRequestId(params.requestId);

      const normalizedEmail = normalizeTeamEmail(params.email);
      const fingerprint = `${params.storeId}|${normalizedEmail}|${params.role}|rev:${String(params.expectedRevision)}`;

      return runIdempotent(
        persona.userId,
        'invite',
        params.requestId,
        fingerprint,
        CreateTeamInvitationResultSchema,
        async () => {
          await access.simulate();
          const currentPersona = requirePersona();
          const { state, callerMember } = requireOwnerCanManage(params.storeId, currentPersona);

          if ((params.role as string) === 'owner') {
            throw businessRule(
              'Inviting a store owner is disabled. Production ownership transfer is not supported in this stage.',
              'OWNERSHIP_TRANSFER_UNSUPPORTED',
            );
          }

          const parsedRole = InviteableTeamRoleSchema.safeParse(params.role);
          if (!parsedRole.success) {
            throw invalid('Select a permitted team role (Manager or Staff).');
          }

          const parsedEmail = TeamInviteEmailSchema.safeParse(params.email);
          if (!parsedEmail.success) {
            throw invalid(parsedEmail.error.issues[0]?.message ?? 'Enter a valid email address.');
          }

          assertTeamRevision(state, params.expectedRevision);

          const nowDate = clock();
          const nowMs = nowDate.getTime();
          const nowIso = nowDate.toISOString();
          reconcileExpired(state, nowMs);

          const activeExisting = state.members.find((m) => m.isActive && m.email === parsedEmail.data);
          if (activeExisting !== undefined) {
            throw new RepositoryError('conflict', `${parsedEmail.data} is already an active member of this store.`, {
              code: 'ALREADY_MEMBER',
              sqlState: '23505',
              retryable: false,
            });
          }

          const duplicatePending = state.invitations.find(
            (inv) => inv.email === parsedEmail.data && effectiveInvitationStatus(inv, nowMs) === 'pending',
          );
          if (duplicatePending !== undefined) {
            throw new RepositoryError(
              'conflict',
              `A pending invitation already exists for ${parsedEmail.data}. Revoke the existing invite first.`,
              {
                code: 'DUPLICATE_PENDING_INVITE',
                sqlState: '23505',
                retryable: false,
              },
            );
          }

          const seq = nextSeq();
          const rawToken = generateSyntheticToken(seq);
          const tokenHash = sha256Hex(rawToken);
          const expiresAt = new Date(nowMs + DEFAULT_INVITATION_TTL_DAYS * 86_400_000).toISOString();
          const invRecord: TeamInvitationRecord = {
            invitationId: makeDeterministicUuid('9b00', seq),
            storeId: state.storeId,
            email: parsedEmail.data,
            role: parsedRole.data,
            status: 'pending',
            tokenHash,
            invitedByUserId: callerMember.userId,
            invitedByName: callerMember.displayName,
            createdAt: nowIso,
            expiresAt,
            acceptedAt: null,
            revokedAt: null,
            revokedByName: null,
          };
          state.invitations.unshift(invRecord);
          state.revision += 1;

          const roleWord = parsedRole.data === 'manager' ? 'Manager' : 'Staff';
          appendAudit(
            state,
            {
              action: 'team.invite_created',
              actorUserId: callerMember.userId,
              actorName: callerMember.displayName,
              targetEmail: parsedEmail.data,
              targetName: null,
              previousRole: null,
              nextRole: parsedRole.data,
              summary: `Invited ${parsedEmail.data} as ${roleWord}.`,
            },
            nowIso,
          );

          return CreateTeamInvitationResultSchema.parse({
            invitation: toInvitationContract(invRecord, nowMs),
            teamRevision: state.revision,
            syntheticOneTimeToken: rawToken,
            syntheticInvitePath: `/accept-invite#storeId=${encodeURIComponent(state.storeId)}&token=${encodeURIComponent(rawToken)}`,
          });
        },
      );
    },

    async revokeInvitation(params: RevokeTeamInvitationParams): Promise<TeamInvitationRevokeResult> {
      const persona = requirePersona();
      requireRequestId(params.requestId);

      if (!InvitationIdSchema.safeParse(params.invitationId).success) {
        throw invalid('Invitation id must be a valid UUID.');
      }

      const fingerprint = `${params.storeId}|${params.invitationId}|rev:${String(params.expectedRevision)}`;

      return runIdempotent(
        persona.userId,
        'revoke_invite',
        params.requestId,
        fingerprint,
        TeamInvitationRevokeResultSchema,
        async () => {
          await access.simulate();
          const currentPersona = requirePersona();
          const { state, callerMember } = requireOwnerCanManage(params.storeId, currentPersona);

          assertTeamRevision(state, params.expectedRevision);

          const inv = state.invitations.find((item) => item.invitationId === params.invitationId);
          if (inv === undefined) {
            throw new RepositoryError('not_found', 'Invitation not found.');
          }

          const nowDate = clock();
          const nowMs = nowDate.getTime();
          const nowIso = nowDate.toISOString();
          reconcileExpired(state, nowMs);

          if (inv.status === 'expired') {
            throw businessRule('This invitation has already expired and cannot be revoked.', 'INVITE_EXPIRED');
          }
          if (inv.status === 'accepted') {
            throw businessRule('Accepted invitations cannot be revoked. Remove the member instead.', 'INVITE_ALREADY_ACCEPTED');
          }
          if (inv.status === 'revoked') {
            throw businessRule('This invitation was already revoked.', 'INVITE_REVOKED');
          }

          inv.status = 'revoked';
          inv.revokedAt = nowIso;
          inv.revokedByName = callerMember.displayName;
          state.revision += 1;

          const roleWord = inv.role === 'manager' ? 'Manager' : 'Staff';
          appendAudit(
            state,
            {
              action: 'team.invite_revoked',
              actorUserId: callerMember.userId,
              actorName: callerMember.displayName,
              targetEmail: inv.email,
              targetName: null,
              previousRole: inv.role,
              nextRole: null,
              summary: `Revoked pending ${roleWord} invitation for ${inv.email}.`,
            },
            nowIso,
          );

          return TeamInvitationRevokeResultSchema.parse({
            invitation: toInvitationContract(inv, nowMs),
            teamRevision: state.revision,
          });
        },
      );
    },

    async acceptInvitation(params: AcceptTeamInvitationParams): Promise<AcceptTeamInvitationResult> {
      const persona = requirePersona();
      requireRequestId(params.requestId);

      // Validate formats WITHOUT looking up or leaking store metadata (M3).
      const parsedStore = StoreIdSchema.safeParse(params.storeId);
      const parsedToken = TeamInviteTokenSchema.safeParse(params.token);
      if (!parsedStore.success || !parsedToken.success) {
        throw new RepositoryError(
          'not_found',
          'Invitation could not be verified. Check the invitation link or request a new invitation.',
          { code: 'INVALID_INVITE_TOKEN', sqlState: 'P0002' },
        );
      }

      const tokenHash = sha256Hex(parsedToken.data);
      const fingerprint = `${parsedStore.data}|${tokenHash}`;

      return runIdempotent(
        persona.userId,
        'accept_invite',
        params.requestId,
        fingerprint,
        AcceptTeamInvitationResultSchema,
        async () => {
          await access.simulate();
          const currentPersona = requirePersona();
          const callerEmail = normalizeTeamEmail(currentPersona.displayLabel);

          // Search across all stores by token hash before consulting store metadata so nonexistent vs real stores are indistinguishable.
          let matchedInvite: TeamInvitationRecord | null = null;
          for (const candidateStore of storeTeams.values()) {
            const found = candidateStore.invitations.find((item) => item.tokenHash === tokenHash);
            if (found !== undefined) {
              matchedInvite = found;
              break;
            }
          }

          if (matchedInvite === null) {
            throw new RepositoryError(
              'not_found',
              'Invitation could not be verified. Check the invitation link or request a new invitation.',
              { code: 'INVALID_INVITE_TOKEN', sqlState: 'P0002' },
            );
          }

          // Verify caller email BEFORE leaking cross-store binding, store suspension, or lifecycle status,
          // and never include `matchedInvite.email` in errors (M3).
          if (callerEmail !== matchedInvite.email) {
            throw unauthorised(
              'This invitation cannot be accepted with the currently signed-in account.',
              'INVITE_EMAIL_MISMATCH',
            );
          }

          if (matchedInvite.storeId !== parsedStore.data) {
            throw businessRule(
              'This invitation belongs to another store and cannot be accepted here.',
              'CROSS_STORE_INVITE',
            );
          }

          const { fixtureStore, state, storeStatus } = requireStoreMeta(parsedStore.data);
          if (storeStatus === 'suspended') {
            throw businessRule('Store is suspended. New invitations cannot be accepted.', 'STORE_SUSPENDED', '42501');
          }

          const nowDate = clock();
          const nowMs = nowDate.getTime();
          const nowIso = nowDate.toISOString();
          reconcileExpired(state, nowMs);

          if (matchedInvite.status === 'revoked') {
            throw businessRule('This invitation has been revoked and can no longer be accepted.', 'INVITE_REVOKED');
          }
          if (matchedInvite.status === 'accepted') {
            throw businessRule('This invitation has already been used.', 'INVITE_ALREADY_ACCEPTED');
          }
          if (matchedInvite.status === 'expired') {
            throw businessRule('This invitation has expired. Ask the store owner for a new invitation.', 'INVITE_EXPIRED');
          }
          if ((matchedInvite.role as string) === 'owner') {
            throw businessRule('Invitations cannot grant owner privileges.', 'OWNERSHIP_TRANSFER_UNSUPPORTED');
          }

          const existingMember = state.members.find((m) => m.userId === currentPersona.userId);
          if (existingMember !== undefined && existingMember.isActive) {
            throw conflict('You are already an active member of this store.', 'ALREADY_MEMBER');
          }

          matchedInvite.status = 'accepted';
          matchedInvite.acceptedAt = nowIso;

          let activeRecord: TeamMemberRecord;
          if (existingMember !== undefined) {
            existingMember.role = matchedInvite.role;
            existingMember.isActive = true;
            existingMember.joinedAt = nowIso;
            existingMember.updatedAt = nowIso;
            existingMember.displayName = currentPersona.displayName;
            existingMember.email = callerEmail;
            activeRecord = existingMember;
          } else {
            activeRecord = {
              memberId: makeDeterministicUuid('9c00', nextSeq()),
              userId: currentPersona.userId,
              storeId: state.storeId,
              displayName: currentPersona.displayName,
              email: callerEmail,
              role: matchedInvite.role,
              isActive: true,
              joinedAt: nowIso,
              updatedAt: nowIso,
            };
            state.members.push(activeRecord);
          }

          state.revision += 1;
          const roleWord = matchedInvite.role === 'manager' ? 'Manager' : 'Staff';
          appendAudit(
            state,
            {
              action: 'team.invite_accepted',
              actorUserId: currentPersona.userId,
              actorName: currentPersona.displayName,
              targetEmail: callerEmail,
              targetName: currentPersona.displayName,
              previousRole: null,
              nextRole: matchedInvite.role,
              summary: `${currentPersona.displayName} accepted ${roleWord} invitation.`,
            },
            nowIso,
          );

          const membership: SellerMembership = {
            storeId: state.storeId,
            storeName: fixtureStore.name,
            storeStatus,
            role: activeRecord.role,
            isActive: true,
            joinedAt: activeRecord.joinedAt,
          };

          return AcceptTeamInvitationResultSchema.parse({
            membership,
            invitation: toInvitationContract(matchedInvite, nowMs),
            teamRevision: state.revision,
          });
        },
      );
    },

    async setMemberRole(params: SetTeamMemberRoleParams): Promise<TeamMemberUpdateResult> {
      const persona = requirePersona();
      requireRequestId(params.requestId);

      if (!TeamMemberIdSchema.safeParse(params.memberId).success) {
        throw invalid('Member id must be a valid UUID.');
      }

      const fingerprint = `${params.storeId}|${params.memberId}|${params.role}|rev:${String(params.expectedRevision)}`;

      return runIdempotent(
        persona.userId,
        'set_role',
        params.requestId,
        fingerprint,
        TeamMemberUpdateResultSchema,
        async () => {
          await access.simulate();
          const currentPersona = requirePersona();
          const { state, callerMember } = requireOwnerCanManage(params.storeId, currentPersona);

          if ((params.role as string) === 'owner') {
            throw businessRule(
              'Promoting a team member to owner is disabled. Production ownership transfer is not implemented yet.',
              'OWNERSHIP_TRANSFER_UNSUPPORTED',
            );
          }

          const parsedRole = InviteableTeamRoleSchema.safeParse(params.role);
          if (!parsedRole.success) {
            throw invalid('Select a permitted team role (Manager or Staff).');
          }

          assertTeamRevision(state, params.expectedRevision);

          const targetMember = state.members.find((m) => m.memberId === params.memberId && m.isActive);
          if (targetMember === undefined) {
            throw new RepositoryError('not_found', 'Team member not found.');
          }

          if (targetMember.userId === callerMember.userId) {
            throw businessRule('You cannot change your own role.', 'SELF_ROLE_CHANGE_FORBIDDEN');
          }

          if (targetMember.role === 'owner') {
            throw businessRule('Active store owner roles cannot be changed until ownership transfer is supported.', 'LAST_OWNER_PROTECTED');
          }

          if (targetMember.role === parsedRole.data) {
            throw invalid(`${targetMember.displayName} already has the ${parsedRole.data} role.`);
          }

          const nowIso = clock().toISOString();
          const previousRole = targetMember.role;
          targetMember.role = parsedRole.data;
          targetMember.updatedAt = nowIso;
          state.revision += 1;

          const prevLabel = previousRole === 'manager' ? 'Manager' : 'Staff';
          const nextLabel = parsedRole.data === 'manager' ? 'Manager' : 'Staff';
          appendAudit(
            state,
            {
              action: 'team.role_changed',
              actorUserId: callerMember.userId,
              actorName: callerMember.displayName,
              targetEmail: targetMember.email,
              targetName: targetMember.displayName,
              previousRole,
              nextRole: parsedRole.data,
              summary: `Changed ${targetMember.displayName} role from ${prevLabel} to ${nextLabel}.`,
            },
            nowIso,
          );

          return TeamMemberUpdateResultSchema.parse({
            member: toMemberContract(targetMember),
            teamRevision: state.revision,
          });
        },
      );
    },

    async removeMember(params: RemoveTeamMemberParams): Promise<TeamMemberUpdateResult> {
      const persona = requirePersona();
      requireRequestId(params.requestId);

      if (!TeamMemberIdSchema.safeParse(params.memberId).success) {
        throw invalid('Member id must be a valid UUID.');
      }

      const fingerprint = `${params.storeId}|${params.memberId}|rev:${String(params.expectedRevision)}`;

      return runIdempotent(
        persona.userId,
        'remove_member',
        params.requestId,
        fingerprint,
        TeamMemberUpdateResultSchema,
        async () => {
          await access.simulate();
          const currentPersona = requirePersona();
          const { state, callerMember } = requireOwnerCanManage(params.storeId, currentPersona);

          assertTeamRevision(state, params.expectedRevision);

          const targetMember = state.members.find((m) => m.memberId === params.memberId);
          if (targetMember === undefined) {
            throw new RepositoryError('not_found', 'Team member not found.');
          }
          if (!targetMember.isActive) {
            throw businessRule('This team member has already been removed.', 'MEMBER_ALREADY_REMOVED');
          }

          // Until ownership transfer is formally supported, no active owner may be removed (even if multiple exist).
          if (targetMember.role === 'owner') {
            throw businessRule('Active store owners cannot be removed from the store.', 'LAST_OWNER_PROTECTED');
          }
          if (targetMember.userId === callerMember.userId) {
            throw businessRule('You cannot remove your own access from this store.', 'SELF_REMOVAL_FORBIDDEN');
          }

          const nowIso = clock().toISOString();
          const previousRole = targetMember.role;
          targetMember.isActive = false;
          targetMember.updatedAt = nowIso;
          state.revision += 1;

          appendAudit(
            state,
            {
              action: 'team.member_removed',
              actorUserId: callerMember.userId,
              actorName: callerMember.displayName,
              targetEmail: targetMember.email,
              targetName: targetMember.displayName,
              previousRole,
              nextRole: null,
              summary: `Revoked ${targetMember.displayName} (${targetMember.email}) access.`,
            },
            nowIso,
          );

          return TeamMemberUpdateResultSchema.parse({
            member: toMemberContract(targetMember),
            teamRevision: state.revision,
          });
        },
      );
    },
  };

  return { repository, getMembershipsForUser, actors };
}
