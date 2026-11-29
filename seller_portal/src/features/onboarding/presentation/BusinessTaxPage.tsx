import { useEffect, useRef, useState, type ReactNode, type SyntheticEvent } from 'react';
import { useNavigate } from 'react-router';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  EDITABLE_APPLICATION_STATUSES,
  EMPTY_APPLICATION_CONTENT,
  isRepositoryError,
  type SellerApplication,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { useRequiredSession } from '../../../app/session-context';
import { Icon } from '../../../shared/ui/Icon';
import { newApplicationRequestId, useEditableApplication, useSaveApplication } from '../application-queries';
import {
  FIELD_ORDER,
  GSTIN_LENGTH,
  LEGAL_NAME_MAX,
  answerFromContent,
  applyBusinessTax,
  gstinFormatError,
  gstinStatus,
  gstinVerificationState,
  normaliseId,
  stateOfGstin,
  validateBusinessTax,
  type BusinessTaxErrors,
  type BusinessTaxField,
  type BusinessTaxValues,
  type GstAnswer,
  type VerificationState,
} from '../business-tax';
import { PAN_NAME_MAX, PAN_PATTERN, type SaveTaxIdentityInput, type TaxIdentity } from '../domain/tax-identity-repository';
import { describeApplicationError } from './application-labels';
import { BusinessTaxDevPanel } from './BusinessTaxDevPanel';
import { describedBy } from '../onboarding-frame';
import { ErrorCard, Field, LoadingCard, LockedCard, OnboardingShell, Progress } from './OnboardingFrame';
// The declaration checkbox reuses Screen 6's confirmation style.
import '../../../shared/styles/review.css';

const CURRENT_STEP = 2;
const FIELD_IDS: Record<BusinessTaxField, string> = {
  answer: 'bt-answer-yes',
  gstin: 'bt-gstin',
  legalName: 'bt-legal-name',
  nameAsPerPan: 'bt-pan-name',
  pan: 'bt-pan',
  enrolmentId: 'bt-enrolment',
  declaration: 'bt-declaration',
};

function useTaxIdentity() {
  const { taxIdentity } = useRepositories();
  const session = useRequiredSession();
  return useQuery({ queryKey: ['tax-identity', session.userId], queryFn: () => taxIdentity.get(), retry: false });
}

/** `/onboarding/business` — Screen 2 of the seven-screen seller onboarding. */
export function BusinessTaxPage() {
  const { fixtureControls } = useRepositories();
  const applicationQuery = useEditableApplication();
  const taxQuery = useTaxIdentity();

  let body: ReactNode;
  if (applicationQuery.isPending || taxQuery.isPending) {
    body = <LoadingCard />;
  } else if (applicationQuery.isError || taxQuery.isError) {
    body = (
      <ErrorCard
        message={describeApplicationError(applicationQuery.error ?? taxQuery.error).message}
        onRetry={() => {
          void applicationQuery.refetch();
          void taxQuery.refetch();
        }}
      />
    );
  } else if (applicationQuery.data !== null && !(EDITABLE_APPLICATION_STATUSES as readonly string[]).includes(applicationQuery.data.status)) {
    body = <LockedCard title="Business and tax" />;
  } else {
    body = <BusinessTaxForm application={applicationQuery.data} saved={taxQuery.data} />;
  }

  return (
    <OnboardingShell
      step={CURRENT_STEP}
      devPanel={
        fixtureControls !== null && (!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') ? (
          <BusinessTaxDevPanel values={fixtureControls.taxIdentity} />
        ) : null
      }
    >
      {body}
    </OnboardingShell>
  );
}

/** What happens next, in one line. Only "pending" once a review has really started. */
const GST_REVIEW_NOTE: Readonly<Record<VerificationState, string>> = {
  not_started: 'MYOON will review your GST details after submission.',
  pending: 'MYOON is reviewing your GST details.',
  verified: 'MYOON has verified this GSTIN.',
  failed: 'MYOON could not verify this GSTIN. Check it against your GST certificate.',
};

