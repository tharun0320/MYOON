/**
 * SYNTHETIC TEAM FIXTURE SEED — development only (Stage S1B-4B-1).
 *
 * Every user email ends in `.invalid` and UUIDs are synthetic fixture identifiers.
 * Raw invitation tokens are hashed immediately via `sha256Hex` before storage in
 * memory; `seller_staff_list` / `getTeam` never exposes `tokenHash` or raw tokens.
 */
import {
  DEFAULT_INVITATION_TTL_DAYS,
  sha256Hex,
  type InviteableTeamRole,
  type StoreId,
  type StoreStaffRole,
  type TeamAuditAction,
  type TeamInvitationStatus,
} from '@myoon/contracts';
import { FIXTURE_PERSONAS, FIXTURE_STORES } from './data';

export interface TeamMemberRecord {
  memberId: string;
  userId: string;
  storeId: string;
  displayName: string;
  email: string;
  role: StoreStaffRole;
  isActive: boolean;
  joinedAt: string;
  updatedAt: string;
}

export interface TeamInvitationRecord {
  invitationId: string;
  storeId: string;
  email: string;
  role: InviteableTeamRole;
  status: TeamInvitationStatus;
  /** Server-side digest of the opaque invitation token (raw token is NEVER stored). */
  tokenHash: string;
  invitedByUserId: string;
  invitedByName: string;
  createdAt: string;
  expiresAt: string;
  acceptedAt: string | null;
  revokedAt: string | null;
  revokedByName: string | null;
}

export interface TeamAuditRecord {
  auditId: string;
  storeId: string;
  action: TeamAuditAction;
  actorUserId: string;
  actorName: string;
  targetEmail: string | null;
  targetName: string | null;
  previousRole: StoreStaffRole | null;
  nextRole: StoreStaffRole | null;
  summary: string;
  createdAt: string;
}

export interface StoreTeamState {
  storeId: StoreId;
  revision: number;
  members: TeamMemberRecord[];
  invitations: TeamInvitationRecord[];
  auditLog: TeamAuditRecord[];
}

function daysOffsetIso(now: Date, daysDelta: number): string {
  return new Date(now.getTime() + daysDelta * 86_400_000).toISOString();
}

const PERSONA_BY_ID = new Map(FIXTURE_PERSONAS.map((p) => [p.userId, p]));

