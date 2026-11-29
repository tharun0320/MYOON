import { useEffect, useRef, useState, type SyntheticEvent } from 'react';
import { Link, useNavigate } from 'react-router';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { EDITABLE_APPLICATION_STATUSES, isRepositoryError } from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { useRequiredSession } from '../../../app/session-context';
import { Icon } from '../../../shared/ui/Icon';
import { useEditableApplication } from '../application-queries';
import { BANK_FIELD_ORDER, normaliseAccountNumber, normaliseIfsc, validateBank, type BankErrors, type BankField, type BankValues } from '../bank-payouts';
import { ACCOUNT_HOLDER_MAX, ACCOUNT_NUMBER_MAX, IFSC_LENGTH, type BankDetails } from '../domain/bank-details-repository';
import { describedBy } from '../onboarding-frame';
import { describeApplicationError } from './application-labels';
import { BankDevPanel } from './BankDevPanel';
import { ErrorCard, Field, LoadingCard, LockedCard, OnboardingShell, Progress } from './OnboardingFrame';
// Screen 3's styles supply the Back button; Screen 5 adds its own few rules.
import '../../../shared/styles/store-profile.css';
import '../../../shared/styles/bank-payouts.css';

const CURRENT_STEP = 5;
const PREVIOUS_SCREEN = '/onboarding/location';
const NEXT_SCREEN = '/onboarding/review';

const FIELD_IDS: Record<BankField, string> = {
  accountHolderName: 'bk-holder',
  accountNumber: 'bk-account',
  confirmAccountNumber: 'bk-account-confirm',
  ifsc: 'bk-ifsc',
};

/** Only the masked view is ever cached; the full number never enters the query cache. */
function useBankDetails() {
  const { bankDetails } = useRepositories();
  const session = useRequiredSession();
  return useQuery({ queryKey: ['bank-details', session.userId], queryFn: () => bankDetails.get(), retry: false });
}

