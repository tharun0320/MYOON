/**
 * PROPOSED seller team management RPC contracts (Stage S1B-4B-1, S0 §7.2, Proposal 025).
 *
 * NONE OF THESE FUNCTIONS EXIST IN HOSTED SQL.
 * `public.store_staff` exists only in local Proposal 011 (on hold) with strict
 * `user_id = auth.uid()` RLS, so future server deployment requires SECURITY DEFINER RPCs:
 * - `seller_staff_list`: read team members, invitations (redacted), audit entries & revision
 * - `seller_staff_invite`: owner-only invite for `'manager' | 'staff'` with hashed token & TTL
 * - `seller_staff_invite_revoke`: owner-only revocation of a pending invitation
 * - `seller_staff_accept_invite`: accept an active, unexpired single-use token matching store & email
 * - `seller_staff_set_role`: owner-only change between `'manager'` and `'staff'` (never `'owner'` or self)
 * - `seller_staff_remove`: owner-only deactivation of permitted members (protects last owner)
 *
 * Deferred / unsupported in S1B-4B-1:
 * - `seller_ownership_transfer`: ownership transfer workflow is NOT implemented in this stage.
 */
import { z } from 'zod';
import { RequestIdSchema, StoreIdSchema } from '../domain/ids';
import {
  AcceptTeamInvitationResultSchema,
  CreateTeamInvitationResultSchema,
  InviteableTeamRoleSchema,
  InvitationIdSchema,
  SellerTeamSnapshotSchema,
  TeamInvitationRevokeResultSchema,
  TeamInviteEmailSchema,
  TeamInviteTokenSchema,
  TeamMemberIdSchema,
  TeamMemberUpdateResultSchema,
  TeamRevisionSchema,
} from '../domain/team';

export const SellerTeamRpc = {
  seller_staff_list: {
    params: z.object({
      p_store_id: StoreIdSchema,
    }),
    returns: SellerTeamSnapshotSchema,
  },
  seller_staff_invite: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_email: TeamInviteEmailSchema,
      p_role: InviteableTeamRoleSchema,
      p_expected_revision: TeamRevisionSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: CreateTeamInvitationResultSchema,
  },
  seller_staff_invite_revoke: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_invitation_id: InvitationIdSchema,
      p_expected_revision: TeamRevisionSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: TeamInvitationRevokeResultSchema,
  },
  seller_staff_accept_invite: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_token: TeamInviteTokenSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: AcceptTeamInvitationResultSchema,
  },
  seller_staff_set_role: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_member_id: TeamMemberIdSchema,
      p_new_role: InviteableTeamRoleSchema,
      p_expected_revision: TeamRevisionSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: TeamMemberUpdateResultSchema,
  },
  seller_staff_remove: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_member_id: TeamMemberIdSchema,
      p_expected_revision: TeamRevisionSchema,
      p_request_id: RequestIdSchema,
    }),
    returns: TeamMemberUpdateResultSchema,
  },
} as const;