export function createInitialTeamSeeds(now: Date): Map<string, StoreTeamState> {
  const states = new Map<string, StoreTeamState>();

  for (const fixtureStore of FIXTURE_STORES) {
    const members: TeamMemberRecord[] = [];
    let memberSeq = 1;
    for (const persona of FIXTURE_PERSONAS) {
      const m = persona.memberships.find((item) => item.storeId === fixtureStore.id);
      if (m === undefined) continue;
      const joinedAt = daysOffsetIso(now, -m.joinedDaysAgo);
      members.push({
        memberId: `00000000-0000-4000-8000-0000000${fixtureStore.id.slice(-3).replace(/[^0-9a-f]/gi, 'a').padStart(3, '0')}${String(memberSeq).padStart(2, '0')}`.slice(0, 36).replace(/^(.{24}).*$/, (_, p) => `${p}000000000000`.slice(0, 36)),
        userId: persona.userId,
        storeId: fixtureStore.id,
        displayName: persona.displayName,
        email: persona.displayLabel.toLowerCase(),
        role: m.role,
        isActive: true,
        joinedAt,
        updatedAt: joinedAt,
      });
      memberSeq += 1;
    }

    states.set(fixtureStore.id, {
      storeId: fixtureStore.id as StoreId,
      revision: 1,
      members,
      invitations: [],
      auditLog: [],
    });
  }

  // Normalize deterministic UUIDs and enrich each store with realistic teammates, invites (all 4 states), & audit trail.
  const owner = PERSONA_BY_ID.get('00000000-0000-4000-8000-00000000f001');
  const staff = PERSONA_BY_ID.get('00000000-0000-4000-8000-00000000f002');
  if (owner === undefined || staff === undefined) {
    throw new Error('Missing seeded owner or staff persona');
  }

  const indigo = states.get('devfx-indigo-loom');
  if (indigo !== undefined) {
    indigo.revision = 4;
    indigo.members = [
      {
        memberId: '00000000-0000-4000-8000-00000000e101',
        userId: owner.userId,
        storeId: 'devfx-indigo-loom',
        displayName: owner.displayName,
        email: owner.displayLabel.toLowerCase(),
        role: 'owner',
        isActive: true,
        joinedAt: daysOffsetIso(now, -210),
        updatedAt: daysOffsetIso(now, -210),
      },
      {
        memberId: '00000000-0000-4000-8000-00000000e102',
        userId: '00000000-0000-4000-8000-00000000a101',
        storeId: 'devfx-indigo-loom',
        displayName: 'Asha Nair',
        email: 'asha.manager@fixture.invalid',
        role: 'manager',
        isActive: true,
        joinedAt: daysOffsetIso(now, -90),
        updatedAt: daysOffsetIso(now, -90),
      },
      {
        memberId: '00000000-0000-4000-8000-00000000e103',
        userId: staff.userId,
        storeId: 'devfx-indigo-loom',
        displayName: staff.displayName,
        email: staff.displayLabel.toLowerCase(),
        role: 'staff',
        isActive: true,
        joinedAt: daysOffsetIso(now, -30),
        updatedAt: daysOffsetIso(now, -30),
      },
      {
        memberId: '00000000-0000-4000-8000-00000000e104',
        userId: '00000000-0000-4000-8000-00000000a102',
        storeId: 'devfx-indigo-loom',
        displayName: 'Karthik Menon',
        email: 'karthik.staff@fixture.invalid',
        role: 'staff',
        isActive: true,
        joinedAt: daysOffsetIso(now, -14),
        updatedAt: daysOffsetIso(now, -14),
      },
    ];

    const pendingToken = 'myoon_inv_indigoloom_meera_v1_token';
    const acceptedToken = 'myoon_inv_indigoloom_asha_v1_accepted';
    const expiredToken = 'myoon_inv_indigoloom_old_v1_expired';
    const revokedToken = 'myoon_inv_indigoloom_revoked_v1_cancelled';

    indigo.invitations = [
      {
        invitationId: '00000000-0000-4000-8000-00000000b101',
        storeId: 'devfx-indigo-loom',
        email: 'meera.stylist@fixture.invalid',
        role: 'staff',
        status: 'pending',
        tokenHash: sha256Hex(pendingToken),
        invitedByUserId: owner.userId,
        invitedByName: owner.displayName,
        createdAt: daysOffsetIso(now, -1),
        expiresAt: daysOffsetIso(now, DEFAULT_INVITATION_TTL_DAYS - 1),
        acceptedAt: null,
        revokedAt: null,
        revokedByName: null,
      },
      {
        invitationId: '00000000-0000-4000-8000-00000000b102',
        storeId: 'devfx-indigo-loom',
        email: 'asha.manager@fixture.invalid',
        role: 'manager',
        status: 'accepted',
        tokenHash: sha256Hex(acceptedToken),
        invitedByUserId: owner.userId,
        invitedByName: owner.displayName,
        createdAt: daysOffsetIso(now, -92),
        expiresAt: daysOffsetIso(now, -85),
        acceptedAt: daysOffsetIso(now, -90),
        revokedAt: null,
        revokedByName: null,
      },
      {
        invitationId: '00000000-0000-4000-8000-00000000b103',
        storeId: 'devfx-indigo-loom',
        email: 'former.candidate@fixture.invalid',
        role: 'staff',
        status: 'pending',
        tokenHash: sha256Hex(expiredToken),
        invitedByUserId: owner.userId,
        invitedByName: owner.displayName,
        createdAt: daysOffsetIso(now, -10),
        expiresAt: daysOffsetIso(now, -3),
        acceptedAt: null,
        revokedAt: null,
        revokedByName: null,
      },
      {
        invitationId: '00000000-0000-4000-8000-00000000b104',
        storeId: 'devfx-indigo-loom',
        email: 'cancelled.invite@fixture.invalid',
        role: 'manager',
        status: 'revoked',
        tokenHash: sha256Hex(revokedToken),
        invitedByUserId: owner.userId,
        invitedByName: owner.displayName,
        createdAt: daysOffsetIso(now, -4),
        expiresAt: daysOffsetIso(now, 3),
        acceptedAt: null,
        revokedAt: daysOffsetIso(now, -2),
        revokedByName: owner.displayName,
      },
    ];

    indigo.auditLog = [
      {
        auditId: '00000000-0000-4000-8000-00000000c103',
        storeId: 'devfx-indigo-loom',
        action: 'team.invite_created',
        actorUserId: owner.userId,
        actorName: owner.displayName,
        targetEmail: 'meera.stylist@fixture.invalid',
        targetName: null,
        previousRole: null,
        nextRole: 'staff',
        summary: 'Invited meera.stylist@fixture.invalid as Staff.',
        createdAt: daysOffsetIso(now, -1),
      },
      {
        auditId: '00000000-0000-4000-8000-00000000c102',
        storeId: 'devfx-indigo-loom',
        action: 'team.invite_revoked',
        actorUserId: owner.userId,
        actorName: owner.displayName,
        targetEmail: 'cancelled.invite@fixture.invalid',
        targetName: null,
        previousRole: 'manager',
        nextRole: null,
        summary: 'Revoked pending Manager invitation for cancelled.invite@fixture.invalid.',
        createdAt: daysOffsetIso(now, -2),
      },
      {
        auditId: '00000000-0000-4000-8000-00000000c101',
        storeId: 'devfx-indigo-loom',
        action: 'team.invite_accepted',
        actorUserId: '00000000-0000-4000-8000-00000000a101',
        actorName: 'Asha Nair',
        targetEmail: 'asha.manager@fixture.invalid',
        targetName: 'Asha Nair',
        previousRole: null,
        nextRole: 'manager',
        summary: 'Asha Nair accepted Manager invitation.',
        createdAt: daysOffsetIso(now, -90),
      },
    ];
  }

  const kora = states.get('devfx-kora-threads');
  if (kora !== undefined) {
    kora.revision = 2;
    const priyaUserId = '00000000-0000-4000-8000-00000000a201';
    kora.members = [
      {
        memberId: '00000000-0000-4000-8000-00000000e201',
        userId: priyaUserId,
        storeId: 'devfx-kora-threads',
        displayName: 'Priya Subramanian',
        email: 'priya.owner@fixture.invalid',
        role: 'owner',
        isActive: true,
        joinedAt: daysOffsetIso(now, -300),
        updatedAt: daysOffsetIso(now, -300),
      },
      {
        memberId: '00000000-0000-4000-8000-00000000e202',
        userId: owner.userId,
        storeId: 'devfx-kora-threads',
        displayName: owner.displayName,
        email: owner.displayLabel.toLowerCase(),
        role: 'manager',
        isActive: true,
        joinedAt: daysOffsetIso(now, -95),
        updatedAt: daysOffsetIso(now, -95),
      },
      {
        memberId: '00000000-0000-4000-8000-00000000e203',
        userId: '00000000-0000-4000-8000-00000000a202',
        storeId: 'devfx-kora-threads',
        displayName: 'Divya Iyer',
        email: 'divya.staff@fixture.invalid',
        role: 'staff',
        isActive: true,
        joinedAt: daysOffsetIso(now, -45),
        updatedAt: daysOffsetIso(now, -45),
      },
    ];
    const koraPendingToken = 'myoon_inv_korathreads_arjun_v1_tok';
    kora.invitations = [
      {
        invitationId: '00000000-0000-4000-8000-00000000b201',
        storeId: 'devfx-kora-threads',
        email: 'arjun.associate@fixture.invalid',
        role: 'staff',
        status: 'pending',
        tokenHash: sha256Hex(koraPendingToken),
        invitedByUserId: priyaUserId,
        invitedByName: 'Priya Subramanian',
        createdAt: daysOffsetIso(now, -2),
        expiresAt: daysOffsetIso(now, 5),
        acceptedAt: null,
        revokedAt: null,
        revokedByName: null,
      },
    ];
    kora.auditLog = [
      {
        auditId: '00000000-0000-4000-8000-00000000c201',
        storeId: 'devfx-kora-threads',
        action: 'team.invite_created',
        actorUserId: priyaUserId,
        actorName: 'Priya Subramanian',
        targetEmail: 'arjun.associate@fixture.invalid',
        targetName: null,
        previousRole: null,
        nextRole: 'staff',
        summary: 'Invited arjun.associate@fixture.invalid as Staff.',
        createdAt: daysOffsetIso(now, -2),
      },
    ];
  }

  const sutra = states.get('devfx-sutra-lane');
  if (sutra !== undefined) {
    sutra.revision = 1;
    sutra.members = [
      {
        memberId: '00000000-0000-4000-8000-00000000e301',
        userId: owner.userId,
        storeId: 'devfx-sutra-lane',
        displayName: owner.displayName,
        email: owner.displayLabel.toLowerCase(),
        role: 'owner',
        isActive: true,
        joinedAt: daysOffsetIso(now, -4),
        updatedAt: daysOffsetIso(now, -4),
      },
    ];
    sutra.invitations = [];
    sutra.auditLog = [];
  }

  const mira = states.get('devfx-mira-handloom');
  if (mira !== undefined) {
    mira.revision = 3;
    mira.members = [
      {
        memberId: '00000000-0000-4000-8000-00000000e401',
        userId: owner.userId,
        storeId: 'devfx-mira-handloom',
        displayName: owner.displayName,
        email: owner.displayLabel.toLowerCase(),
        role: 'owner',
        isActive: true,
        joinedAt: daysOffsetIso(now, -400),
        updatedAt: daysOffsetIso(now, -400),
      },
      {
        memberId: '00000000-0000-4000-8000-00000000e402',
        userId: '00000000-0000-4000-8000-00000000a401',
        storeId: 'devfx-mira-handloom',
        displayName: 'Lakshmi Devi',
        email: 'lakshmi.manager@fixture.invalid',
        role: 'manager',
        isActive: true,
        joinedAt: daysOffsetIso(now, -180),
        updatedAt: daysOffsetIso(now, -180),
      },
    ];
    const miraPendingToken = 'myoon_inv_mirahandloom_sanjay_v1_tok';
    mira.invitations = [
      {
        invitationId: '00000000-0000-4000-8000-00000000b401',
        storeId: 'devfx-mira-handloom',
        email: 'sanjay.pending@fixture.invalid',
        role: 'staff',
        status: 'pending',
        tokenHash: sha256Hex(miraPendingToken),
        invitedByUserId: owner.userId,
        invitedByName: owner.displayName,
        createdAt: daysOffsetIso(now, -3),
        expiresAt: daysOffsetIso(now, 4),
        acceptedAt: null,
        revokedAt: null,
        revokedByName: null,
      },
    ];
    mira.auditLog = [
      {
        auditId: '00000000-0000-4000-8000-00000000c401',
        storeId: 'devfx-mira-handloom',
        action: 'team.invite_created',
        actorUserId: owner.userId,
        actorName: owner.displayName,
        targetEmail: 'sanjay.pending@fixture.invalid',
        targetName: null,
        previousRole: null,
        nextRole: 'staff',
        summary: 'Invited sanjay.pending@fixture.invalid as Staff.',
        createdAt: daysOffsetIso(now, -3),
      },
    ];
  }

  return states;
}
