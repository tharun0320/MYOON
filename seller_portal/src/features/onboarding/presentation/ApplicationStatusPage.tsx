import { useRef, useState } from 'react';
import { useLocation } from 'react-router';
import { stepOfField, type SellerApplication, type SellerContext } from '@myoon/contracts';
import { useRequiredSession } from '../../../app/session-context';
import { formatDateTime } from '../../../shared/lib/format';
import { STORE_STATUS_LABELS } from '../../../shared/lib/labels';
import { Badge } from '../../../shared/ui/Badge';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { TextAreaField } from '../../../shared/ui/Field';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState, ErrorState, LoadingState } from '../../../shared/ui/States';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { useSellerContextQuery } from '../../stores/context-queries';
import { newApplicationRequestId, useApplication, useWithdrawApplication } from '../application-queries';
import { APPLICATION_STATUS_COPY, FEEDBACK_FIELD_LABELS, describeApplicationError } from './application-labels';
import { ApplicantLayout } from './ApplicantLayout';
import { ApplicationFixtureNote } from './ApplicationFixtureNote';

const ACTOR_LABELS = { applicant: 'You', myoon_reviewer: 'MYOON team' } as const;

/** `/apply/status`: the signed-in user's own application, from the (proposed) application record. */
export function ApplicationStatusPage() {
  const session = useRequiredSession();
  const context = useSellerContextQuery(session.userId);
  const application = useApplication();
  const location = useLocation();
  const flash = (location.state as { flash?: string } | null)?.flash ?? null;

  return (
    <ApplicantLayout>
      <PageHeader title="Application status" />
      <ApplicationFixtureNote />
      {flash !== null ? (
        <div className="alert alert--success" role="status">
          <p>{flash}</p>
        </div>
      ) : null}
      {context.isPending || application.isPending ? <LoadingState label="Loading your application" /> : null}
      {context.isError || application.isError ? (
        <ErrorState
          error={context.error ?? application.error}
          onRetry={() => {
            void context.refetch();
            void application.refetch();
          }}
        />
      ) : null}
      {context.data !== undefined && application.data !== undefined ? (
        application.data === null ? (
          <Panel>
            <EmptyState
              title="You have not applied yet"
              detail={<p>Apply to open a boutique on MYOON. Your application status will appear here.</p>}
              actions={
                context.data.memberships.some((m) => m.isActive) ? (
                  <ButtonLink to="/">Go to your stores</ButtonLink>
                ) : (
                  <ButtonLink to="/apply">Start an application</ButtonLink>
                )
              }
            />
          </Panel>
        ) : (
          <ApplicationSummary application={application.data} context={context.data} />
        )
      ) : null}
    </ApplicantLayout>
  );
}

function ApplicationSummary({ application, context }: { application: SellerApplication; context: SellerContext }) {
  const copy = APPLICATION_STATUS_COPY[application.status];
  const store = application.resultingStoreId === null ? undefined : context.memberships.find((m) => m.storeId === application.resultingStoreId && m.isActive);
  const feedback = application.feedback;

  return (
    <div className="apply-status">
      <Panel title={application.content.storeName || 'Untitled boutique'} aside={<Badge tone={copy.tone}>{copy.label}</Badge>}>
        <p>{copy.detail}</p>
        <dl className="apply-status__facts">
          <div>
            <dt>Started</dt>
            <dd>{formatDateTime(application.createdAt)}</dd>
          </div>
          {application.submittedAt !== null ? (
            <div>
              <dt>Last submitted</dt>
              <dd>{formatDateTime(application.submittedAt)}</dd>
            </div>
          ) : null}
          {application.decidedAt !== null ? (
            <div>
              <dt>Decided</dt>
              <dd>{formatDateTime(application.decidedAt)}</dd>
            </div>
          ) : null}
          <div>
            <dt>GSTIN</dt>
            <dd>{application.content.gstin === '' ? 'Not given' : application.content.gstin} · Not verified</dd>
          </div>
          <div>
            <dt>Map location</dt>
            <dd>Not verified</dd>
          </div>
        </dl>
        <StatusActions application={application} />
      </Panel>

      {feedback !== null ? (
        <Panel title="Message from the MYOON team">
          <p>{feedback.message}</p>
          {feedback.fieldIssues.length > 0 ? (
            <ul className="apply-feedback">
              {feedback.fieldIssues.map((issue) => (
                <li key={issue.field}>
                  <strong>{FEEDBACK_FIELD_LABELS[issue.field]}:</strong> {issue.message}{' '}
                  {application.status === 'changes_requested' ? (
                    <ButtonLink to={`/apply?step=${stepOfField(issue.field)}`} variant="ghost" size="sm">
                      Fix {FEEDBACK_FIELD_LABELS[issue.field].toLowerCase()}
                    </ButtonLink>
                  ) : null}
                </li>
              ))}
            </ul>
          ) : null}
        </Panel>
      ) : null}

      {application.status === 'approved' ? (
        <Panel title="Your store">
          {store !== undefined ? (
            <>
              <p>
                <strong>{store.storeName}</strong> was created from this application. Its store status is{' '}
                <Badge tone="warn">{STORE_STATUS_LABELS[store.storeStatus]}</Badge>, which is separate from the
                application: customers see the store only after MYOON approves the store itself.
              </p>
              <div className="apply-actions">
                <ButtonLink to={`/s/${store.storeId}`}>Open {store.storeName}</ButtonLink>
              </div>
            </>
          ) : (
            <p>
              In the live system, approval creates your store and makes you its owner.
              {import.meta.env.PROD && import.meta.env.MODE !== 'fixtures'
                ? null
                : ' This preview does not create stores or memberships. Sign in as “Newly approved boutique owner” to see that state.'}
            </p>
          )}
        </Panel>
      ) : null}

      <Panel title="History">
        <ol className="apply-history">
          {[...application.history].reverse().map((entry) => (
            <li key={entry.id}>
              <span className="apply-history__title">{APPLICATION_STATUS_COPY[entry.status].label}</span>
              <span className="apply-history__meta">
                {ACTOR_LABELS[entry.actor]} · <time dateTime={entry.at}>{formatDateTime(entry.at)}</time>
              </span>
              {entry.note !== null ? <span className="apply-history__note">{entry.note}</span> : null}
            </li>
          ))}
        </ol>
      </Panel>
    </div>
  );
}

