import { useState } from 'react';
import { Link } from 'react-router';
import { useQuery } from '@tanstack/react-query';
import { isRepositoryError, type SellerApplication, type SellerContext } from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { useRequiredSession } from '../../../app/session-context';
import { formatDateTime } from '../../../shared/lib/format';
import { STORE_STATUS_LABELS } from '../../../shared/lib/labels';
import { Icon } from '../../../shared/ui/Icon';
import { useSellerContextQuery } from '../../stores/context-queries';
import { useApplication } from '../application-queries';
import { completedSteps, fixLinkFor, hasBeenSubmitted, REVIEW_AREAS, statusView, storeReadyActions } from '../getting-started';
import { ONBOARDING_STEPS } from '../onboarding-frame';
import { buildReview } from '../review';
import { useSavedDetails } from '../review-queries';
import { APPLICATION_STATUS_COPY, FEEDBACK_FIELD_LABELS } from './application-labels';
import { WithdrawDialog } from './ApplicationStatusPage';
import { GettingStartedDevPanel } from './GettingStartedDevPanel';
import { ErrorCard, LoadingCard, OnboardingShell, Progress } from './OnboardingFrame';
// Screen 6's summary rows and Screen 5's quiet information line.
import '../../../shared/styles/bank-payouts.css';
import '../../../shared/styles/review.css';
import '../../../shared/styles/getting-started.css';

const CURRENT_STEP = 7;

/** Progress for the rail and the bar. Before a submission no step is current and nothing is assumed. */
interface StepProgress {
  readonly step: number | null;
  readonly completed: readonly number[];
}

/**
 * `/onboarding/status` — Screen 7 of the seven-screen seller onboarding. Read-only: it shows the
 * application record and seller context as they are, and links only to routes that apply their
 * own guards. It never submits, decides or activates anything.
 */
export function GettingStartedPage() {
  const session = useRequiredSession();
  const { fixtureControls } = useRepositories();
  const applicationQuery = useApplication();
  const contextQuery = useSellerContextQuery(session.userId);
  // Only a draft needs Screens 2–5's details, to show which steps are complete.
  const isDraft = applicationQuery.data?.status === 'draft';
  const details = useSavedDetails(isDraft);
  const queries = [applicationQuery, contextQuery, ...(isDraft ? details : [])];

  let body;
  // Unknown until loaded: only the account step is certain.
  let progress: StepProgress = { step: null, completed: [1] };
  if (queries.some((query) => query.isPending)) {
    body = <LoadingCard />;
  } else if (queries.some((query) => query.isError)) {
    const error = queries.find((query) => query.isError)?.error;
    body = (
      <ErrorCard
        message={
          isRepositoryError(error) && error.kind === 'not_configured'
            ? 'Your application status isn’t available in this build yet.'
            : 'Your application status couldn’t be loaded. Check your connection and try again.'
        }
        onRetry={() => {
          for (const query of queries) void query.refetch();
        }}
      />
    );
  } else {
    const application = applicationQuery.data ?? null;
    const [tax, store, location, bank] = details;
    const groups = isDraft
      ? buildReview({
          application,
          taxIdentity: tax.data ?? null,
          storeProfile: store.data ?? null,
          storeLocation: location.data ?? null,
          bankDetails: bank.data ?? null,
          accountLabel: session.displayLabel,
        })
      : null;
    progress = { step: hasBeenSubmitted(application) ? CURRENT_STEP : null, completed: completedSteps(application, groups) };
    body =
      contextQuery.data === undefined ? null : (
        <StatusCard application={application} context={contextQuery.data} progress={progress} email={session.displayLabel} />
      );
  }

  return (
    <OnboardingShell
      step={progress.step}
      completed={progress.completed}
      devPanel={
        fixtureControls !== null && (!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') ? (
          <GettingStartedDevPanel personas={fixtureControls.personas} />
        ) : null
      }
    >
      {body}
    </OnboardingShell>
  );
}

