import { useCallback, useEffect, useRef, useState, type ReactNode, type RefObject } from 'react';
import { useNavigate } from 'react-router';
import { STEPS, validateStep, type Errors } from '../state/draft';
import { usePreview } from '../state/PreviewContext';
import { Icon } from './Icon';
import { ProgressNav } from './ProgressNav';
import { Storefront } from './Storefront';
import { Button } from './ui';

export function BrandMark() {
  return (
    <span className="brand">
      <svg width="32" height="32" viewBox="0 0 32 32" aria-hidden="true" focusable="false">
        <rect width="32" height="32" rx="8" fill="#F8F8FC" />
        <path d="M8 23V10l8 7 8-7v13" fill="none" stroke="#433B88" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" />
        <circle cx="16" cy="25" r="1.8" fill="#00A8A8" />
      </svg>
      <span className="brand__word">MYOON</span>
      <span className="brand__suffix">Seller</span>
    </span>
  );
}

/* ---------------------------------------------------------------- Step form behaviour */

export function useStepForm(step: number) {
  const { draft, sensitive, save } = usePreview();
  const navigate = useNavigate();
  const [errors, setErrors] = useState<Errors>({});
  const [busy, setBusy] = useState(false);
  const summaryRef = useRef<HTMLDivElement>(null);

  const clear = useCallback((...keys: string[]) => {
    setErrors((e) => {
      if (!keys.some((k) => k in e)) return e;
      const next = { ...e };
      for (const k of keys) delete next[k];
      return next;
    });
  }, []);

  const next = useCallback(async () => {
    const found = validateStep(step, draft, sensitive);
    setErrors(found);
    if (Object.keys(found).length > 0) {
      window.requestAnimationFrame(() => summaryRef.current?.focus());
      return;
    }
    setBusy(true);
    await save({ furthest: Math.max(draft.furthest, step + 1) });
    setBusy(false);
    void navigate(`/step/${step + 1}`);
  }, [draft, sensitive, save, navigate, step]);

  const back = useCallback(() => void navigate(`/step/${step - 1}`), [navigate, step]);

  return { errors, setErrors, clear, next, back, busy, summaryRef };
}

/* ---------------------------------------------------------------- Pieces */

function PreviewBar() {
  const { fillSample, restart } = usePreview();
  const navigate = useNavigate();
  const menu = useRef<HTMLDetailsElement>(null);
  const run = (fn: () => void) => () => {
    fn();
    if (menu.current) menu.current.open = false;
  };
  return (
    <div className="previewbar" role="region" aria-label="Design preview notice">
      <p className="previewbar__text">
        <strong>Design preview.</strong> <span>Synthetic data only. Nothing you type is sent anywhere.</span>
      </p>
      <details className="previewbar__menu" ref={menu}>
        <summary>
          Preview tools <Icon name="chevron" size={16} />
        </summary>
        <div className="previewbar__panel">
          <button type="button" onClick={run(() => fillSample())}>
            Fill this application with sample details
          </button>
          <button
            type="button"
            onClick={run(() => {
              fillSample(true);
              void navigate('/step/7');
            })}
          >
            Open the submitted state
          </button>
          <button
            type="button"
            onClick={run(() => {
              restart();
              void navigate('/step/1');
            })}
          >
            Restart with an empty application
          </button>
        </div>
      </details>
    </div>
  );
}

function DraftStatus() {
  const { draft, saveState, save } = usePreview();
  if (draft.submitted) return null;
  const time = draft.savedAt ? new Date(draft.savedAt).toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' }) : '';
  const text =
    saveState === 'saving'
      ? 'Saving draft'
      : saveState === 'saved'
        ? `Draft saved in this browser tab at ${time}`
        : saveState === 'unavailable'
          ? 'This browser blocked saving. Your draft stays only while this page is open.'
          : saveState === 'dirty'
            ? draft.savedAt
              ? `Changes since the ${time} save`
              : 'Not saved yet'
            : 'Your draft saves each time you continue';
  return (
    <div className={`draftstatus draftstatus--${saveState}`}>
      <p className="draftstatus__text" role="status">
        <span className="draftstatus__dot" aria-hidden="true" />
        {text}
      </p>
      {saveState === 'dirty' ? (
        <Button variant="link" size="sm" onClick={() => void save()}>
          Save draft
        </Button>
      ) : null}
    </div>
  );
}

