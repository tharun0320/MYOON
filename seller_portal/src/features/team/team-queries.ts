import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  RequestIdSchema,
  describeRepositoryError,
  isRepositoryError,
  type RequestId,
  type StoreId,
} from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { useRequiredSession } from '../../app/session-context';
import { queryKeys } from '../../shared/lib/query-keys';
import { useActiveStore } from '../stores/active-store';
import type {
  AcceptTeamInvitationParams,
  InviteTeamMemberParams,
  RemoveTeamMemberParams,
  RevokeTeamInvitationParams,
  SetTeamMemberRoleParams,
} from './domain/team-repository';

export function newTeamRequestId(): RequestId {
  return RequestIdSchema.parse(crypto.randomUUID());
}

export function isAuthOrMembershipRejection(error: unknown): boolean {
  if (!isRepositoryError(error)) return false;
  return (
    error.kind === 'unauthorised' ||
    error.kind === 'not_found' ||
    error.kind === 'unauthenticated' ||
    error.code === 'OWNER_ONLY' ||
    error.code === 'STORE_SUSPENDED'
  );
}

export function useTeamSnapshot(storeId: StoreId, enabled = true) {
  const { team } = useRepositories();
  const { session } = useActiveStore();
  const queryClient = useQueryClient();

  return useQuery({
    queryKey: queryKeys.teamSnapshot(session.userId, storeId),
    queryFn: async () => {
      try {
        return await team.getTeam(storeId);
      } catch (error: unknown) {
        if (isAuthOrMembershipRejection(error)) {
          await queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) });
        }
        throw error;
      }
    },
    enabled,
    retry: false,
  });
}

function useTeamInvalidation(storeId: StoreId) {
  const queryClient = useQueryClient();
  const { session } = useActiveStore();

  return async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.team(session.userId, storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.analytics(session.userId, storeId) }),
      queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) }),
    ]);
  };
}

function useTeamConflictReload(storeId: StoreId) {
  const invalidate = useTeamInvalidation(storeId);
  return async (error: unknown) => {
    if (
      isAuthOrMembershipRejection(error) ||
      (isRepositoryError(error) &&
        (error.code === 'REVISION_MISMATCH' ||
          error.code === 'DUPLICATE_PENDING_INVITE' ||
          error.code === 'ALREADY_MEMBER' ||
          error.code === 'INVITE_EXPIRED' ||
          error.code === 'MEMBER_ALREADY_REMOVED'))
    ) {
      await invalidate();
    }
  };
}

export function useInviteMemberMutation(storeId: StoreId) {
  const { team } = useRepositories();
  const invalidate = useTeamInvalidation(storeId);
  const reloadOnConflict = useTeamConflictReload(storeId);

  return useMutation({
    mutationFn: (params: InviteTeamMemberParams) => team.inviteMember(params),
    onSuccess: async () => {
      await invalidate();
    },
    onError: reloadOnConflict,
  });
}

export function useRevokeInvitationMutation(storeId: StoreId) {
  const { team } = useRepositories();
  const invalidate = useTeamInvalidation(storeId);
  const reloadOnConflict = useTeamConflictReload(storeId);

  return useMutation({
    mutationFn: (params: RevokeTeamInvitationParams) => team.revokeInvitation(params),
    onSuccess: async () => {
      await invalidate();
    },
    onError: reloadOnConflict,
  });
}

export function useSetMemberRoleMutation(storeId: StoreId) {
  const { team } = useRepositories();
  const invalidate = useTeamInvalidation(storeId);
  const reloadOnConflict = useTeamConflictReload(storeId);

  return useMutation({
    mutationFn: (params: SetTeamMemberRoleParams) => team.setMemberRole(params),
    onSuccess: async () => {
      await invalidate();
    },
    onError: reloadOnConflict,
  });
}

export function useRemoveMemberMutation(storeId: StoreId) {
  const { team } = useRepositories();
  const invalidate = useTeamInvalidation(storeId);
  const reloadOnConflict = useTeamConflictReload(storeId);

  return useMutation({
    mutationFn: (params: RemoveTeamMemberParams) => team.removeMember(params),
    onSuccess: async () => {
      await invalidate();
    },
    onError: reloadOnConflict,
  });
}

export function useAcceptInvitationMutation() {
  const { team } = useRepositories();
  const session = useRequiredSession();
  const queryClient = useQueryClient();

  return useMutation({
    mutationFn: (params: AcceptTeamInvitationParams) => team.acceptInvitation(params),
    onSuccess: async (result) => {
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: queryKeys.sellerContext(session.userId) }),
        queryClient.invalidateQueries({ queryKey: queryKeys.team(session.userId, result.membership.storeId) }),
        queryClient.invalidateQueries({ queryKey: queryKeys.analytics(session.userId, result.membership.storeId) }),
      ]);
    },
  });
}

export interface DescribedTeamError {
  readonly tone: 'conflict' | 'error';
  readonly message: string;
  readonly rotateRequestId: boolean;
}

export function describeTeamError(error: unknown): DescribedTeamError {
  if (!isRepositoryError(error)) {
    return { tone: 'error', message: 'Something went wrong while updating the team. Try again.', rotateRequestId: false };
  }

  switch (error.code) {
    case 'REVISION_MISMATCH':
      return {
        tone: 'conflict',
        message: error.message || 'Team settings were updated elsewhere. The latest team list has been loaded.',
        rotateRequestId: true,
      };
    case 'IDEMPOTENCY_KEY_REUSED':
      return {
        tone: 'error',
        message: error.message,
        rotateRequestId: true,
      };
    case 'DUPLICATE_PENDING_INVITE':
    case 'ALREADY_MEMBER':
    case 'OWNERSHIP_TRANSFER_UNSUPPORTED':
    case 'SELF_ROLE_CHANGE_FORBIDDEN':
    case 'SELF_REMOVAL_FORBIDDEN':
    case 'LAST_OWNER_PROTECTED':
    case 'STORE_SUSPENDED':
    case 'OWNER_ONLY':
    case 'CROSS_STORE_INVITE':
    case 'INVITE_EMAIL_MISMATCH':
    case 'INVITE_REVOKED':
    case 'INVITE_EXPIRED':
    case 'INVITE_ALREADY_ACCEPTED':
    case 'INVALID_INVITE_TOKEN':
    case 'MEMBER_ALREADY_REMOVED':
      return {
        tone: 'error',
        message: error.message,
        rotateRequestId: true,
      };
    default: {
      const described = describeRepositoryError(error);
      return {
        tone: error.kind === 'conflict' ? 'conflict' : 'error',
        message: `${described.title}. ${described.detail}`,
        rotateRequestId: error.kind !== 'unreachable',
      };
    }
  }
}