function StatusCard({ application, context, progress, email }: { application: SellerApplication | null; context: SellerContext; progress: StepProgress; email: string }) {
  const { mode, agreements } = useRepositories();
  // Same query as Screen 6: the "not available yet" line shows only while no agreement is published.
  const agreementQuery = useQuery({ queryKey: ['seller-agreement'], queryFn: () => agreements.current(), retry: false });
  const [withdrawing, setWithdrawing] = useState(false);
  const status = application?.status ?? null;
  const view = statusView(status);
  // Approval creates a store; access to it is the membership, checked again by /s/:storeId.
  const store =
    application?.status === 'approved' && application.resultingStoreId !== null
      ? context.memberships.find((membership) => membership.isActive && membership.storeId === application.resultingStoreId)
      : undefined;
  const actions = store === undefined ? [] : storeReadyActions(store);
  const feedback = application?.feedback ?? null;

  return (
    <section className="bt-card" aria-labelledby="gs-title">
      <h1 className="bt-title" id="gs-title">
        Your seller application
      </h1>
      {progress.step === null ? (
        <Progress
          step={null}
          completed={progress.completed}
          label="Application status"
          detail={`${String(progress.completed.length)} of ${String(ONBOARDING_STEPS.length)} steps completed`}
        />
      ) : (
        <Progress step={progress.step} completed={progress.completed} />
      )}
      <p className="bt-lede">Track your application and see what happens next.</p>

      {/* Same section spacing as Screens 2–6. */}
      <div className="bt-form">
        <div className={`gs-status gs-status--${status ?? 'none'}`}>
          <span className="gs-status__icon" aria-hidden="true">
            <Icon name={view.icon} size={22} />
          </span>
          <div className="gs-status__body">
            <h2 className="gs-status__title">{view.heading}</h2>
            <p className="gs-status__text">{view.description}</p>
            {(status === null || status === 'draft') && agreementQuery.data === null ? (
              <p className="gs-status__text">Submission isn&rsquo;t available yet: the seller agreement and fees are still being finalized.</p>
            ) : null}
            {status === 'approved' && store === undefined ? (
              <p className="gs-status__text">Your store isn&rsquo;t linked to this account yet, so the seller dashboard isn&rsquo;t available.</p>
            ) : null}
            {(!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') && mode === 'fixtures' && application !== null ? (
              <p className="gs-status__preview">Preview: this status comes from synthetic fixture data. No MYOON reviewer has seen it.</p>
            ) : null}
            <StatusAction status={status} storeId={store?.storeId} />
            {status === 'draft' || status === 'submitted' || status === 'changes_requested' ? (
              <button
                type="button"
                className="bt-btn bt-btn--secondary gs-status__action"
                onClick={() => {
                  setWithdrawing(true);
                }}
              >
                Withdraw application
              </button>
            ) : null}
            {withdrawing && application !== null ? (
              <WithdrawDialog
                application={application}
                onClose={() => {
                  setWithdrawing(false);
                }}
              />
            ) : null}
          </div>
        </div>

        {feedback !== null ? (
          <div className="bt-branch">
            <h2 className="bt-branch__title">Message from MYOON</h2>
            <p className="gs-text">{feedback.message}</p>
            {feedback.fieldIssues.length > 0 ? (
              <ul className="gs-issues">
                {feedback.fieldIssues.map((issue) => {
                  const fix = fixLinkFor(issue.field);
                  return (
                    <li key={issue.field} className="gs-issue">
                      <div>
                        <p className="gs-issue__field">{FEEDBACK_FIELD_LABELS[issue.field]}</p>
                        <p className="gs-issue__message">{issue.message}</p>
                      </div>
                      {status === 'changes_requested' ? (
                        <Link className="bt-link gs-issue__edit" to={fix.to}>
                          {fix.label} <span className="visually-hidden">{FEEDBACK_FIELD_LABELS[issue.field].toLowerCase()}</span>
                        </Link>
                      ) : null}
                    </li>
                  );
                })}
              </ul>
            ) : null}
          </div>
        ) : null}

        {application !== null ? (
          <div className="bt-branch">
            <h2 className="bt-branch__title">Application details</h2>
            <dl className="rv-rows">
              <div className="rv-row">
                <dt>Application ID</dt>
                <dd className="gs-id">
                  <span className="gs-id__value">{application.applicationId}</span>
                  <CopyButton value={application.applicationId} />
                </dd>
              </div>
              <Row label="Store name" value={application.content.storeName || 'Not provided'} />
              <Row label="Legal business name" value={application.content.legalName || 'Not provided'} />
              {email.includes('@') ? <Row label="Email" value={email} /> : null}
              <Row label="Status" value={APPLICATION_STATUS_COPY[application.status].label} />
              <Row label="Submitted" value={application.submittedAt === null ? 'Not submitted' : formatDateTime(application.submittedAt)} />
              <Row label="Last updated" value={formatDateTime(application.updatedAt)} />
              {application.decidedAt !== null ? <Row label="Decided" value={formatDateTime(application.decidedAt)} /> : null}
              {store !== undefined ? <Row label="Store status" value={STORE_STATUS_LABELS[store.storeStatus]} /> : null}
            </dl>
            {store !== undefined && store.storeStatus !== 'approved' ? (
              <p className="bk-info">
                <Icon name="info" size={18} />
                <span>Application approval and store activation are separate. Customers see your store only after MYOON approves the store itself.</span>
              </p>
            ) : null}
          </div>
        ) : null}

        {status === 'submitted' ? (
          <div className="bt-branch">
            <h2 className="bt-branch__title">What happens next?</h2>
            <p className="bt-branch__desc">MYOON checks these areas during review. This is the order of review, not live progress.</p>
            <ol className="gs-steps">
              {REVIEW_AREAS.map((area) => (
                <li key={area}>{area}</li>
              ))}
            </ol>
          </div>
        ) : null}

        {actions.length > 0 ? (
          <div className="bt-branch">
            <h2 className="bt-branch__title">Get your store ready</h2>
            <ul className="gs-nav">
              {actions.map((action) => (
                <li key={action.to}>
                  <Link className="gs-nav__row" to={action.to}>
                    <Icon name={action.icon} size={20} className="gs-nav__icon" />
                    <span className="gs-nav__text">{action.label}</span>
                    <Icon name="chevronRight" size={18} className="gs-nav__chevron" />
                  </Link>
                </li>
              ))}
            </ul>
          </div>
        ) : null}
      </div>
    </section>
  );
}

