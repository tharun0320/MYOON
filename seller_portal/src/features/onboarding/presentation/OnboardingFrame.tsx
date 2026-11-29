import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { BrandMark } from '../../../app/layout/Brand';
import { FixtureBanner } from '../../../app/layout/FixtureBanner';
import { useRequiredSession } from '../../../app/session-context';
import { Icon } from '../../../shared/ui/Icon';
import { useSignOut } from '../../auth/session-queries';
import { ONBOARDING_STEPS } from '../onboarding-frame';
import '../../../shared/styles/business-tax.css';

/**
 * The frame shared by the seven-screen onboarding (Screen 2 onwards): header, seven-step rail,
 * "Step N of 7" segments and the field wrapper. Moved unchanged out of Screen 2 (approved
 * 2026-11-16) so every screen renders the same components; styles stay in business-tax.css.
 */

/**
 * Steps before `step` count as done unless `completed` says which are (Screen 7 never assumes).
 * `step` null: no step is current (an application that has not been submitted).
 */
export function OnboardingShell({ step, completed, devPanel, children }: { step: number | null; completed?: readonly number[]; devPanel?: ReactNode; children: ReactNode }) {
  return (
    <div className="bt">
      <FixtureBanner />
      <Header />
      <main className="bt__main">
        <StepRail step={step} completed={completed} />
        <div className="bt__content">{children}</div>
      </main>
      {devPanel}
    </div>
  );
}

function Header() {
  const session = useRequiredSession();
  const signOut = useSignOut();
  return (
    <header className="bt-header">
      <BrandMark />
      <p className="bt-header__account">
        <span className="bt-header__who">
          Signed in as <strong>{session.displayLabel}</strong>
        </span>
        <span className="bt-header__rule" aria-hidden="true" />
        <button
          type="button"
          className="bt-link bt-link--strong"
          disabled={signOut.isPending}
          onClick={() => {
            signOut.mutate();
          }}
        >
          Sign out
        </button>
      </p>
    </header>
  );
}

const isDone = (number: number, step: number | null, completed: readonly number[] | undefined) =>
  completed === undefined ? step !== null && number < step : completed.includes(number);

function StepRail({ step, completed }: { step: number | null; completed: readonly number[] | undefined }) {
  return (
    <nav className="bt-rail" aria-label="Seller registration steps">
      <p className="bt-rail__title">Seller registration</p>
      <ol className="bt-rail__list">
        {ONBOARDING_STEPS.map((title, index) => {
          const number = index + 1;
          const state = number === step ? 'current' : isDone(number, step, completed) ? 'done' : 'upcoming';
          return (
            <li key={title} className={`bt-rail__item is-${state}`} aria-current={state === 'current' ? 'step' : undefined}>
              <span className="bt-rail__mark" aria-hidden="true">
                {state === 'done' ? <Icon name="check" size={20} /> : number}
              </span>
              <span className="bt-rail__label">
                {title}
                <span className="sr-only">{state === 'done' ? ', completed' : state === 'current' ? ', current step' : ', not started'}</span>
              </span>
            </li>
          );
        })}
      </ol>
    </nav>
  );
}

/** `label` replaces "Step N of 7"; `detail` follows the segments (Screen 7 before submission). */
export function Progress({ step, completed, label, detail }: { step: number | null; completed?: readonly number[]; label?: string; detail?: string }) {
  return (
    <div className="bt-progress">
      <p className="bt-progress__label">{label ?? `Step ${String(step)} of ${String(ONBOARDING_STEPS.length)}`}</p>
      <div className="bt-progress__bar" aria-hidden="true">
        {ONBOARDING_STEPS.map((title, index) => (
          <span key={title} className={index + 1 === step ? 'is-current' : isDone(index + 1, step, completed) ? 'is-complete' : undefined} />
        ))}
      </div>
      {detail === undefined ? null : <p className="bt-progress__detail">{detail}</p>}
    </div>
  );
}

export function Field({
  id,
  label,
  error,
  hint,
  aside,
  optional = false,
  children,
}: {
  id: string;
  label: string;
  error: string | undefined;
  hint?: ReactNode;
  aside?: ReactNode;
  optional?: boolean;
  children: ReactNode;
}) {
  return (
    <div className={error === undefined ? 'bt-field' : 'bt-field has-error'}>
      <div className="bt-field__top">
        <label className="bt-field__label" htmlFor={id}>
          {label}
          {optional ? <span className="bt-field__optional"> (optional)</span> : null}
        </label>
        {aside}
      </div>
      {children}
      {error !== undefined ? (
        <p className="bt-field__error" id={`${id}-error`}>
          <Icon name="alert" size={16} />
          <span>{error}</span>
        </p>
      ) : null}
      {hint !== undefined ? (
        <p className="bt-field__hint" id={`${id}-hint`}>
          {hint}
        </p>
      ) : null}
    </div>
  );
}

export function LoadingCard() {
  return (
    <div className="bt-card bt-card--status" role="status">
      <span className="bt-spinner" aria-hidden="true" />
      Loading your application…
    </div>
  );
}

export function ErrorCard({ message, onRetry }: { message: string; onRetry: () => void }) {
  return (
    <div className="bt-card bt-card--status">
      <div className="bt-alert" role="alert">
        <Icon name="alert" size={18} />
        <p>{message}</p>
      </div>
      <button type="button" className="bt-btn bt-btn--secondary" onClick={onRetry}>
        Try again
      </button>
    </div>
  );
}

/** A submitted or decided application cannot be edited from the onboarding screens. */
export function LockedCard({ title }: { title: string }) {
  return (
    <div className="bt-card bt-card--status">
      <h1 className="bt-title">{title}</h1>
      <p className="bt-lede">Your application can no longer be changed here. Its status page shows where it stands and what happens next.</p>
      <Link className="bt-btn bt-btn--secondary" to="/onboarding/status">
        View application status
      </Link>
    </div>
  );
}