export function ErrorSummary({ errors, focusIds, innerRef }: { errors: Errors; focusIds?: Record<string, string>; innerRef: RefObject<HTMLDivElement | null> }) {
  const entries = Object.entries(errors);
  if (entries.length === 0) return null;
  const focus = (key: string) => {
    const el = document.getElementById(focusIds?.[key] ?? key);
    el?.scrollIntoView({ block: 'center' });
    el?.focus({ preventScroll: true });
  };
  return (
    <div className="errorsummary" role="alert" tabIndex={-1} ref={innerRef}>
      <p className="errorsummary__title">
        <Icon name="alert" size={20} />
        {entries.length === 1 ? 'One thing needs your attention' : `${entries.length} things need your attention`}
      </p>
      <ul>
        {entries.map(([key, message]) => (
          <li key={key}>
            <button type="button" className="errorsummary__link" onClick={() => focus(key)}>
              {message}
            </button>
          </li>
        ))}
      </ul>
    </div>
  );
}

/* ---------------------------------------------------------------- Layout */

interface LayoutProps {
  step: number;
  title: string;
  lede: ReactNode;
  wide?: boolean;
  children: ReactNode;
  errors?: Errors;
  focusIds?: Record<string, string>;
  summaryRef?: RefObject<HTMLDivElement | null>;
  onBack?: (() => void) | undefined;
  onNext?: (() => void) | undefined;
  nextLabel?: string;
  busy?: boolean;
  busyLabel?: string;
  actionNote?: ReactNode;
}

export function OnboardingLayout({ step, title, lede, wide, children, errors, focusIds, summaryRef, onBack, onNext, nextLabel = 'Save and continue', busy, busyLabel = 'Saving', actionNote }: LayoutProps) {
  const { draft } = usePreview();
  const heading = useRef<HTMLHeadingElement>(null);
  const fallbackRef = useRef<HTMLDivElement>(null);
  const variant = step === 1 ? 'welcome' : step === 7 ? 'done' : 'steps';
  const meta = STEPS[step - 1];

  useEffect(() => {
    document.title = `${meta?.title ?? 'Onboarding'} — MYOON Seller preview`;
    window.scrollTo(0, 0);
    heading.current?.focus({ preventScroll: true });
  }, [meta?.title]);

  return (
    <div className={`shell shell--${variant}`}>
      <button type="button" className="skip" onClick={() => heading.current?.focus()}>
        Skip to the form
      </button>
      <PreviewBar />
      <header className="rail">
        <div className="rail__inner">
        <div className="rail__top">
          <BrandMark />
          <span className="rail__count">
            Step {step} of {STEPS.length}
          </span>
        </div>
        {variant === 'welcome' ? (
          <div className="rail__welcome">
            <p className="rail__headline">Your boutique, open to every shopper nearby.</p>
            <p className="rail__sub">MYOON brings fashion shoppers to the independent stores around them. Set up your store in about ten minutes.</p>
            <div className="rail__art">
              <Storefront name={draft.storeName} />
            </div>
          </div>
        ) : (
          <>
            <ProgressNav current={step} />
            <p className="rail__help">
              Stuck on a step? Your answers stay as a draft, so you can stop and come back in this tab.
            </p>
          </>
        )}
        </div>
      </header>

      <main className="main">
        <div className={wide ? 'step-view step-view--wide' : 'step-view'}>
          <div className="step-head">
            <h1 className="step-head__title" tabIndex={-1} ref={heading}>
              {title}
            </h1>
            <p className="step-head__lede">{lede}</p>
            <DraftStatus />
          </div>
          {errors ? <ErrorSummary errors={errors} {...(focusIds ? { focusIds } : {})} innerRef={summaryRef ?? fallbackRef} /> : null}
          {children}
        </div>
          {onNext ? (
            <div className={wide ? "actions actions--wide" : "actions"}>
              <div className="actions__inner">
                {actionNote ? <p className="actions__note">{actionNote}</p> : null}
                <div className="actions__buttons">
                  {onBack ? (
                    <Button variant="ghost" icon="back" onClick={onBack} disabled={busy}>
                      Back
                    </Button>
                  ) : null}
                  <Button variant="primary" onClick={onNext} loading={busy ?? false} className="actions__next">
                    {busy ? busyLabel : nextLabel}
                  </Button>
                </div>
              </div>
            </div>
          ) : null}
      </main>
    </div>
  );
}

/** Small helper so screens can call `validateStep` for live hints without importing twice. */
export { validateStep };
