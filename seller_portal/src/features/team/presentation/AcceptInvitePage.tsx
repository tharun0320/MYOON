import { useEffect, useState, type SyntheticEvent } from 'react';
import { useLocation, useNavigate } from 'react-router';
import {
  StoreIdSchema,
  TEAM_ROLE_LABELS,
  TeamInviteTokenSchema,
  type AcceptTeamInvitationResult,
} from '@myoon/contracts';
import '../../../shared/styles/team.css';
import { CenteredLayout } from '../../../app/layout/CenteredLayout';
import { useRequiredSession } from '../../../app/session-context';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { TextField } from '../../../shared/ui/Field';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import {
  clearStashedInviteIntent,
  parseInviteParamsFromUrl,
  peekStashedInviteIntent,
  scrubAcceptInviteBrowserUrl,
} from '../pending-invite-intent';
import { describeTeamError, newTeamRequestId, useAcceptInvitationMutation } from '../team-queries';

/**
 * `/accept-invite`: Synthetic fixture page for testing single-use invitation acceptance
 * against store-scoping, account email matching, expiration and revocation rules.
 *
 * Reads invitation parameters from URL fragments (`#storeId=...&token=...`) or stashed
 * pre-login redirect intent, scrubs the URL immediately so secrets do not persist in the
 * address bar or browser history, and clears token state on completion/rejection/account switch.
 */
export function AcceptInvitePage() {
  const session = useRequiredSession();
  const location = useLocation();
  const navigate = useNavigate();

  const parsed = parseInviteParamsFromUrl(location.search, location.hash);
  const urlSignature = `${location.search}|${location.hash}`;
  const initialStashed = parsed.hasUrlParams ? null : peekStashedInviteIntent();

  const [prevUserId, setPrevUserId] = useState(session.userId);
  const [prevUrlSignature, setPrevUrlSignature] = useState(urlSignature);
  const [storeIdInput, setStoreIdInput] = useState(
    parsed.hasUrlParams ? parsed.storeId : (initialStashed?.storeId ?? ''),
  );
  const [tokenInput, setTokenInput] = useState(
    parsed.hasUrlParams ? parsed.token : (initialStashed?.token ?? ''),
  );
  const [requestId, setRequestId] = useState(newTeamRequestId);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [accepted, setAccepted] = useState<AcceptTeamInvitationResult | null>(null);

  if (prevUserId !== session.userId) {
    setPrevUserId(session.userId);
    setStoreIdInput('');
    setTokenInput('');
    setErrorMessage(null);
    setAccepted(null);
    setRequestId(newTeamRequestId());
    clearStashedInviteIntent();
  }

  if (prevUrlSignature !== urlSignature) {
    setPrevUrlSignature(urlSignature);
    if (parsed.hasUrlParams) {
      setStoreIdInput(parsed.storeId);
      setTokenInput(parsed.token);
      setAccepted(null);
      setErrorMessage(null);
      setRequestId(newTeamRequestId());
      clearStashedInviteIntent();
    }
  }

  useEffect(() => {
    if (parsed.hasUrlParams) {
      clearStashedInviteIntent();
      scrubAcceptInviteBrowserUrl();
      void navigate('/accept-invite', { replace: true });
      return;
    }
    if (peekStashedInviteIntent() !== null) {
      clearStashedInviteIntent();
    }
  }, [parsed.hasUrlParams, navigate]);

  const acceptMutation = useAcceptInvitationMutation();

  async function handleAccept(event: SyntheticEvent<HTMLFormElement>) {
    event.preventDefault();
    setErrorMessage(null);

    const parsedStore = StoreIdSchema.safeParse(storeIdInput.trim());
    if (!parsedStore.success) {
      setErrorMessage('Enter a valid store ID slug (for example: your-store-name).');
      return;
    }

    const parsedToken = TeamInviteTokenSchema.safeParse(tokenInput.trim());
    if (!parsedToken.success) {
      setErrorMessage(parsedToken.error.issues[0]?.message ?? 'Enter a valid invitation token.');
      return;
    }

    try {
      const result = await acceptMutation.mutateAsync({
        storeId: parsedStore.data,
        token: parsedToken.data,
        requestId,
      });
      clearStashedInviteIntent();
      setTokenInput('');
      setAccepted(result);
    } catch (error: unknown) {
      clearStashedInviteIntent();
      setTokenInput('');
      const described = describeTeamError(error);
      if (described.rotateRequestId) {
        setRequestId(newTeamRequestId());
      }
      setErrorMessage(described.message);
    }
  }

  return (
    <CenteredLayout>
      <div className="team-accept-card">
        <PageHeader
          title="Accept store invitation"
          lede={`Signed in as ${session.displayLabel}. Fixture tokens are hashed server-side and valid once.`}
          actions={
            <ButtonLink to="/select-store" variant="ghost" size="sm">
              Your stores
            </ButtonLink>
          }
        />

        {accepted !== null ? (
          <Panel title="Invitation accepted" data-testid="invite-accepted-panel">
            <div className="alert alert--success" role="status">
              <p>
                <strong>Joined {accepted.membership.storeName}.</strong> You now have{' '}
                {TEAM_ROLE_LABELS[accepted.membership.role]} access to this store.
              </p>
            </div>
            <div className="team-modal__actions">
              <ButtonLink to={`/s/${accepted.membership.storeId}`} data-testid="open-joined-store-btn">
                Open store dashboard
              </ButtonLink>
            </div>
          </Panel>
        ) : (
          <Panel title="Verify invitation token">
            {errorMessage !== null ? (
              <div className="alert alert--critical" role="alert" style={{ marginBottom: 'var(--s-4)' }} data-testid="accept-invite-error">
                <p>{errorMessage}</p>
              </div>
            ) : null}

            <form
              onSubmit={(e) => {
                void handleAccept(e);
              }}
              className="team-modal__fields"
              noValidate
            >
              <TextField
                label="Store ID"
                value={storeIdInput}
                onChange={(e) => {
                  setStoreIdInput(e.target.value);
                  if (errorMessage !== null) setErrorMessage(null);
                }}
                placeholder="your-store-name"
                required
              />

              <TextField
                label="Invitation token"
                value={tokenInput}
                onChange={(e) => {
                  setTokenInput(e.target.value);
                  if (errorMessage !== null) setErrorMessage(null);
                }}
                placeholder="myoon_inv_..."
                required
              />

              <div className="team-modal__actions">
                <Button type="submit" disabled={acceptMutation.isPending} data-testid="accept-invite-submit-btn">
                  {acceptMutation.isPending ? 'Verifying…' : 'Accept invitation'}
                </Button>
              </div>
            </form>
          </Panel>
        )}
      </div>
    </CenteredLayout>
  );
}
