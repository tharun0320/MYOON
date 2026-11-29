import { useRef, useState, type SyntheticEvent } from 'react';
import { TEAM_ROLE_LABELS, type StoreId, type TeamMember } from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { describeTeamError, newTeamRequestId, useRemoveMemberMutation } from '../team-queries';

interface RevokeMemberModalProps {
  storeId: StoreId;
  storeName: string;
  member: TeamMember;
  liveMember: TeamMember | null;
  currentUserId: string;
  teamRevision: number;
  onClose: () => void;
  onSuccess: (message: string) => void;
}

export function RevokeMemberModal({
  storeId,
  storeName,
  member,
  liveMember,
  currentUserId,
  teamRevision,
  onClose,
  onSuccess,
}: RevokeMemberModalProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);

  const [requestId, setRequestId] = useState(newTeamRequestId);
  const [submitError, setSubmitError] = useState<{ tone: 'conflict' | 'error'; message: string } | null>(null);
  const removeMutation = useRemoveMemberMutation(storeId);

  const displayMember = liveMember ?? member;
  const targetUnavailableReason =
    liveMember === null || !liveMember.isActive
      ? `${displayMember.displayName} is no longer an active member of this store.`
      : liveMember.role === 'owner'
        ? `${displayMember.displayName} is a protected store owner and cannot be removed.`
        : liveMember.userId === currentUserId
          ? 'You cannot remove your own access from this store.'
          : null;

  async function handleConfirm(event: SyntheticEvent<HTMLFormElement>) {
    event.preventDefault();
    setSubmitError(null);

    if (targetUnavailableReason !== null) {
      setSubmitError({ tone: 'error', message: targetUnavailableReason });
      return;
    }

    try {
      await removeMutation.mutateAsync({
        storeId,
        memberId: displayMember.memberId,
        expectedRevision: teamRevision,
        requestId,
      });
      onSuccess(`Revoked store access for ${displayMember.displayName}.`);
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
        aria-labelledby="revoke-member-title"
        data-testid="revoke-member-modal"
      >
        <div className="team-modal__header">
          <div>
            <h2 id="revoke-member-title" className="team-modal__title">
              Remove this team member?
            </h2>
            <p className="team-modal__subtitle">
              Their access ends immediately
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
            <dt>Role</dt>
            <dd>{liveMember !== null ? TEAM_ROLE_LABELS[liveMember.role] : 'Removed'}</dd>
          </div>
          <div>
            <dt>Store</dt>
            <dd>{storeName}</dd>
          </div>
        </dl>

        <div className="team-modal__danger-note" role="note">
          <p>
            <strong>Immediate loss of store access.</strong> {displayMember.displayName} will lose access to {storeName}{' '}
            immediately and cannot view or manage orders, products, inventory or settings for this store. This action is
            recorded in the team activity log.
          </p>
        </div>

        {targetUnavailableReason !== null ? (
          <div className="alert alert--critical" role="alert" data-testid="revoke-target-unavailable-alert">
            <p>{targetUnavailableReason}</p>
          </div>
        ) : null}

        {submitError !== null && (
          <div
            className={`alert ${submitError.tone === 'conflict' ? 'alert--warning' : 'alert--critical'}`}
            role="alert"
            data-testid="revoke-error-alert"
          >
            <p>
              {submitError.message}
              {submitError.tone === 'conflict'
                ? ' The latest team details are now loaded. Confirm to try again.'
                : null}
            </p>
          </div>
        )}

        <form
          onSubmit={(e) => {
            void handleConfirm(e);
          }}
        >
          <div className="team-modal__actions">
            <Button variant="secondary" onClick={onClose} disabled={removeMutation.isPending}>
              Cancel
            </Button>
            <Button
              type="submit"
              variant="danger"
              disabled={removeMutation.isPending || targetUnavailableReason !== null}
              data-testid="confirm-revoke-member-btn"
              data-team-revision={teamRevision}
            >
              {removeMutation.isPending
                ? 'Removing…'
                : submitError?.tone === 'conflict'
                  ? 'Retry revoke access'
                  : 'Revoke access'}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
