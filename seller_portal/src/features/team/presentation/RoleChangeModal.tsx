import { useRef, useState, type SyntheticEvent } from 'react';
import {
  TEAM_ROLE_LABELS,
  type InviteableTeamRole,
  type StoreId,
  type TeamMember,
} from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { SelectField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { describeTeamError, newTeamRequestId, useSetMemberRoleMutation } from '../team-queries';
import { describeRolePermissionDiff } from '../team-role-matrix';

interface RoleChangeModalProps {
  storeId: StoreId;
  member: TeamMember;
  liveMember: TeamMember | null;
  currentUserId: string;
  teamRevision: number;
  onClose: () => void;
  onSuccess: (message: string) => void;
}

const EDITABLE_ROLE_OPTIONS = [
  {
    value: 'staff',
    label: 'Staff — order fulfilment & stock updates',
  },
  {
    value: 'manager',
    label: 'Manager — catalog, pricing, orders & store settings',
  },
];

export function RoleChangeModal({
  storeId,
  member,
  liveMember,
  currentUserId,
  teamRevision,
  onClose,
  onSuccess,
}: RoleChangeModalProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);

  const initialRole: InviteableTeamRole = member.role === 'manager' ? 'manager' : 'staff';
  const [role, setRole] = useState<InviteableTeamRole>(initialRole);
  const [requestId, setRequestId] = useState(newTeamRequestId);
  const [submitError, setSubmitError] = useState<{ tone: 'conflict' | 'error'; message: string } | null>(null);
  const setRoleMutation = useSetMemberRoleMutation(storeId);

  const displayMember = liveMember ?? member;
  const targetUnavailableReason =
    liveMember === null || !liveMember.isActive
      ? `${displayMember.displayName} is no longer an active member of this store.`
      : liveMember.role === 'owner'
        ? `${displayMember.displayName} is a protected store owner and cannot be modified.`
        : liveMember.userId === currentUserId
          ? 'You cannot change your own role.'
          : null;

  const unchanged = liveMember !== null && role === liveMember.role;
  const currentRoleLabel = liveMember !== null ? TEAM_ROLE_LABELS[liveMember.role] : 'Removed';
  const diff = describeRolePermissionDiff(displayMember.role, role);

  async function handleSubmit(event: SyntheticEvent<HTMLFormElement>) {
    event.preventDefault();
    setSubmitError(null);

    if (targetUnavailableReason !== null) {
      setSubmitError({ tone: 'error', message: targetUnavailableReason });
      return;
    }

    if (unchanged) {
      setSubmitError({
        tone: 'error',
        message: `${displayMember.displayName} already holds the ${TEAM_ROLE_LABELS[role]} role.`,
      });
      return;
    }

    try {
      await setRoleMutation.mutateAsync({
        storeId,
        memberId: displayMember.memberId,
        role,
        expectedRevision: teamRevision,
        requestId,
      });
      onSuccess(`Updated ${displayMember.displayName}'s role to ${TEAM_ROLE_LABELS[role]}.`);
      onClose();
    } catch (error: unknown) {
      const described = describeTeamError(error);
      if (described.rotateRequestId) {
        setRequestId(newTeamRequestId());
      }
      setSubmitError({ tone: described.tone, message: described.message });
    }
  }

  return (
    <div
      className="team-modal-backdrop"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={dialogRef}
        className="team-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby="role-change-title"
        data-testid="role-change-modal"
      >
        <div className="team-modal__header">
          <div>
            <h2 id="role-change-title" className="team-modal__title">
              Change member role
            </h2>
            <p className="team-modal__subtitle">
              Review current access and permission differences
            </p>
          </div>
          <button type="button" className="team-modal__close" onClick={onClose} aria-label="Close">
            <Icon name="close" size={18} />
          </button>
        </div>

        <dl className="team-modal__facts">
          <div>
            <dt>Member</dt>
            <dd>{displayMember.displayName}</dd>
          </div>
          <div>
            <dt>Email</dt>
            <dd className="team-email">{displayMember.email}</dd>
          </div>
          <div>
            <dt>Current role</dt>
            <dd>{currentRoleLabel}</dd>
          </div>
        </dl>

        {targetUnavailableReason !== null ? (
          <div className="alert alert--critical" role="alert" data-testid="role-target-unavailable-alert">
            <p>{targetUnavailableReason}</p>
          </div>
        ) : null}

        {submitError !== null && (
          <div
            className={`alert ${submitError.tone === 'conflict' ? 'alert--warning' : 'alert--critical'}`}
            role="alert"
            data-testid="role-error-alert"
          >
            <p>
              {submitError.message}
              {submitError.tone === 'conflict'
                ? ' The latest team details are now loaded. Review the selection and retry.'
                : null}
            </p>
          </div>
        )}

        <form
          onSubmit={(e) => {
            void handleSubmit(e);
          }}
          className="team-modal__fields"
          noValidate
        >
          <SelectField
            label="New role"
            value={role}
            disabled={targetUnavailableReason !== null || setRoleMutation.isPending}
            onChange={(e) => {
              setRole(e.target.value === 'manager' ? 'manager' : 'staff');
              if (submitError !== null) setSubmitError(null);
            }}
            options={EDITABLE_ROLE_OPTIONS}
            hint="Promoting to Owner is unavailable. Production ownership transfer is deferred."
          />

          <div className="team-role-diff" data-testid="role-permission-diff">
            <p className="team-role-diff__title">
              Permission differences ({currentRoleLabel} to {TEAM_ROLE_LABELS[role]})
            </p>
            {unchanged || (diff.gained.length === 0 && diff.removed.length === 0) ? (
              <p className="team-role-diff__empty">
                Select {displayMember.role === 'staff' ? 'Manager' : 'Staff'} above to preview which permissions will be
                gained or removed.
              </p>
            ) : (
              <>
                {diff.gained.length > 0 ? (
                  <div className="team-role-diff__group">
                    <p className="team-role-diff__heading team-role-diff__heading--gain">
                      Access gained (+{String(diff.gained.length)})
                    </p>
                    <ul className="team-role-diff__list">
                      {diff.gained.map((row) => (
                        <li key={row.capability}>+ {row.area}</li>
                      ))}
                    </ul>
                  </div>
                ) : null}
                {diff.removed.length > 0 ? (
                  <div className="team-role-diff__group">
                    <p className="team-role-diff__heading team-role-diff__heading--remove">
                      Access removed (−{String(diff.removed.length)})
                    </p>
                    <ul className="team-role-diff__list">
                      {diff.removed.map((row) => (
                        <li key={row.capability}>− {row.area}</li>
                      ))}
                    </ul>
                  </div>
                ) : null}
              </>
            )}
          </div>

          <div className="team-modal__actions">
            <Button variant="secondary" onClick={onClose} disabled={setRoleMutation.isPending}>
              Cancel
            </Button>
            <Button
              type="submit"
              disabled={setRoleMutation.isPending || targetUnavailableReason !== null || unchanged}
              data-testid="confirm-role-btn"
              data-team-revision={teamRevision}
            >
              {setRoleMutation.isPending
                ? 'Saving…'
                : submitError?.tone === 'conflict'
                  ? 'Retry role change'
                  : 'Save changes'}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
