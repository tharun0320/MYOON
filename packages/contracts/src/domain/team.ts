/**
 * Team management domain models (Stage S1B-4B-1, S0 §§7.2 & 8.2, Proposal 011 & Proposal 025).
 *
 * SQL ground truth vs Proposed Proposal 025 / fixture fields:
 * - Local Proposal 011 (`customer_app/supabase/proposals/011_orders_foundation.sql`, on hold):
 *   defines `public.store_staff (id, user_id, store_id, role, is_active, created_at, updated_at)`
 *   with `unique (user_id, store_id)` and `store_staff_read_own` RLS (caller reads only own row).
 * - Proposed Proposal 025 (S0 §7.2, NO SQL exists yet):
 *   - `seller_private.store_staff_invitations`: `id`, `store_id`, `email`, `role in ('manager','staff')`,
 *     `status`, `token_hash` (never raw token on storage/list), `invited_by`, `created_at`, `expires_at`,
 *     `accepted_at`, `revoked_at`, `revoked_by`.
 *   - Partial unique pending invite index on `(store_id, lower(email))` where `status = 'pending'`.
 *   - Single/protected owner invariant & `teamRevision` concurrency token.
 *   - `seller_private.team_audit_log`: audit trail for sensitive team actions.
 * - Explicitly deferred: production ownership transfer (`seller_ownership_transfer`) is NOT in scope.
 */
import { z } from 'zod';
import { StoreIdSchema, TimestampSchema, UserIdSchema } from './ids';
import { SellerMembershipSchema, StoreStaffRoleSchema } from './roles';
import { StoreStatusSchema } from './store';

export const TeamMemberIdSchema = z.uuid().brand<'TeamMemberId'>();
export type TeamMemberId = z.infer<typeof TeamMemberIdSchema>;

export const InvitationIdSchema = z.uuid().brand<'InvitationId'>();
export type InvitationId = z.infer<typeof InvitationIdSchema>;

export const TeamAuditEntryIdSchema = z.uuid().brand<'TeamAuditEntryId'>();
export type TeamAuditEntryId = z.infer<typeof TeamAuditEntryIdSchema>;

export const TeamRevisionSchema = z.number().int().min(1);
export type TeamRevision = z.infer<typeof TeamRevisionSchema>;

/** Only manager and staff roles can be invited or assigned in S1B-4B-1 (`owner` requires deferred ownership transfer). */
export const INVITEABLE_TEAM_ROLES = ['manager', 'staff'] as const;
export const InviteableTeamRoleSchema = z.enum(INVITEABLE_TEAM_ROLES);
export type InviteableTeamRole = z.infer<typeof InviteableTeamRoleSchema>;

export const TEAM_INVITATION_STATUSES = ['pending', 'accepted', 'expired', 'revoked'] as const;
export const TeamInvitationStatusSchema = z.enum(TEAM_INVITATION_STATUSES);
export type TeamInvitationStatus = z.infer<typeof TeamInvitationStatusSchema>;

export const TEAM_AUDIT_ACTIONS = [
  'team.invite_created',
  'team.invite_revoked',
  'team.invite_accepted',
  'team.role_changed',
  'team.member_removed',
] as const;
export const TeamAuditActionSchema = z.enum(TEAM_AUDIT_ACTIONS);
export type TeamAuditAction = z.infer<typeof TeamAuditActionSchema>;

export const DEFAULT_INVITATION_TTL_DAYS = 7;

export function normalizeTeamEmail(email: string): string {
  return email.trim().toLowerCase();
}

export const TeamInviteEmailSchema = z
  .string()
  .trim()
  .toLowerCase()
  .email('Enter a valid email address')
  .max(254);
export type TeamInviteEmail = z.infer<typeof TeamInviteEmailSchema>;

/** Opaque high-entropy token presented by the invitee when accepting; backend hashes before lookup. */
export const TeamInviteTokenSchema = z
  .string()
  .trim()
  .regex(/^[A-Za-z0-9_-]{24,128}$/, 'Expected a valid invitation token');
export type TeamInviteToken = z.infer<typeof TeamInviteTokenSchema>;

const SHA256_K = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
] as const;

function rotr(value: number, shift: number): number {
  return (value >>> shift) | (value << (32 - shift));
}

/**
 * Pure TypeScript SHA-256 hex digest (FIPS 180-4) so invitation token hashing works
 * deterministically across synchronous fixtures, contract tests, jsdom and browser builds.
 */
export function sha256Hex(input: string): string {
  const bytes = new TextEncoder().encode(input);
  const bitLen = bytes.length * 8;
  const totalBytes = Math.ceil((bytes.length + 9) / 64) * 64;
  const padded = new Uint8Array(totalBytes);
  padded.set(bytes);
  padded[bytes.length] = 0x80;

  const view = new DataView(padded.buffer);
  const highBits = Math.floor(bitLen / 0x100000000);
  const lowBits = bitLen >>> 0;
  view.setUint32(totalBytes - 8, highBits, false);
  view.setUint32(totalBytes - 4, lowBits, false);

  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;

  const w = new Uint32Array(64);

  for (let offset = 0; offset < totalBytes; offset += 64) {
    for (let i = 0; i < 16; i += 1) {
      w[i] = view.getUint32(offset + i * 4, false);
    }
    for (let i = 16; i < 64; i += 1) {
      const w15 = w[i - 15] ?? 0;
      const w2 = w[i - 2] ?? 0;
      const s0 = rotr(w15, 7) ^ rotr(w15, 18) ^ (w15 >>> 3);
      const s1 = rotr(w2, 17) ^ rotr(w2, 19) ^ (w2 >>> 10);
      w[i] = ((w[i - 16] ?? 0) + s0 + (w[i - 7] ?? 0) + s1) >>> 0;
    }

    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    let f = h5;
    let g = h6;
    let h = h7;

    for (let i = 0; i < 64; i += 1) {
      const s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + s1 + ch + (SHA256_K[i] ?? 0) + (w[i] ?? 0)) >>> 0;
      const s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (s0 + maj) >>> 0;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }

    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }

  return [h0, h1, h2, h3, h4, h5, h6, h7]
    .map((word) => word.toString(16).padStart(8, '0'))
    .join('');
}

