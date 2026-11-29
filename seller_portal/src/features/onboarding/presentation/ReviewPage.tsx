import { useRef, useState } from 'react';
import { Link, useNavigate } from 'react-router';
import { useQuery } from '@tanstack/react-query';
import { EDITABLE_APPLICATION_STATUSES, isRepositoryError, type SellerAgreement, type SellerApplication } from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { useRequiredSession } from '../../../app/session-context';
import { Icon } from '../../../shared/ui/Icon';
import { newApplicationRequestId, useEditableApplication, useSubmitApplication } from '../application-queries';
import { buildReview, type ReviewGroup } from '../review';
import { useSavedDetails } from '../review-queries';
import { describeApplicationError } from './application-labels';
import { ErrorCard, LoadingCard, LockedCard, OnboardingShell, Progress } from './OnboardingFrame';
// Screen 3's styles supply the Back button; Screen 5's the quiet information line.
import '../../../shared/styles/store-profile.css';
import '../../../shared/styles/bank-payouts.css';
import '../../../shared/styles/review.css';

const CURRENT_STEP = 6;
const PREVIOUS_SCREEN = '/onboarding/bank';

/**
 * `/onboarding/review` — Screen 6 of the seven-screen seller onboarding. Submit stays disabled unless a
 * seller agreement is published (Step 03B, D8) and the applicant explicitly accepts that version.
 */
export function ReviewPage() {
  const session = useRequiredSession();
  const { agreements, bankDetails } = useRepositories();
  const applicationQuery = useEditableApplication();
  // No agreement (or none readable) keeps Submit disabled, exactly as approved.
  const agreementQuery = useQuery({ queryKey: ['seller-agreement'], queryFn: () => agreements.current(), retry: false });
  const [taxQuery, storeQuery, locationQuery, bankQuery] = useSavedDetails();
  const queries = [applicationQuery, taxQuery, storeQuery, locationQuery, bankQuery];

  let body;
  if (queries.some((query) => query.isPending) || agreementQuery.isPending) {
    body = <LoadingCard />;
  } else if (queries.some((query) => query.isError)) {
    const error = queries.find((query) => query.isError)?.error;
    body = (
      <ErrorCard
        message={
          isRepositoryError(error) && error.kind === 'not_configured'
            ? 'Your application can’t be reviewed in this build yet.'
            : describeApplicationError(error).message
        }
        onRetry={() => {
          for (const query of queries) void query.refetch();
        }}
      />
    );
  } else if (applicationQuery.data != null && !(EDITABLE_APPLICATION_STATUSES as readonly string[]).includes(applicationQuery.data.status)) {
    body = <LockedCard title="Review your application" />;
  } else {
    body = (
      <ReviewForm
        application={applicationQuery.data ?? null}
        agreement={agreementQuery.data ?? null}
        groups={buildReview({
          application: applicationQuery.data ?? null,
          taxIdentity: taxQuery.data ?? null,
          storeProfile: storeQuery.data ?? null,
          storeLocation: locationQuery.data ?? null,
          bankDetails: bankQuery.data ?? null,
          bankDeferred: bankDetails.collection === 'after_approval',
          accountLabel: session.displayLabel,
        })}
      />
    );
  }

  return <OnboardingShell step={CURRENT_STEP}>{body}</OnboardingShell>;
}