/** Copies the exact identifier and says so in a live region that is always present. */
function CopyButton({ value }: { value: string }) {
  const [message, setMessage] = useState('');
  const copy = async () => {
    try {
      // Throws where the Clipboard API is missing (insecure origins) as well as when it is refused.
      await navigator.clipboard.writeText(value);
      setMessage('Copied');
    } catch {
      setMessage('Couldn’t copy. Select the ID to copy it.');
    }
  };
  return (
    <>
      <button
        type="button"
        className="gs-id__copy"
        aria-label="Copy application ID"
        onClick={() => {
          void copy();
        }}
      >
        <Icon name="copy" size={18} />
      </button>
      <span className="gs-id__status" role="status">
        {message}
      </span>
    </>
  );
}

function StatusAction({ status, storeId }: { status: SellerApplication['status'] | null; storeId: string | undefined }) {
  if (status === null || status === 'draft') {
    return (
      <Link className="bt-btn gs-status__action" to="/onboarding/review">
        Review application
      </Link>
    );
  }
  if (status === 'changes_requested') {
    return (
      <Link className="bt-btn gs-status__action" to="/onboarding/review">
        Review details
      </Link>
    );
  }
  if (status === 'rejected' || status === 'withdrawn') {
    // Step 03D: the old application stays as history; Screen 2 starts a new one.
    return (
      <Link className="bt-btn gs-status__action" to="/onboarding/business">
        Start a new application
      </Link>
    );
  }
  if (status === 'approved' && storeId !== undefined) {
    return (
      <Link className="bt-btn gs-status__action" to={`/s/${storeId}`}>
        Go to seller dashboard
      </Link>
    );
  }
  return null;
}

function Row({ label, value }: { label: string; value: string }) {
  return (
    <div className="rv-row">
      <dt>{label}</dt>
      <dd>{value}</dd>
    </div>
  );
}
