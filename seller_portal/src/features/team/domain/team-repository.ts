import type {
  AcceptTeamInvitationResult,
  CreateTeamInvitationResult,
  InvitationId,
  InviteableTeamRole,
  RequestId,
  SellerTeamSnapshot,
  StoreId,
  TeamInvitationRevokeResult,
  TeamInviteEmail,
  TeamInviteToken,
  TeamMemberId,
  TeamMemberUpdateResult,
} from '@myoon/contracts';

export interface InviteTeamMemberParams {
  storeId: StoreId;
  email: TeamInviteEmail;
  role: InviteableTeamRole;
  expectedRevision: number;
  requestId: RequestId;
}

export interface RevokeTeamInvitationParams {
  storeId: StoreId;
  invitationId: InvitationId;
  expectedRevision: number;
  requestId: RequestId;
}

export interface AcceptTeamInvitationParams {
  storeId: StoreId;
  token: TeamInviteToken;
  requestId: RequestId;
}

export interface SetTeamMemberRoleParams {
  storeId: StoreId;
  memberId: TeamMemberId;
  role: InviteableTeamRole;
  expectedRevision: number;
  requestId: RequestId;
}

export interface RemoveTeamMemberParams {
  storeId: StoreId;
  memberId: TeamMemberId;
  expectedRevision: number;
  requestId: RequestId;
}

/**
 * Client repository interface for Stage S1B-4B-1 Team Management.
 *
 * All six RPCs below are PROPOSED in S0 §7.2 (Proposal 025) and UNDEPLOYED (`stage: 'proposed_s0'`).
 * Production ownership transfer (`seller_ownership_transfer`) is deferred and not part of this interface.
 */
export interface SellerTeamRepository {
  /** Proposed RPC: `seller_staff_list` (Proposal 025, `proposed_s0`). */
  getTeam(storeId: StoreId): Promise<SellerTeamSnapshot>;
  /** Proposed RPC: `seller_staff_invite` (Proposal 025, `proposed_s0`). */
  inviteMember(params: InviteTeamMemberParams): Promise<CreateTeamInvitationResult>;
  /** Proposed RPC: `seller_staff_invite_revoke` (Proposal 025, `proposed_s0`). */
  revokeInvitation(params: RevokeTeamInvitationParams): Promise<TeamInvitationRevokeResult>;
  /** Proposed RPC: `seller_staff_accept_invite` (Proposal 025, `proposed_s0`). */
  acceptInvitation(params: AcceptTeamInvitationParams): Promise<AcceptTeamInvitationResult>;
  /** Proposed RPC: `seller_staff_set_role` (Proposal 025, `proposed_s0`). */
  setMemberRole(params: SetTeamMemberRoleParams): Promise<TeamMemberUpdateResult>;
  /** Proposed RPC: `seller_staff_remove` (Proposal 025, `proposed_s0`). */
  removeMember(params: RemoveTeamMemberParams): Promise<TeamMemberUpdateResult>;
}