function ReviewForm({
  groups,
  application,
  agreement,
}: {
  groups: readonly ReviewGroup[];
  application: SellerApplication | null;
  agreement: SellerAgreement | null;
}) {
  const navigate = useNavigate();
  const submit = useSubmitApplication();
  const [confirmed, setConfirmed] = useState(false);
  const [accepted, setAccepted] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  const inFlight = useRef(false);
  const incomplete = groups.filter((group) => !group.complete);
  const missingText = incomplete.map((group) => group.title).join(', ');
  const canSubmit = agreement !== null && application !== null && incomplete.length === 0 && confirmed && accepted && !submit.isPending;

  const onSubmit = () => {
    if (!canSubmit || inFlight.current) return;
    inFlight.current = true;
    setProblem(null);
    submit
      .mutateAsync({
        applicationId: application.applicationId,
        expectedRevision: application.revision,
        requestId: newApplicationRequestId(),
        agreementVersion: agreement.version,
      })
      .then(() => navigate('/onboarding/status'))
      .catch((error: unknown) => {
        setProblem(describeApplicationError(error).message);
      })
      .finally(() => {
        inFlight.current = false;
      });
  };

  return (
    <section className="bt-card" aria-labelledby="rv-title">
      <h1 className="bt-title" id="rv-title">
        Review your application
      </h1>
      <Progress step={CURRENT_STEP} />
      <p className="bt-lede">Check your details before submitting your seller application to MYOON.</p>

      {problem !== null ? (
        <div className="bt-alert" role="alert">
          <Icon name="alert" size={18} />
          <p>{problem}</p>
        </div>
      ) : null}

      {/* Not a form: there is nothing to submit until approved terms and a submission backend exist. */}
      <div className="bt-form">
        <div className="bt-branch">
          <h2 className="bt-branch__title">Your application details</h2>
          <p className="bt-branch__desc">Review the information you&rsquo;ve provided.</p>
          {incomplete.length > 0 ? (
            <p className="rv-missing">
              <Icon name="alert" size={18} />
              <span>Some details are missing: {missingText}. Use Edit to add them.</span>
            </p>
          ) : null}

          <div className="rv-groups">
            {groups.map((group) => (
              <section key={group.id} className="rv-group" aria-labelledby={`rv-${group.id}`}>
                <div className="rv-group__top">
                  <h3 className="rv-group__title" id={`rv-${group.id}`}>
                    {group.title}
                  </h3>
                  {group.complete ? null : <span className="rv-group__state">Details missing</span>}
                  {group.editTo === null ? null : (
                    <Link className="bt-link rv-group__edit" to={group.editTo}>
                      Edit <span className="visually-hidden">{group.title.toLowerCase()}</span>
                    </Link>
                  )}
                </div>
                <dl className="rv-rows">
                  {group.rows.map((item) => (
                    <div className="rv-row" key={item.label}>
                      <dt>{item.label}</dt>
                      <dd className={item.missing === undefined ? undefined : 'rv-row__missing'}>
                        {item.missing ?? item.lines.map((line) => <span key={line}>{line}</span>)}
                      </dd>
                    </div>
                  ))}
                </dl>
              </section>
            ))}
          </div>
        </div>

        <div className="bt-branch">
          <h2 className="bt-branch__title">Seller agreement</h2>
          <p className="bt-branch__desc">Review the terms that will apply to selling on MYOON.</p>
          {agreement === null ? (
            <div className="bk-info rv-notice">
              <Icon name="info" size={18} />
              <div>
                <h3 className="rv-notice__title">Seller terms are being finalized</h3>
                <p>The seller agreement and applicable fees will be available for review before applications can be submitted.</p>
              </div>
            </div>
          ) : (
            <>
              {agreement.isTemporary ? (
                <div className="bk-info rv-notice">
                  <Icon name="alert" size={18} />
                  <div>
                    <h3 className="rv-notice__title">Temporary test agreement</h3>
                    <p>This text is for local testing only. It is not MYOON&rsquo;s seller agreement and has no legal effect.</p>
                  </div>
                </div>
              ) : null}
              <h3 className="rv-notice__title" id="rv-agreement-title">
                {agreement.title} (version {agreement.version})
              </h3>
              <p className="rv-agreement" tabIndex={0} role="region" aria-labelledby="rv-agreement-title">
                {agreement.body}
              </p>
              <div className="rv-confirm">
                <label className="rv-confirm__label" htmlFor="rv-accept">
                  <input
                    id="rv-accept"
                    type="checkbox"
                    checked={accepted}
                    onChange={(event) => {
                      setAccepted(event.target.checked);
                    }}
                  />
                  <span>I have read and accept the seller agreement (version {agreement.version}).</span>
                </label>
              </div>
            </>
          )}
        </div>

        <div className="bt-branch">
          <h2 className="bt-branch__title">Fees and payouts</h2>
          <p className="rv-text">Commission, applicable fees, and payout terms will be provided before you accept the seller agreement.</p>
        </div>

        <div className="bt-branch">
          <h2 className="bt-branch__title">Confirmation</h2>
          <div className="rv-confirm">
            <label className="rv-confirm__label" htmlFor="rv-confirm">
              <input
                id="rv-confirm"
                type="checkbox"
                checked={confirmed}
                aria-describedby="rv-confirm-hint"
                onChange={(event) => {
                  setConfirmed(event.target.checked);
                }}
              />
              <span>I confirm that the information I provided is accurate.</span>
            </label>
            <p className="bt-field__hint" id="rv-confirm-hint">
              {agreement === null ? 'This is not acceptance of the seller agreement.' : 'You accept the seller agreement separately above.'}
            </p>
          </div>
        </div>

        <div className="bt-actions">
          <button
            type="button"
            className="bt-btn rv-submit"
            disabled={!canSubmit}
            aria-busy={submit.isPending || undefined}
            aria-describedby="rv-submit-note"
            onClick={onSubmit}
          >
            {submit.isPending ? <span className="bt-spinner" aria-hidden="true" /> : null}
            <span>{submit.isPending ? 'Submitting' : 'Submit application'}</span>
          </button>
          <Link className="bt-btn bt-btn--secondary sp-back" to={PREVIOUS_SCREEN}>
            Back
          </Link>
          <span className="bt-actions__rule" aria-hidden="true" />
          <p className="bt-actions__note" id="rv-submit-note">
            {agreement === null
              ? 'Submission opens once the seller agreement and fees are published.'
              : 'MYOON reviews your application before your store can open. Submitting does not open your store.'}
          </p>
        </div>
      </div>
    </section>
  );
}