/** `/onboarding/bank` — Screen 5 of the seven-screen seller onboarding. */
export function BankPayoutsPage() {
  const { fixtureControls } = useRepositories();
  const applicationQuery = useEditableApplication();
  const bankQuery = useBankDetails();

  let body;
  if (applicationQuery.isPending || bankQuery.isPending) {
    body = <LoadingCard />;
  } else if (applicationQuery.isError || bankQuery.isError) {
    body = (
      <ErrorCard
        message={
          isRepositoryError(bankQuery.error) && bankQuery.error.kind === 'not_configured'
            ? 'Bank details cannot be saved in this build yet.'
            : describeApplicationError(applicationQuery.error ?? bankQuery.error).message
        }
        onRetry={() => {
          void applicationQuery.refetch();
          void bankQuery.refetch();
        }}
      />
    );
  } else if (applicationQuery.data !== null && !(EDITABLE_APPLICATION_STATUSES as readonly string[]).includes(applicationQuery.data.status)) {
    body = <LockedCard title="Bank and payouts" />;
  } else {
    body = <BankForm saved={bankQuery.data} />;
  }

  return (
    <OnboardingShell
      step={CURRENT_STEP}
      devPanel={
        fixtureControls !== null && (!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') ? <BankDevPanel values={fixtureControls.bankDetails} /> : null
      }
    >
      {body}
    </OnboardingShell>
  );
}

function fieldForCode(code: string | undefined): BankField | null {
  if (code === 'ACCOUNT_NOT_SYNTHETIC' || code === 'ACCOUNT_NUMBER_REQUIRED') return 'accountNumber';
  if (code === 'IFSC_NOT_SYNTHETIC') return 'ifsc';
  return null;
}

function BankForm({ saved }: { saved: BankDetails | null }) {
  const { bankDetails } = useRepositories();
  // Step 03B (D7): nothing is collected here; the seller continues to Review.
  const deferred = bankDetails.collection === 'after_approval';
  const session = useRequiredSession();
  const queryClient = useQueryClient();
  const navigate = useNavigate();

  const [values, setValues] = useState<BankValues>(() => ({
    accountHolderName: saved?.accountHolderName ?? '',
    accountNumber: '',
    confirmAccountNumber: '',
    ifsc: saved?.ifsc ?? '',
  }));
  const [errors, setErrors] = useState<BankErrors>({});
  const [problem, setProblem] = useState<string | null>(null);
  // Both account numbers are concealed until the seller chooses to see them.
  const [shown, setShown] = useState({ accountNumber: false, confirmAccountNumber: false });
  // Not a React Query mutation: its cache would keep the submitted account number after leaving.
  const [busy, setBusy] = useState(false);
  const inFlight = useRef(false);
  const pendingFocus = useRef<BankField | null>(null);

  useEffect(() => {
    if (busy || pendingFocus.current === null) return;
    document.getElementById(FIELD_IDS[pendingFocus.current])?.focus();
    pendingFocus.current = null;
  });

  const set = (field: BankField, value: string) => {
    setValues((current) => ({ ...current, [field]: value }));
    if (errors[field] !== undefined) setErrors((current) => ({ ...current, [field]: undefined }));
  };

  const save = async () => {
    if (deferred) {
      await navigate(NEXT_SCREEN);
      return;
    }
    const found = validateBank(values, saved !== null);
    if (Object.keys(found).length > 0) {
      setErrors(found);
      setProblem(null);
      const first = BANK_FIELD_ORDER.find((field) => found[field] !== undefined);
      if (first !== undefined) document.getElementById(FIELD_IDS[first])?.focus();
      return;
    }
    setErrors({});
    setProblem(null);
    setBusy(true);
    try {
      await bankDetails.save({
        accountHolderName: values.accountHolderName.trim(),
        accountNumber: values.accountNumber === '' ? null : values.accountNumber,
        ifsc: values.ifsc,
      });
    } catch (error) {
      setBusy(false);
      if (isRepositoryError(error) && error.kind === 'not_configured') {
        setProblem('Bank details cannot be saved in this build yet, so nothing was kept.');
        return;
      }
      const field = isRepositoryError(error) ? fieldForCode(error.code) : null;
      if (field !== null && isRepositoryError(error)) {
        setErrors({ [field]: error.message });
        pendingFocus.current = field;
      } else {
        setProblem(isRepositoryError(error) && error.kind === 'invalid' ? error.message : describeApplicationError(error).message);
      }
      return;
    }
    // Drop the full number from this page before leaving; only the masked view is re-read.
    setValues((current) => ({ ...current, accountNumber: '', confirmAccountNumber: '' }));
    await queryClient.invalidateQueries({ queryKey: ['bank-details', session.userId] });
    setBusy(false);
    await navigate(NEXT_SCREEN);
  };

  const onSubmit = (event: SyntheticEvent) => {
    event.preventDefault();
    if (inFlight.current) return;
    inFlight.current = true;
    void save().finally(() => {
      inFlight.current = false;
    });
  };

  const accountHint =
    saved !== null && values.accountNumber === '' && values.confirmAccountNumber === ''
      ? `Saved: ${saved.maskedAccountNumber}. Leave both account number fields blank to keep it.`
      : undefined;

  // Discourages autofill and password-manager prompts; browsers may still offer to save.
  const sensitive = { autoComplete: 'off', spellCheck: false, 'data-1p-ignore': true, 'data-lpignore': 'true' } as const;

  return (
    <section className="bt-card" aria-labelledby="bk-title">
      <h1 className="bt-title" id="bk-title">
        Set up your payout account
      </h1>
      <Progress step={CURRENT_STEP} />
      <p className="bt-lede">Add the bank account where you&rsquo;ll receive payments from MYOON.</p>

      {problem !== null ? (
        <div className="bt-alert" role="alert">
          <Icon name="alert" size={18} />
          <p>{problem}</p>
        </div>
      ) : null}

      <form className={deferred ? 'bt-form bk-deferred' : 'bt-form'} noValidate onSubmit={onSubmit}>
        <div className="bt-branch">
          <h2 className="bt-branch__title">Bank account details</h2>
          <p className="bt-branch__desc">Enter the details exactly as they appear in your bank records.</p>

          <Field id={FIELD_IDS.accountHolderName} label="Account holder name" error={errors.accountHolderName}>
            <input
              id={FIELD_IDS.accountHolderName}
              name="accountHolderName"
              className="bt-input"
              placeholder="Enter account holder name"
              autoComplete="off"
              maxLength={ACCOUNT_HOLDER_MAX}
              value={values.accountHolderName}
              disabled={busy || deferred}
              aria-invalid={errors.accountHolderName !== undefined || undefined}
              aria-describedby={describedBy(FIELD_IDS.accountHolderName, errors.accountHolderName, false)}
              onChange={(event) => {
                set('accountHolderName', event.target.value);
              }}
            />
          </Field>

          <Field id={FIELD_IDS.accountNumber} label="Bank account number" error={errors.accountNumber} hint={accountHint}>
            <div className="bk-secret">
              <input
                id={FIELD_IDS.accountNumber}
                name="bk-number"
                type={shown.accountNumber ? 'text' : 'password'}
                className="bt-input bt-input--id"
                placeholder="Enter bank account number"
                inputMode="numeric"
                maxLength={ACCOUNT_NUMBER_MAX}
                {...sensitive}
                value={values.accountNumber}
                disabled={busy || deferred}
                aria-invalid={errors.accountNumber !== undefined || undefined}
                aria-describedby={describedBy(FIELD_IDS.accountNumber, errors.accountNumber, accountHint !== undefined)}
                onChange={(event) => {
                  set('accountNumber', normaliseAccountNumber(event.target.value));
                }}
              />
              <RevealButton
                label="bank account number"
                shown={shown.accountNumber}
                disabled={busy || deferred}
                onToggle={() => {
                  setShown((current) => ({ ...current, accountNumber: !current.accountNumber }));
                }}
              />
            </div>
          </Field>

          <Field id={FIELD_IDS.confirmAccountNumber} label="Confirm bank account number" error={errors.confirmAccountNumber}>
            <div className="bk-secret">
              <input
                id={FIELD_IDS.confirmAccountNumber}
                name="bk-number-confirm"
                type={shown.confirmAccountNumber ? 'text' : 'password'}
                className="bt-input bt-input--id"
                placeholder="Re-enter bank account number"
                inputMode="numeric"
                maxLength={ACCOUNT_NUMBER_MAX}
                {...sensitive}
                value={values.confirmAccountNumber}
                disabled={busy || deferred}
                aria-invalid={errors.confirmAccountNumber !== undefined || undefined}
                aria-describedby={describedBy(FIELD_IDS.confirmAccountNumber, errors.confirmAccountNumber, false)}
                onChange={(event) => {
                  set('confirmAccountNumber', normaliseAccountNumber(event.target.value));
                }}
              />
              <RevealButton
                label="confirmation number"
                shown={shown.confirmAccountNumber}
                disabled={busy || deferred}
                onToggle={() => {
                  setShown((current) => ({ ...current, confirmAccountNumber: !current.confirmAccountNumber }));
                }}
              />
            </div>
          </Field>

          <div className="bk-ifsc">
            <Field id={FIELD_IDS.ifsc} label="IFSC code" error={errors.ifsc} hint="Your bank’s 11-character IFSC code.">
              <input
                id={FIELD_IDS.ifsc}
                name="ifsc"
                className="bt-input bt-input--id"
                placeholder="Enter IFSC code"
                autoCapitalize="characters"
                autoComplete="off"
                spellCheck={false}
                maxLength={IFSC_LENGTH}
                value={values.ifsc}
                disabled={busy || deferred}
                aria-invalid={errors.ifsc !== undefined || undefined}
                aria-describedby={describedBy(FIELD_IDS.ifsc, errors.ifsc, true)}
                onChange={(event) => {
                  set('ifsc', normaliseIfsc(event.target.value));
                }}
              />
            </Field>
          </div>

          <p className="bk-info">
            <Icon name="info" size={18} />
            <span>
              {deferred
                ? 'Bank details will be collected after your business is approved. Nothing is saved on this screen.'
                : 'Your bank details will be verified before payouts are enabled.'}
            </span>
          </p>
        </div>

        <div className="bt-actions">
          <button type="submit" className="bt-btn" disabled={busy} aria-busy={busy || undefined}>
            {busy ? <span className="bt-spinner" aria-hidden="true" /> : null}
            <span>{busy ? 'Saving' : deferred ? 'Continue' : 'Save and continue'}</span>
          </button>
          <Link className="bt-btn bt-btn--secondary sp-back" to={PREVIOUS_SCREEN} aria-disabled={busy || undefined}>
            Back
          </Link>
          <span className="bt-actions__rule" aria-hidden="true" />
          <p className="bt-actions__note">
            {deferred ? 'You will add your payout account after approval, before payouts start.' : 'You can change these details until you submit your application.'}
          </p>
        </div>
      </form>
    </section>
  );
}

/** Shows or hides one account number. Only the input's type changes, never its value. */
function RevealButton({ label, shown, disabled, onToggle }: { label: string; shown: boolean; disabled: boolean; onToggle: () => void }) {
  return (
    <button type="button" className="bk-reveal" aria-label={`${shown ? 'Hide' : 'Show'} ${label}`} disabled={disabled} onClick={onToggle}>
      <Icon name={shown ? 'eyeOff' : 'eye'} size={20} />
    </button>
  );
}
