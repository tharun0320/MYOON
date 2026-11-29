import { useRef, useState, type SyntheticEvent } from 'react';
import {
  TeamInviteEmailSchema,
  type CreateTeamInvitationResult,
  type InviteableTeamRole,
  type StoreId,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { Button } from '../../../shared/ui/Button';
import { SelectField, TextField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { describeTeamError, newTeamRequestId, useInviteMemberMutation } from '../team-queries';
import { getInviteRoleDetails } from '../team-role-matrix';

interface InviteMemberModalProps {
  storeId: StoreId;
  storeName: string;
  teamRevision: number;
  onClose: () => void;
  onCreated: (result: CreateTeamInvitationResult) => void;
}

const ROLE_OPTIONS = [
  {
    value: 'staff',
    label: 'Staff — order fulfilment & stock updates',
  },
  {
    value: 'manager',
    label: 'Manager — catalog, pricing, orders & store settings',
  },
];

export function InviteMemberModal({
  storeId,
  storeName,
  teamRevision,
  onClose,
  onCreated,
}: InviteMemberModalProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);

  const { mode } = useRepositories();
  const showFixtureDisclosure = !(import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') && mode === 'fixtures';

  const inviteMutation = useInviteMemberMutation(storeId);
  const [email, setEmail] = useState('');
  const [role, setRole] = useState<InviteableTeamRole>('staff');
  const [requestId, setRequestId] = useState(newTeamRequestId);
  const [fieldError, setFieldError] = useState<string | null>(null);
  const [submitError, setSubmitError] = useState<{ tone: 'conflict' | 'error'; message: string } | null>(null);

  const roleDetails = getInviteRoleDetails(role);

  async function handleSubmit(event: SyntheticEvent<HTMLFormElement>) {
    event.preventDefault();
    setFieldError(null);
    setSubmitError(null);

    const parsedEmail = TeamInviteEmailSchema.safeParse(email);
    if (!parsedEmail.success) {
      setFieldError(parsedEmail.error.issues[0]?.message ?? 'Enter a valid email address.');
      return;
    }

    try {
      const result = await inviteMutation.mutateAsync({
        storeId,
        email: parsedEmail.data,
        role,
        expectedRevision: teamRevision,
        requestId,
      });
      onCreated(result);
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
        aria-labelledby="invite-member-title"
        data-testid="invite-member-modal"
      >
        <div className="team-modal__header">
          <div>
            <h2 id="invite-member-title" className="team-modal__title">
              Invite team member
            </h2>
            <p className="team-modal__subtitle">
              Add a colleague to {storeName}
            </p>
          </div>
          <button type="button" className="team-modal__close" onClick={onClose} aria-label="Close">
            <Icon name="close" size={18} />
          </button>
        </div>

        {submitError !== null && (
          <div
            className={`alert ${submitError.tone === 'conflict' ? 'alert--warning' : 'alert--critical'}`}
            role="alert"
            data-testid="invite-error-alert"
          >
            <p>
              {submitError.message}
              {submitError.tone === 'conflict'
                ? ' The latest team details are now loaded. Review your entries and retry.'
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
          <TextField
            label="Teammate email"
            type="email"
            placeholder="teammate@yourstore.in"
            value={email}
            onChange={(e) => {
              setEmail(e.target.value);
              if (fieldError !== null) setFieldError(null);
              if (submitError !== null) setSubmitError(null);
            }}
            error={fieldError ?? undefined}
            hint={
              showFixtureDisclosure
                ? 'Invitations expire after 7 days. Sample preview creates a local session invite only.'
                : 'Invitations expire automatically after 7 days.'
            }
            required
          />

          <SelectField
            label="Permitted role"
            value={role}
            onChange={(e) => {
              setRole(e.target.value === 'manager' ? 'manager' : 'staff');
              if (submitError !== null) setSubmitError(null);
            }}
            options={ROLE_OPTIONS}
            hint="Only Staff and Manager roles can be invited. Store ownership cannot be delegated here."
          />

          <div className="team-role-preview" data-testid="invite-role-preview">
            <div className="team-role-preview__head">
              <span className="team-role-preview__title">{roleDetails.label} permissions</span>
              <span className="team-role-preview__meta">
                {String(roleDetails.grantedAreas.length)} included areas
              </span>
            </div>
            <p className="team-role-preview__summary">{roleDetails.summary}</p>
            <div className="team-role-preview__cols">
              <div>
                <p className="team-role-preview__col-label">Included access</p>
                <ul className="team-role-preview__list">
                  {roleDetails.grantedAreas.map((area) => (
                    <li key={area} className="team-role-preview__item team-role-preview__item--allow">
                      <Icon name="check" size={14} />
                      <span>{area}</span>
                    </li>
                  ))}
                </ul>
              </div>
              <div>
                <p className="team-role-preview__col-label">Restricted</p>
                <p className="team-role-preview__restricted">{roleDetails.restrictedAreas.join(', ')}.</p>
              </div>
            </div>
          </div>

          {showFixtureDisclosure ? (
            <div className="team-sim-note" role="note">
              <span className="team-status__dot team-status__dot--info" aria-hidden="true" />
              <p>
                No email service is connected in this environment. Sending records a 7-day sample invitation in your
                current browser session.
              </p>
            </div>
          ) : null}

          <div className="team-modal__actions">
            <Button variant="secondary" onClick={onClose} disabled={inviteMutation.isPending}>
              Cancel
            </Button>
            <Button type="submit" disabled={inviteMutation.isPending} data-testid="submit-invite-btn" data-team-revision={teamRevision}>
              {inviteMutation.isPending
                ? 'Sending…'
                : submitError?.tone === 'conflict'
                  ? 'Retry invitation'
                  : 'Send invitation'}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
