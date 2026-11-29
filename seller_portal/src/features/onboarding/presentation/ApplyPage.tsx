import { useEffect, useRef, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router';
import {
  APPLICATION_STEPS,
  EMPTY_APPLICATION_CONTENT,
  applicationContentIssues,
  isEditableApplication,
  type ApplicationContent,
  type ApplicationField,
  type ApplicationIssue,
  type ApplicationStepId,
  type SellerApplication,
} from '@myoon/contracts';
import { useRequiredSession } from '../../../app/session-context';
import { formatDateTime } from '../../../shared/lib/format';
import { Badge } from '../../../shared/ui/Badge';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { ErrorState, LoadingState } from '../../../shared/ui/States';
import { useSellerContextQuery } from '../../stores/context-queries';
import { newApplicationRequestId, useApplication, useSaveApplication, useSubmitApplication } from '../application-queries';
import {
  APPLICATION_STATUS_COPY,
  BUSINESS_TYPE_LABELS,
  FASHION_GROUP_LABELS,
  FEEDBACK_FIELD_LABELS,
  FIELD_LABELS,
  TAXPAYER_LABELS,
  describeApplicationError,
  focusField,
  stateName,
} from './application-labels';
import { BoutiqueStep, BrandingStep, BusinessStep, ContactStep, type FieldErrors } from './ApplicationStepFields';
import { ApplicantLayout } from './ApplicantLayout';
import { ApplicationFixtureNote } from './ApplicationFixtureNote';

const STEP_IDS = APPLICATION_STEPS.map((s) => s.id);

function issuesForStep(content: ApplicationContent, step: ApplicationStepId): ApplicationIssue[] {
  return applicationContentIssues(content, 'submit').filter((issue) => issue.step === step);
}

function firstIncompleteStep(content: ApplicationContent): ApplicationStepId {
  const issues = applicationContentIssues(content, 'submit');
  return STEP_IDS.find((step) => step !== 'review' && issues.some((i) => i.step === step)) ?? 'review';
}

const toErrors = (issues: ApplicationIssue[]): FieldErrors =>
  issues.reduce<FieldErrors>((acc, issue) => (acc[issue.field] === undefined ? { ...acc, [issue.field]: issue.message } : acc), {});

/** `/apply`: the signed-in user's own application, as a five-step form. */
export function ApplyPage() {
  const session = useRequiredSession();
  const context = useSellerContextQuery(session.userId);
  const application = useApplication();
  const [params] = useSearchParams();
  // Bumped only by "Load the latest saved version": the form keeps unsaved edits across background re-reads.
  const [reloadToken, setReloadToken] = useState(0);

  if (context.isPending || application.isPending) {
    return (
      <ApplicantLayout>
        <LoadingState label="Loading your application" />
      </ApplicantLayout>
    );
  }
  if (context.isError || application.isError) {
    return (
      <ApplicantLayout>
        <PageHeader title="Apply to sell on MYOON" />
        <ErrorState
          error={context.error ?? application.error}
          onRetry={() => {
            void context.refetch();
            void application.refetch();
          }}
        />
      </ApplicantLayout>
    );
  }

  const memberships = context.data.memberships.filter((m) => m.isActive);
  if (memberships.length > 0) {
    return (
      <ApplicantLayout>
        <PageHeader title="Apply to sell on MYOON" />
        <Panel>
          <p>
            <strong>This account already manages {memberships.length === 1 ? 'a store' : 'stores'} on MYOON.</strong>{' '}
            Applications are for accounts that do not have a store yet. Opening another store is handled by MYOON
            support in this preview.
          </p>
          <div className="apply-actions">
            <ButtonLink to="/">Go to your {memberships.length === 1 ? 'store' : 'stores'}</ButtonLink>
          </div>
        </Panel>
      </ApplicantLayout>
    );
  }

  const current = application.data;
  const startNew = params.get('new') === '1' && current !== null && (current.status === 'rejected' || current.status === 'withdrawn');
  if (current !== null && !isEditableApplication(current.status) && !startNew) {
    const copy = APPLICATION_STATUS_COPY[current.status];
    return (
      <ApplicantLayout>
        <PageHeader title="Apply to sell on MYOON" />
        <Panel title={current.content.storeName || 'Your application'} aside={<Badge tone={copy.tone}>{copy.label}</Badge>}>
          <p>{copy.detail}</p>
          <div className="apply-actions">
            <ButtonLink to="/apply/status">See application status</ButtonLink>
            {current.status === 'rejected' || current.status === 'withdrawn' ? (
              <ButtonLink to="/apply?new=1" variant="secondary">
                Start a new application
              </ButtonLink>
            ) : null}
          </div>
        </Panel>
      </ApplicantLayout>
    );
  }

  const base = startNew ? null : current;
  return (
    <ApplicantLayout>
      <ApplicationWizard
        key={reloadToken}
        application={base}
        onReload={async () => {
          await application.refetch();
          setReloadToken((token) => token + 1);
        }}
      />
    </ApplicantLayout>
  );
}

type SummaryMode = 'draft' | 'submit';

function ApplicationWizard({ application: given, onReload }: { application: SellerApplication | null; onReload: () => Promise<unknown> }) {
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  // Edits may only ever attach to an editable record; a rejected or withdrawn one starts afresh (H1).
  const application = given !== null && isEditableApplication(given.status) ? given : null;
  const initial = application?.content ?? EMPTY_APPLICATION_CONTENT;
  const [content, setContent] = useState<ApplicationContent>(initial);
  const [saved, setSaved] = useState<{ id: string | null; revision: number | null; content: ApplicationContent; at: string | null }>({
    id: application?.applicationId ?? null,
    revision: application?.revision ?? null,
    content: initial,
    at: application?.updatedAt ?? null,
  });
  const [summary, setSummary] = useState<ApplicationIssue[]>([]);
  const [summaryMode, setSummaryMode] = useState<SummaryMode>('submit');
  // Bumped on each failed validation, so the summary takes focus then, not on every keystroke.
  const [summaryAttempt, setSummaryAttempt] = useState(0);
  const [notice, setNotice] = useState<{ tone: 'success' | 'critical' | 'warning'; text: string } | null>(null);
  const [conflict, setConflict] = useState(false);
  const requestIds = useRef(new Map<string, string>());
  const save = useSaveApplication();
  const submit = useSubmitApplication();
  const headingRef = useRef<HTMLHeadingElement>(null);
  const summaryRef = useRef<HTMLDivElement>(null);
  const firstRender = useRef(true);
  /** Field to focus after the next step change (an error-summary link), instead of the heading (M3). */
  const pendingFocus = useRef<ApplicationField | null>(null);

  const requested = params.get('step');
  const step: ApplicationStepId = (STEP_IDS as readonly string[]).includes(requested ?? '')
    ? (requested as ApplicationStepId)
    : firstIncompleteStep(initial);
  const stepIndex = STEP_IDS.indexOf(step);
  const stepInfo = APPLICATION_STEPS[stepIndex] ?? APPLICATION_STEPS[0];
  const dirty = JSON.stringify(content) !== JSON.stringify(saved.content);
  const busy = save.isPending || submit.isPending;
  const allIssues = applicationContentIssues(content, 'submit');
  const errors = toErrors(summary);

  // After a step change, focus the field an error link asked for; otherwise the step heading.
  // One effect decides, so the two never compete (M3). Nothing moves on first load.
  useEffect(() => {
    if (firstRender.current) {
      firstRender.current = false;
      return;
    }
    const field = pendingFocus.current;
    pendingFocus.current = null;
    if (field !== null) focusField(field);
    else headingRef.current?.focus();
  }, [step]);

  useEffect(() => {
    if (summaryAttempt > 0) summaryRef.current?.focus();
  }, [summaryAttempt]);

  const showSummary = (issues: ApplicationIssue[], mode: SummaryMode) => {
    setSummary(issues);
    setSummaryMode(mode);
    setSummaryAttempt((n) => n + 1);
  };

  /**
   * Step navigation. Keeps every other query parameter, including `new=1`, so a new
   * application after a rejection or withdrawal stays new on every step (H1).
   * Ordinary navigation clears the summary; an error-summary link keeps it (M3).
   */
  const goTo = (next: ApplicationStepId, options: { keepSummary?: boolean } = {}) => {
    if (options.keepSummary !== true) setSummary([]);
    const nextParams = new URLSearchParams(params);
    nextParams.set('step', next);
    setParams(nextParams);
  };

  const openIssue = (issue: ApplicationIssue) => {
    if (issue.step === step) {
      focusField(issue.field);
      return;
    }
    pendingFocus.current = issue.field;
    goTo(issue.step, { keepSummary: true });
  };

  /** Same payload → same request id, so a retried save can never apply twice. */
  const requestIdFor = (key: string) => {
    const existing = requestIds.current.get(key);
    if (existing !== undefined) return existing;
    const id = newApplicationRequestId();
    requestIds.current.set(key, id);
    return id;
  };

  const onError = (error: unknown) => {
    const view = describeApplicationError(error);
    if (view.final) requestIds.current.clear();
    if (view.conflict) setConflict(true);
    setNotice({ tone: view.conflict ? 'warning' : 'critical', text: view.message });
  };

  async function persist(): Promise<SellerApplication | null> {
    const formatIssues = applicationContentIssues(content, 'draft');
    if (formatIssues.length > 0) {
      showSummary(formatIssues, 'draft');
      return null;
    }
    const key = JSON.stringify(['save', saved.id, saved.revision, content]);
    try {
      const result = await save.mutateAsync({
        applicationId: saved.id,
        expectedRevision: saved.revision,
        content,
        requestId: requestIdFor(key),
      });
      requestIds.current.clear();
      setSaved({ id: result.applicationId, revision: result.revision, content: result.content, at: result.updatedAt });
      setContent(result.content);
      return result;
    } catch (error) {
      onError(error);
      return null;
    }
  }

  const onSaveDraft = async () => {
    setNotice(null);
    const result = await persist();
    if (result !== null) setNotice({ tone: 'success', text: `Draft saved at ${formatDateTime(result.updatedAt)}.` });
  };

  const onNext = () => {
    const issues = issuesForStep(content, step);
    if (issues.length > 0) {
      showSummary(issues, 'submit');
      return;
    }
    const next = STEP_IDS[stepIndex + 1];
    if (next !== undefined) goTo(next);
  };

  const onSubmit = async () => {
    setNotice(null);
    if (allIssues.length > 0) {
      showSummary(allIssues, 'submit');
      return;
    }
    const current = dirty || saved.id === null ? await persist() : null;
    const id = current?.applicationId ?? saved.id;
    const revision = current?.revision ?? saved.revision;
    if (id === null || revision === null) return;
    try {
      await submit.mutateAsync({ applicationId: id, expectedRevision: revision, requestId: requestIdFor(JSON.stringify(['submit', id, revision])) });
      requestIds.current.clear();
      await navigate('/apply/status', { state: { flash: 'Application submitted. The MYOON team will review it.' } });
    } catch (error) {
      onError(error);
    }
  };

  /**
   * An edit re-checks the listed problems: one disappears from the summary (and from its field)
   * only when the rule that raised it no longer reports it (M3).
   */
  const update = (patch: Partial<ApplicationContent>) => {
    const next = { ...content, ...patch };
    setContent(next);
    if (summary.length > 0) {
      const still = applicationContentIssues(next, summaryMode);
      setSummary((previous) => previous.filter((issue) => still.some((s) => s.field === issue.field && s.message === issue.message)));
    }
  };

  const status = application?.status ?? 'draft';
  const feedbackFor = (field: ApplicationField) =>
    status === 'changes_requested' ? application?.feedback?.fieldIssues.find((i) => i.field === field)?.message : undefined;
  const stepFeedback = application?.feedback?.fieldIssues.filter((i) => APPLICATION_STEPS.find((s) => s.id === step)?.fields.includes(i.field as never)) ?? [];

  return (
    <>
      <PageHeader
        title="Apply to sell on MYOON"
        lede="Tell us about your boutique. Save a draft at any time; MYOON reviews the application after you submit it."
      />
      <ApplicationFixtureNote />

      <nav className="apply-progress" aria-label="Application steps">
        <ol>
          {APPLICATION_STEPS.map((s, index) => {
            const done = s.id !== 'review' && !allIssues.some((i) => i.step === s.id);
            return (
              <li key={s.id} className={`apply-progress__step${s.id === step ? ' is-current' : ''}${done ? ' is-done' : ''}`}>
                <button type="button" onClick={() => { goTo(s.id); }} aria-current={s.id === step ? 'step' : undefined}>
                  <span className="apply-progress__index" aria-hidden="true">
                    {done && s.id !== step ? '✓' : index + 1}
                  </span>
                  <span className="apply-progress__title">{s.title}</span>
                  <span className="visually-hidden">{done ? ' (complete)' : ''}</span>
                </button>
              </li>
            );
          })}
        </ol>
        <p className="apply-progress__count">
          Step {stepIndex + 1} of {APPLICATION_STEPS.length}
        </p>
      </nav>

      {status === 'changes_requested' && application?.feedback !== null && application?.feedback !== undefined ? (
        <div className="alert alert--warning" role="note">
          <p>
            <strong>Changes requested:</strong> {application.feedback.message}
          </p>
        </div>
      ) : null}

      <div aria-live="polite">
        {notice !== null ? (
          <div className={`alert alert--${notice.tone}`} role={notice.tone === 'success' ? 'status' : 'alert'}>
            <p>{notice.text}</p>
            {conflict ? (
              <Button
                variant="secondary"
                size="sm"
                onClick={() => {
                  void onReload();
                }}
              >
                Load the latest saved version
              </Button>
            ) : null}
          </div>
        ) : null}
      </div>

      {summary.length > 0 ? (
        <div className="error-summary" role="alert" tabIndex={-1} ref={summaryRef} aria-labelledby="apply-summary-title">
          <p id="apply-summary-title" className="error-summary__title">
            {summary.length === 1 ? 'Fix 1 thing before continuing' : `Fix ${String(summary.length)} things before continuing`}
          </p>
          <ul>
            {summary.map((issue) => (
              <li key={`${issue.field}-${issue.message}`}>
                <button
                  type="button"
                  className="error-summary__link"
                  onClick={() => {
                    openIssue(issue);
                  }}
                >
                  {FEEDBACK_FIELD_LABELS[issue.field]}: {issue.message}
                </button>
              </li>
            ))}
          </ul>
        </div>
      ) : null}

      <form
        className="panel apply-step"
        noValidate
        onSubmit={(event) => {
          event.preventDefault();
          if (step === 'review') void onSubmit();
          else onNext();
        }}
        aria-labelledby="apply-step-title"
      >
        <h2 id="apply-step-title" className="apply-step__title" tabIndex={-1} ref={headingRef}>
          {stepInfo.title}
        </h2>
        {stepFeedback.length > 0 ? (
          <ul className="apply-feedback" aria-label="Corrections asked for on this step">
            {stepFeedback.map((issue) => (
              <li key={issue.field}>
                <strong>{FEEDBACK_FIELD_LABELS[issue.field]}:</strong> {issue.message}
              </li>
            ))}
          </ul>
        ) : null}

        {step === 'boutique' && <BoutiqueStep content={content} errors={errors} onChange={update} />}
        {step === 'contact' && <ContactStep content={content} errors={errors} onChange={update} />}
        {step === 'business' && <BusinessStep content={content} errors={errors} onChange={update} />}
        {step === 'branding' && <BrandingStep content={content} errors={errors} onChange={update} />}
        {step === 'review' && (
          <ReviewStep
            content={content}
            issues={allIssues}
            error={errors.declarationAccepted}
            feedbackFor={feedbackFor}
            onEdit={goTo}
            onChange={update}
          />
        )}

        <div className="apply-actions apply-actions--bar">
          <Button
            variant="secondary"
            disabled={stepIndex === 0 || busy}
            onClick={() => {
              const previous = STEP_IDS[stepIndex - 1];
              if (previous !== undefined) goTo(previous);
            }}
          >
            Back
          </Button>
          <Button
            variant="ghost"
            disabled={busy}
            onClick={() => {
              void onSaveDraft();
            }}
          >
            {save.isPending && !submit.isPending ? 'Saving…' : 'Save draft'}
          </Button>
          <Button type="submit" disabled={busy}>
            {step === 'review' ? (submit.isPending ? 'Submitting…' : status === 'changes_requested' ? 'Resubmit application' : 'Submit application') : 'Next'}
          </Button>
        </div>
        <p className="apply-saved" aria-live="polite">
          {dirty ? 'You have unsaved changes.' : saved.at !== null ? `All changes saved (${formatDateTime(saved.at)}).` : 'Not saved yet.'}
        </p>
      </form>
      <p className="apply-footer">
        <Link to="/apply/status">Application status</Link>
      </p>
    </>
  );
}

function ReviewStep({
  content,
  issues,
  error,
  feedbackFor,
  onEdit,
  onChange,
}: {
  content: ApplicationContent;
  issues: ApplicationIssue[];
  error: string | undefined;
  feedbackFor: (field: ApplicationField) => string | undefined;
  onEdit: (step: ApplicationStepId) => void;
  onChange: (patch: Partial<ApplicationContent>) => void;
}) {
  const value = (field: ApplicationField): string => {
    const v = content[field];
    if (field === 'fashionGroups') return content.fashionGroups.map((g) => FASHION_GROUP_LABELS[g]).join(', ');
    if (field === 'stateCode') return stateName(content.stateCode);
    if (field === 'businessType') return content.businessType === '' ? '' : BUSINESS_TYPE_LABELS[content.businessType];
    if (field === 'taxpayerType') return content.taxpayerType === '' ? '' : TAXPAYER_LABELS[content.taxpayerType];
    if (field === 'logoTone' || field === 'coverTone') return v === null ? 'None yet' : 'Placeholder chosen';
    return typeof v === 'string' ? v : '';
  };
  const missing = issues.filter((i) => i.step !== 'review');
  return (
    <div className="apply-review">
      {missing.length > 0 ? (
        <p className="apply-review__missing">
          {missing.length === 1 ? '1 answer still needs attention.' : `${String(missing.length)} answers still need attention.`} They are marked
          below.
        </p>
      ) : (
        <p>Everything needed is filled in. Check the details, then submit.</p>
      )}
      {APPLICATION_STEPS.filter((s) => s.id !== 'review').map((s) => (
        <section key={s.id} className="apply-review__section" aria-labelledby={`review-${s.id}`}>
          <div className="apply-review__head">
            <h3 id={`review-${s.id}`}>{s.title}</h3>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => {
                onEdit(s.id);
              }}
              aria-label={`Edit ${s.title}`}
            >
              Edit
            </Button>
          </div>
          <dl>
            {(s.fields as readonly ApplicationField[]).map((field) => {
              const issue = issues.find((i) => i.field === field);
              const reviewer = feedbackFor(field);
              return (
                <div key={field} className={issue !== undefined ? 'has-issue' : undefined}>
                  <dt>{FIELD_LABELS[field]}</dt>
                  <dd>
                    {value(field) === '' ? <span className="muted">Not answered</span> : value(field)}
                    {field === 'gstin' && content.gstin !== '' ? (
                      <>
                        {' '}
                        <Badge tone="muted">Not verified</Badge>
                      </>
                    ) : null}
                    {issue !== undefined ? <span className="field__error">{issue.message}</span> : null}
                    {reviewer !== undefined ? <span className="apply-review__reviewer">MYOON asked: {reviewer}</span> : null}
                  </dd>
                </div>
              );
            })}
          </dl>
        </section>
      ))}
      <label className="apply-declaration">
        <input
          type="checkbox"
          name="declarationAccepted"
          checked={content.declarationAccepted}
          aria-invalid={error !== undefined}
          onChange={(event) => {
            onChange({ declarationAccepted: event.target.checked });
          }}
        />
        <span>I confirm these details are correct and that I am allowed to apply for this business.</span>
      </label>
      {error !== undefined ? <p className="field__error">{error}</p> : null}
      <p className="field__hint">
        After you submit, the MYOON team reviews the application. Your GSTIN, documents and map location are checked by
        MYOON; nothing you enter is shown as verified.
      </p>
    </div>
  );
}