function StatusActions({ application }: { application: SellerApplication }) {
  const [confirming, setConfirming] = useState(false);
  switch (application.status) {
    case 'draft':
      return (
        <div className="apply-actions">
          <ButtonLink to="/apply">Continue application</ButtonLink>
          <Button variant="ghost" onClick={() => { setConfirming(true); }}>Withdraw</Button>
          {confirming ? <WithdrawDialog application={application} onClose={() => { setConfirming(false); }} /> : null}
        </div>
      );
    case 'changes_requested':
      return (
        <div className="apply-actions">
          <ButtonLink to="/apply">Make changes</ButtonLink>
          <Button variant="ghost" onClick={() => { setConfirming(true); }}>Withdraw</Button>
          {confirming ? <WithdrawDialog application={application} onClose={() => { setConfirming(false); }} /> : null}
        </div>
      );
    case 'submitted':
      return (
        <div className="apply-actions">
          <Button variant="secondary" onClick={() => { setConfirming(true); }}>Withdraw application</Button>
          {confirming ? <WithdrawDialog application={application} onClose={() => { setConfirming(false); }} /> : null}
        </div>
      );
    case 'rejected':
    case 'withdrawn':
      return (
        <div className="apply-actions">
          <ButtonLink to="/apply?new=1">Start a new application</ButtonLink>
        </div>
      );
    case 'approved':
      return null;
  }
}

export function WithdrawDialog({ application, onClose }: { application: SellerApplication; onClose: () => void }) {
  const withdraw = useWithdrawApplication();
  const [reason, setReason] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [requestId, setRequestId] = useState(newApplicationRequestId);
  const dialogRef = useRef<HTMLDivElement>(null);
  const close = () => {
    if (!withdraw.isPending) onClose();
  };
  useDialogFocus(dialogRef, close);

  const confirm = () => {
    withdraw.mutate(
      { applicationId: application.applicationId, expectedRevision: application.revision, reason: reason.trim() === '' ? null : reason.trim(), requestId },
      {
        onSuccess: onClose,
        onError: (err) => {
          const view = describeApplicationError(err);
          if (view.final) setRequestId(newApplicationRequestId());
          setError(view.message);
        },
      },
    );
  };

  return (
    <div
      className="modal-backdrop"
      onClick={(event) => {
        if (event.target === event.currentTarget) close();
      }}
    >
      <div ref={dialogRef} className="modal" role="dialog" aria-modal="true" aria-labelledby="withdraw-title">
        <div className="modal__header">
          <h2 id="withdraw-title" className="modal__title">
            Withdraw this application?
          </h2>
          <button type="button" className="modal__close" aria-label="Close" onClick={close} disabled={withdraw.isPending}>
            ✕
          </button>
        </div>
        {error !== null ? (
          <div className="alert alert--critical" role="alert">
            <p>{error}</p>
          </div>
        ) : null}
        <form
          className="modal__body"
          noValidate
          onSubmit={(event) => {
            event.preventDefault();
            confirm();
          }}
        >
          <p>The MYOON team stops reviewing it. You can start a new application later.</p>
          <TextAreaField
            label="Reason"
            labelNote="optional"
            rows={3}
            maxLength={500}
            value={reason}
            onChange={(event) => {
              setReason(event.target.value);
            }}
          />
          <div className="modal__actions">
            <Button variant="secondary" onClick={close} disabled={withdraw.isPending}>
              Keep application
            </Button>
            <Button type="submit" variant="danger" disabled={withdraw.isPending}>
              {withdraw.isPending ? 'Withdrawing…' : 'Withdraw application'}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
