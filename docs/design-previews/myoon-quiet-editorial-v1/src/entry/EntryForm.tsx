import { useEffect, useRef, type FormEvent } from 'react';
import { Button, LinkButton, Note, SummaryRow, TextField } from '../../foundation/ui';
import { PREVIEW_CODE, formatMobile, type EntryFlow, type Stage } from './flow';

const FOCUS_ON: Readonly<Record<Stage, string>> = { number: 'mobile', code: 'code', email: 'email', missing: 'entry-result', done: 'entry-result' };

const DONE_TITLE = { created: 'Your account is ready.', 'signed-in': 'You’re signed in.', existing: 'You already have an account.' } as const;

/**
 * The form itself: one question at a time (number, code, then email for a new account).
 * It has no layout of its own, so any page composition can hold it.
 */
export function EntryForm({ flow }: { flow: EntryFlow }) {
  const { stage, mode, busy, errors } = flow;
  const shown = useRef(`${mode}-${stage}`);
  const number = `+91 ${formatMobile(flow.mobile)}`;

  // Each new stage puts the cursor where the next answer goes. Nothing moves on first load.
  useEffect(() => {
    const key = `${mode}-${stage}`;
    if (shown.current === key) return;
    shown.current = key;
    document.getElementById(FOCUS_ON[stage])?.focus();
  }, [stage, mode]);

  const submit = (event: FormEvent) => {
    event.preventDefault();
    if (busy !== null) return;
    if (stage === 'number') flow.sendCode();
    else if (stage === 'code') flow.verify();
    else if (stage === 'email') flow.createAccount();
  };

  return (
    <form className="entry-form" noValidate onSubmit={submit} aria-label={mode === 'create' ? 'Create a seller account' : 'Sign in'}>
      <div className="entry-stage" key={`${mode}-${stage}`}>
        {stage === 'number' ? (
          <>
            <TextField
              id="mobile"
              label="Mobile number"
              type="tel"
              inputMode="numeric"
              autoComplete="tel-national"
              prefix="+91"
              value={formatMobile(flow.mobile)}
              onChange={flow.setMobile}
              error={errors.mobile}
              hint="We’ll text a 6-digit code to confirm it’s yours."
              disabled={busy !== null}
            />
            <Button type="submit" block loading={busy === 'sending'} loadingLabel="Sending code">
              Send code
            </Button>
          </>
        ) : null}

        {stage === 'code' ? (
          <>
            <SummaryRow
              label="Code sent to"
              value={number}
              action={
                <LinkButton onClick={flow.changeNumber} disabled={busy !== null}>
                  Change
                </LinkButton>
              }
            />
            <TextField
              id="code"
              label="6-digit code"
              code
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              value={flow.code}
              onChange={flow.setCode}
              error={errors.code}
              disabled={busy !== null}
            />
            <Note>
              <strong>Preview.</strong> No SMS is sent. Use the code <strong className="q-note__code">{PREVIEW_CODE}</strong>.
            </Note>
            <Button type="submit" block loading={busy === 'verifying'} loadingLabel="Verifying">
              Verify
            </Button>
            <div className="entry-form__aside">
              <LinkButton onClick={flow.resend} disabled={flow.resendIn > 0 || busy !== null}>
                {flow.resendIn > 0 ? `Resend code in 0:${String(flow.resendIn).padStart(2, '0')}` : 'Resend code'}
              </LinkButton>
              <span className="q-sr-only" role="status">
                {flow.resent ? 'A new code was requested.' : ''}
              </span>
            </div>
          </>
        ) : null}

        {stage === 'email' ? (
          <>
            <SummaryRow label="Mobile number" value={number} state="Verified in preview" />
            <TextField
              id="email"
              label="Email address"
              type="email"
              inputMode="email"
              autoComplete="email"
              value={flow.email}
              onChange={flow.setEmail}
              error={errors.email}
              hint="For application updates and order summaries."
              disabled={busy !== null}
            />
            <Button type="submit" block loading={busy === 'creating'} loadingLabel="Creating account">
              Create account
            </Button>
            <p className="entry-form__fine">By creating an account you agree to the MYOON Seller Terms and Privacy Policy.</p>
          </>
        ) : null}

        {stage === 'missing' ? (
          <>
            <div className="entry-result" id="entry-result" tabIndex={-1}>
              <h2 className="entry-result__title">No seller account uses this number.</h2>
              <p className="entry-result__text">{number} is confirmed, but it isn’t registered with MYOON yet.</p>
            </div>
            <Button block onClick={flow.createWithThisNumber}>
              Create an account with this number
            </Button>
            <div className="entry-form__aside">
              <LinkButton onClick={() => flow.restart('signin')}>Use a different number</LinkButton>
            </div>
          </>
        ) : null}

        {stage === 'done' && flow.outcome ? (
          <>
            <div className="entry-result" id="entry-result" tabIndex={-1}>
              <h2 className="entry-result__title">{DONE_TITLE[flow.outcome.kind]}</h2>
              {flow.outcome.kind === 'existing' ? <p className="entry-result__text">{number} is already registered, so you were signed in instead.</p> : null}
            </div>
            <dl className="entry-next">
              <dt>Next</dt>
              <dd>
                <strong>{flow.outcome.landing.title}</strong>
                <span>{flow.outcome.landing.reason}</span>
              </dd>
            </dl>
            <Note>
              <strong>Preview.</strong> No account or session was created. The Seller Portal would open <code className="entry-route">{flow.outcome.landing.route}</code> here.
            </Note>
            <div className="entry-form__aside">
              <LinkButton onClick={() => flow.restart('signin')}>Use a different number</LinkButton>
            </div>
          </>
        ) : null}
      </div>
    </form>
  );
}