/**
 * Shown only once an identifier passes its format check. It is not a verification result, so
 * the second part says what MYOON does next instead of claiming anything about the number.
 */
/** `stacked`: for half-width columns, where the note goes on its own line. */
function FormatNote({ id, label, note, stacked = false }: { id: string; label: string; note: string; stacked?: boolean }) {
  return (
    <p className={stacked ? "bt-format bt-format--stacked" : "bt-format"} id={id}>
      <Icon name="info" size={18} />
      <span className="bt-format__ok">{label}</span>
      <span className="bt-format__rule" aria-hidden="true" />
      <span className="bt-format__note">{note}</span>
    </p>
  );
}

interface Problem {
  message: string;
  field: BusinessTaxField | null;
}

function taxProblem(error: unknown): Problem {
  if (isRepositoryError(error)) {
    if (error.code === 'PAN_NOT_SYNTHETIC' || error.code === 'PAN_REQUIRED') return { message: error.message, field: 'pan' };
    if (error.code === 'ENROLMENT_NOT_SYNTHETIC') return { message: error.message, field: 'enrolmentId' };
    if (error.kind === 'not_configured') {
      return { message: 'PAN details cannot be saved in this build yet, so nothing was kept.', field: null };
    }
    if (error.kind === 'invalid') return { message: error.message, field: null };
  }
  return { message: describeApplicationError(error).message, field: null };
}