export const TeamMemberSchema = z.object({
  memberId: TeamMemberIdSchema,
  userId: UserIdSchema,
  storeId: StoreIdSchema,
  displayName: z.string().trim().min(1).max(120),
  email: TeamInviteEmailSchema,
  role: StoreStaffRoleSchema,
  isActive: z.boolean(),
  joinedAt: TimestampSchema,
  updatedAt: TimestampSchema,
});
export type TeamMember = z.infer<typeof TeamMemberSchema>;

/**
 * Client-safe representation of an invitation. Raw invitation tokens, token previews/suffixes,
 * and `tokenHash` digests stay strictly on the server/backend store and are never serialized in list responses.
 */
export const TeamInvitationSchema = z.object({
  invitationId: InvitationIdSchema,
  storeId: StoreIdSchema,
  email: TeamInviteEmailSchema,
  role: InviteableTeamRoleSchema,
  status: TeamInvitationStatusSchema,
  invitedByUserId: UserIdSchema,
  invitedByName: z.string().trim().min(1).max(120),
  createdAt: TimestampSchema,
  expiresAt: TimestampSchema,
  acceptedAt: TimestampSchema.nullable(),
  revokedAt: TimestampSchema.nullable(),
  revokedByName: z.string().trim().min(1).max(120).nullable(),
});
export type TeamInvitation = z.infer<typeof TeamInvitationSchema>;

export const TeamAuditEntrySchema = z.object({
  auditId: TeamAuditEntryIdSchema,
  storeId: StoreIdSchema,
  action: TeamAuditActionSchema,
  actorUserId: UserIdSchema,
  actorName: z.string().trim().min(1).max(120),
  targetEmail: TeamInviteEmailSchema.nullable(),
  targetName: z.string().trim().min(1).max(120).nullable(),
  previousRole: StoreStaffRoleSchema.nullable(),
  nextRole: StoreStaffRoleSchema.nullable(),
  summary: z.string().trim().min(1).max(300),
  createdAt: TimestampSchema,
});
export type TeamAuditEntry = z.infer<typeof TeamAuditEntrySchema>;

export const SellerTeamSnapshotSchema = z.object({
  storeId: StoreIdSchema,
  storeName: z.string().trim().min(1).max(120),
  storeStatus: StoreStatusSchema,
  teamRevision: TeamRevisionSchema,
  canManageTeam: z.boolean(),
  members: z.array(TeamMemberSchema),
  invitations: z.array(TeamInvitationSchema),
  auditLog: z.array(TeamAuditEntrySchema),
});
export type SellerTeamSnapshot = z.infer<typeof SellerTeamSnapshotSchema>;

export const CreateTeamInvitationResultSchema = z.object({
  invitation: TeamInvitationSchema,
  teamRevision: TeamRevisionSchema,
  /**
   * Synthetic one-time preview token returned ONLY at creation time in fixture mode.
   * Stored in memory strictly as `sha256Hex(token)`; no emails are sent.
   */
  syntheticOneTimeToken: TeamInviteTokenSchema,
  syntheticInvitePath: z.string().min(1).max(300),
});
export type CreateTeamInvitationResult = z.infer<typeof CreateTeamInvitationResultSchema>;

export const AcceptTeamInvitationResultSchema = z.object({
  membership: SellerMembershipSchema,
  invitation: TeamInvitationSchema,
  teamRevision: TeamRevisionSchema,
});
export type AcceptTeamInvitationResult = z.infer<typeof AcceptTeamInvitationResultSchema>;

export const TeamMemberUpdateResultSchema = z.object({
  member: TeamMemberSchema,
  teamRevision: TeamRevisionSchema,
});
export type TeamMemberUpdateResult = z.infer<typeof TeamMemberUpdateResultSchema>;

export const TeamInvitationRevokeResultSchema = z.object({
  invitation: TeamInvitationSchema,
  teamRevision: TeamRevisionSchema,
});
export type TeamInvitationRevokeResult = z.infer<typeof TeamInvitationRevokeResultSchema>;

export const TEAM_ROLE_LABELS: Readonly<Record<z.infer<typeof StoreStaffRoleSchema>, string>> = {
  owner: 'Owner',
  manager: 'Manager',
  staff: 'Staff',
};

export const TEAM_INVITATION_STATUS_LABELS: Readonly<Record<TeamInvitationStatus, string>> = {
  pending: 'Pending',
  accepted: 'Accepted',
  expired: 'Expired',
  revoked: 'Revoked',
};