function BusinessTaxForm({ application, saved }: { application: SellerApplication | null; saved: TaxIdentity | null }) {
  const { taxIdentity } = useRepositories();
  const session = useRequiredSession();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const content = application?.content ?? EMPTY_APPLICATION_CONTENT;

  const [answer, setAnswer] = useState<GstAnswer>(() => answerFromContent(application?.content ?? null));
  const [values, setValues] = useState<BusinessTaxValues>(() => ({
    gstin: content.gstin,
    legalName: content.legalName,
    nameAsPerPan: saved?.nameAsPerPan ?? '',
    pan: '',
    enrolmentId: saved?.enrolmentId ?? '',
  }));
  // Step 03D: only backends that require it supply the declaration wording.
  const declaration = taxIdentity.eligibilityDeclaration;
  const [declared, setDeclared] = useState(() => declaration !== undefined && saved?.eligibilityDeclarationVersion === declaration.version);
  const [errors, setErrors] = useState<BusinessTaxErrors>({});
  const [problem, setProblem] = useState<Problem | null>(null);
  const inFlight = useRef(false);
  /** Fields are disabled while saving, so focus moves only once the form is editable again. */
  const pendingFocus = useRef<BusinessTaxField | null>(null);

  const saveApplication = useSaveApplication();
  const refreshTax = () => queryClient.invalidateQueries({ queryKey: ['tax-identity', session.userId] });
  const saveTax = useMutation({ mutationFn: (input: SaveTaxIdentityInput) => taxIdentity.save(input), onSettled: refreshTax });
  const clearTax = useMutation({ mutationFn: () => taxIdentity.clear(), onSettled: refreshTax });
  const busy = saveApplication.isPending || saveTax.isPending || clearTax.isPending;

  // Runs after every render: the first one where the form is editable again takes the focus.
  useEffect(() => {
    if (busy || pendingFocus.current === null) return;
    document.getElementById(FIELD_IDS[pendingFocus.current])?.focus();
    pendingFocus.current = null;
  });

  const set = (field: keyof BusinessTaxValues, value: string) => {
    setValues((current) => ({ ...current, [field]: value }));
    if (errors[field] !== undefined) setErrors((current) => ({ ...current, [field]: undefined }));
  };

  const choose = (next: GstAnswer) => {
    setAnswer(next);
    setErrors({});
    setProblem(null);
  };

  const focusFirst = (found: BusinessTaxErrors) => {
    const first = FIELD_ORDER.find((field) => found[field] !== undefined);
    if (first !== undefined) document.getElementById(FIELD_IDS[first])?.focus();
  };

  const save = async () => {
    const found = validateBusinessTax(answer, values, saved !== null, declaration !== undefined && !declared);
    if (Object.keys(found).length > 0 || answer === '') {
      setErrors(found);
      setProblem(null);
      focusFirst(found);
      return;
    }
    setErrors({});
    setProblem(null);
    try {
      if (answer === 'no') {
        try {
          await saveTax.mutateAsync({
            nameAsPerPan: values.nameAsPerPan,
            pan: values.pan === '' ? null : values.pan,
            enrolmentId: values.enrolmentId,
            eligibilityDeclarationVersion: declaration !== undefined && declared ? declaration.version : null,
          });
        } catch (error) {
          const next = taxProblem(error);
          if (next.field === null) {
            setProblem(next);
          } else {
            setErrors({ [next.field]: next.message });
            pendingFocus.current = next.field;
          }
          return;
        }
      }
      await saveApplication.mutateAsync({
        applicationId: application?.applicationId ?? null,
        expectedRevision: application?.revision ?? null,
        content: applyBusinessTax(content, answer, values),
        requestId: newApplicationRequestId(),
      });
      // PAN details are only for businesses without GST; drop them once the answer is "yes".
      if (answer === 'yes' && saved !== null) await clearTax.mutateAsync();
      await navigate('/onboarding/store');
    } catch (error) {
      setProblem({ message: describeApplicationError(error).message, field: null });
    }
  };

  const onSubmit = (event: SyntheticEvent) => {
    event.preventDefault();
    if (inFlight.current) return;
    inFlight.current = true;
    void save().finally(() => {
      inFlight.current = false;
    });
  };

  const gstState = stateOfGstin(values.gstin);
  const fieldError = (field: BusinessTaxField) => errors[field];
  // A wrong complete GSTIN is reported as it is typed; an incomplete one only on save.
  const gstinStatusNow = gstinStatus(values.gstin);
  const gstinOk = gstinStatusNow === 'ok';
  const gstinError = fieldError('gstin') ?? (gstinStatusNow === 'bad_check' || gstinStatusNow === 'bad_pattern' ? gstinFormatError(values.gstin) : undefined);
  const panOk = PAN_PATTERN.test(values.pan) && fieldError('pan') === undefined;

  return (
    <section className="bt-card" aria-labelledby="bt-title">
      <h1 className="bt-title" id="bt-title">
        Tell us about your business
      </h1>
      <Progress step={CURRENT_STEP} />
      <p className="bt-lede">We need one tax identity for your business. Choose the option that applies to you.</p>

      {problem !== null ? (
        <div className="bt-alert" role="alert">
          <Icon name="alert" size={18} />
          <p>{problem.message}</p>
        </div>
      ) : null}

      <form className="bt-form" noValidate onSubmit={onSubmit}>
        <fieldset
          className={errors.answer === undefined ? 'bt-choices' : 'bt-choices has-error'}
          aria-describedby={errors.answer !== undefined ? 'bt-answer-error' : undefined}
        >
          <legend className="bt-choices__legend">Do you have a GSTIN?</legend>
          <div className="bt-choices__grid">
            <label className={answer === 'yes' ? 'bt-choice is-selected' : 'bt-choice'}>
              <input
                id="bt-answer-yes"
                type="radio"
                name="gst-answer"
                value="yes"
                checked={answer === 'yes'}
                disabled={busy}
                onChange={() => {
                  choose('yes');
                }}
              />
              <span className="bt-choice__text">
                <span className="bt-choice__title">Yes, my business is GST-registered</span>
                <span className="bt-choice__desc">I have a 15-character GSTIN.</span>
              </span>
            </label>
            <label className={answer === 'no' ? 'bt-choice is-selected' : 'bt-choice'}>
              <input
                id="bt-answer-no"
                type="radio"
                name="gst-answer"
                value="no"
                checked={answer === 'no'}
                disabled={busy}
                onChange={() => {
                  choose('no');
                }}
              />
              <span className="bt-choice__text">
                <span className="bt-choice__title">No, my business is not GST-registered</span>
                <span className="bt-choice__desc">I&rsquo;ll continue with my PAN details.</span>
              </span>
            </label>
          </div>
          {errors.answer !== undefined ? (
            <p className="bt-field__error" id="bt-answer-error">
              <Icon name="alert" size={16} />
              <span>{errors.answer}</span>
            </p>
          ) : null}
        </fieldset>

        {answer === 'yes' ? (
          <div className="bt-branch">
            <h2 className="bt-branch__title">GST registration</h2>
            <p className="bt-branch__desc">Enter the details shown on your GST registration certificate.</p>
            <Field id="bt-gstin" label="GSTIN" error={gstinError}>
              <input
                id="bt-gstin"
                name="gstin"
                className="bt-input bt-input--id"
                autoComplete="off"
                autoCapitalize="characters"
                spellCheck={false}
                maxLength={GSTIN_LENGTH}
                value={values.gstin}
                disabled={busy}
                aria-invalid={gstinError !== undefined || undefined}
                aria-describedby={[describedBy('bt-gstin', gstinError, false), gstinOk ? 'bt-gstin-format' : null].filter(Boolean).join(' ') || undefined}
                onChange={(event) => {
                  set('gstin', normaliseId(event.target.value, GSTIN_LENGTH));
                }}
              />
              <div aria-live="polite">
                {gstinOk ? (
                  <FormatNote id="bt-gstin-format" label="GSTIN format is correct" note={GST_REVIEW_NOTE[gstinVerificationState(application, values.gstin)]} />
                ) : null}
              </div>
            </Field>
            <div className="bt-grid">
              <Field id="bt-legal-name" label="Legal business name" error={fieldError('legalName')}>
                <input
                  id="bt-legal-name"
                  name="legalName"
                  className="bt-input"
                  autoComplete="organization"
                  maxLength={LEGAL_NAME_MAX}
                  value={values.legalName}
                  disabled={busy}
                  aria-invalid={fieldError('legalName') !== undefined || undefined}
                  aria-describedby={describedBy('bt-legal-name', fieldError('legalName'), false)}
                  onChange={(event) => {
                    set('legalName', event.target.value);
                  }}
                />
              </Field>
              <div className="bt-field">
                <div className="bt-field__top">
                  <span className="bt-field__label" id="bt-state-label">
                    State of registration
                  </span>
                </div>
                <p className="bt-readout" aria-labelledby="bt-state-label">
                  {gstState !== null ? (
                    <>
                      {gstState.name} <span className="bt-readout__meta">&middot; code {gstState.code}</span>
                    </>
                  ) : (
                    <span className="bt-readout__empty">Read from the first two digits of the GSTIN</span>
                  )}
                </p>
                <p className="bt-field__hint">State derived from your GSTIN.</p>
              </div>
            </div>
          </div>
        ) : null}

        {answer === 'no' ? (
          <div className="bt-branch">
            <h2 className="bt-branch__title">PAN details</h2>
            <p className="bt-branch__desc">For businesses that are not registered for GST.</p>
            <div className="bt-grid">
              <Field id="bt-pan-name" label="Name as per PAN" error={fieldError('nameAsPerPan')} hint="Exactly as printed on the card.">
                <input
                  id="bt-pan-name"
                  name="nameAsPerPan"
                  className="bt-input"
                  autoComplete="off"
                  maxLength={PAN_NAME_MAX}
                  value={values.nameAsPerPan}
                  disabled={busy}
                  aria-invalid={fieldError('nameAsPerPan') !== undefined || undefined}
                  aria-describedby={describedBy('bt-pan-name', fieldError('nameAsPerPan'), true)}
                  onChange={(event) => {
                    set('nameAsPerPan', event.target.value);
                  }}
                />
              </Field>
              <Field
                id="bt-pan"
                label="PAN"
                error={fieldError('pan')}
                hint={saved !== null && values.pan === '' ? `Saved: ${saved.maskedPan}. Leave blank to keep it.` : undefined}
              >
                <input
                  id="bt-pan"
                  name="pan"
                  className="bt-input bt-input--id"
                  autoComplete="off"
                  autoCapitalize="characters"
                  spellCheck={false}
                  maxLength={10}
                  value={values.pan}
                  disabled={busy}
                  aria-invalid={(fieldError('pan')) !== undefined || undefined}
                  aria-describedby={[describedBy('bt-pan', fieldError('pan'), saved !== null && values.pan === ''), panOk ? 'bt-pan-format' : null].filter(Boolean).join(' ') || undefined}
                  onChange={(event) => {
                    set('pan', normaliseId(event.target.value, 10));
                  }}
                />
                <div aria-live="polite">
                  {panOk ? <FormatNote id="bt-pan-format" label="PAN format is correct" note="MYOON will review your tax details after submission." stacked /> : null}
                </div>
              </Field>
            </div>
            <Field
              id="bt-enrolment"
              label="GST Enrolment ID"
              optional
              error={fieldError('enrolmentId')}
              hint="Only if the GST portal has already issued you one."
            >
              <input
                id="bt-enrolment"
                name="enrolmentId"
                className="bt-input bt-input--id"
                autoComplete="off"
                spellCheck={false}
                maxLength={20}
                value={values.enrolmentId}
                disabled={busy}
                aria-invalid={(fieldError('enrolmentId')) !== undefined || undefined}
                aria-describedby={describedBy(
                  'bt-enrolment',
                  fieldError('enrolmentId'),
                  true,
                )}
                onChange={(event) => {
                  set('enrolmentId', normaliseId(event.target.value, 20));
                }}
              />
            </Field>
            <p className="bt-eligibility">
              <Icon name="info" size={18} />
              <span>
                <strong>Selling without a GSTIN</strong> depends on GST rules and MYOON policy. We&rsquo;ll confirm what applies to
                you before your store goes live.
              </span>
            </p>
            {declaration !== undefined ? (
              <div className="rv-confirm">
                <label className="rv-confirm__label" htmlFor="bt-declaration">
                  <input
                    id="bt-declaration"
                    type="checkbox"
                    checked={declared}
                    disabled={busy}
                    aria-invalid={fieldError('declaration') !== undefined || undefined}
                    aria-describedby={fieldError('declaration') !== undefined ? 'bt-declaration-error' : undefined}
                    onChange={(event) => {
                      setDeclared(event.target.checked);
                      if (errors.declaration !== undefined) {
                        setErrors((current) => {
                          const next = { ...current };
                          delete next.declaration;
                          return next;
                        });
                      }
                    }}
                  />
                  <span>{declaration.text}</span>
                </label>
                {fieldError('declaration') !== undefined ? (
                  <p className="bt-field__error" id="bt-declaration-error">
                    <Icon name="alert" size={16} />
                    <span>{fieldError('declaration')}</span>
                  </p>
                ) : null}
              </div>
            ) : null}
          </div>
        ) : null}

        {answer === '' ? <p className="bt-empty">Choose an option above to see what we need from you.</p> : null}

        <div className="bt-actions">
          <button type="submit" className="bt-btn" disabled={busy} aria-busy={busy || undefined}>
            {busy ? <span className="bt-spinner" aria-hidden="true" /> : null}
            <span>{busy ? 'Saving' : 'Save and continue'}</span>
          </button>
          <span className="bt-actions__rule" aria-hidden="true" />
          <p className="bt-actions__note">You can change these details until you submit your application.</p>
        </div>
      </form>
    </section>
  );
}
