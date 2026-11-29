import { useEffect, useState } from 'react';
import { OnboardingLayout, useStepForm } from '../components/OnboardingLayout';
import { Button, Checkbox, Notice, Status, TextField, ValidationMessage } from '../components/ui';
import { PREVIEW_OTP, digits, formatMobile } from '../state/draft';
import { usePreview } from '../state/PreviewContext';

type OtpPhase = 'idle' | 'sending' | 'sent' | 'checking';

export function AccountScreen() {
  const { draft, update } = usePreview();
  const form = useStepForm(1);
  const [phase, setPhase] = useState<OtpPhase>('idle');
  const [code, setCode] = useState('');
  const [codeError, setCodeError] = useState('');
  const [resendIn, setResendIn] = useState(0);

  useEffect(() => {
    if (resendIn <= 0) return;
    const t = window.setTimeout(() => setResendIn((s) => s - 1), 1000);
    return () => window.clearTimeout(t);
  }, [resendIn]);

  const mobileValid = /^[6-9][0-9]{9}$/.test(draft.mobile);

  const send = () => {
    if (!mobileValid) {
      form.setErrors((e) => ({ ...e, mobile: 'Enter a 10-digit Indian mobile number.' }));
      return;
    }
    form.clear('mobile', 'otp');
    setPhase('sending');
    setCode('');
    setCodeError('');
    window.setTimeout(() => {
      setPhase('sent');
      setResendIn(30);
      window.requestAnimationFrame(() => document.getElementById('otp')?.focus());
    }, 900);
  };

  const verify = () => {
    if (code.length !== 6) {
      setCodeError('Enter all 6 digits of the code.');
      return;
    }
    setPhase('checking');
    window.setTimeout(() => {
      if (code === PREVIEW_OTP) {
        update({ mobileVerified: true });
        form.clear('otp');
        setPhase('idle');
        window.requestAnimationFrame(() => document.getElementById('email')?.focus());
      } else {
        setCodeError(`That code does not match. In this preview the code is ${PREVIEW_OTP}.`);
        setPhase('sent');
      }
    }, 700);
  };

  return (
    <OnboardingLayout
      step={1}
      title="Create your MYOON seller account"
      lede="Start with the mobile number you use for your business. It becomes your sign-in."
      errors={form.errors}
      focusIds={{ otp: draft.mobileVerified || phase === 'idle' ? 'send-code' : 'otp', terms: 'terms' }}
      summaryRef={form.summaryRef}
      onNext={() => void form.next()}
      nextLabel="Create account and continue"
      busy={form.busy}
      busyLabel="Creating your draft"
    >
      <div className="card">
        <div className="stack">
          <div className="otp">
            <div className="otp__row">
              <TextField
                id="mobile"
                label="Mobile number"
                type="tel"
                inputMode="numeric"
                autoComplete="tel-national"
                placeholder="98765 43210"
                prefix="+91"
                value={formatMobile(draft.mobile)}
                onChange={(v) => {
                  const next = digits(v).slice(0, 10);
                  if (next !== draft.mobile) {
                    update({ mobile: next, mobileVerified: false });
                    setPhase('idle');
                  }
                  form.clear('mobile', 'otp');
                }}
                error={form.errors.mobile}
                readOnly={draft.mobileVerified}
                trailing={draft.mobileVerified ? <Status tone="ok">Confirmed</Status> : undefined}
              />
              {draft.mobileVerified ? (
                <Button
                  variant="secondary"
                  className="otp__send"
                  onClick={() => {
                    update({ mobileVerified: false });
                    window.requestAnimationFrame(() => document.getElementById('mobile')?.focus());
                  }}
                >
                  Change
                </Button>
              ) : (
                <Button id="send-code" variant="secondary" className="otp__send" onClick={send} loading={phase === 'sending'} disabled={phase === 'checking' || (phase === 'sent' && resendIn > 0)}>
                  {phase === 'sending' ? 'Sending' : phase === 'sent' ? (resendIn > 0 ? `Resend in ${resendIn}s` : 'Resend code') : 'Send code'}
                </Button>
              )}
            </div>
            {form.errors.otp && phase === 'idle' && !draft.mobileVerified ? <ValidationMessage id="otp-missing">{form.errors.otp}</ValidationMessage> : null}

            {(phase === 'sent' || phase === 'checking') && !draft.mobileVerified ? (
              <div className="otp__panel reveal">
                <Notice tone="preview" icon="phone" title="No SMS is sent in this preview">
                  Phone verification is not connected yet. Use the code <strong className="otp__code">{PREVIEW_OTP}</strong> to continue.
                </Notice>
                <div className="otp__row">
                  <TextField
                    id="otp"
                    label="6-digit code"
                    inputMode="numeric"
                    autoComplete="one-time-code"
                    maxLength={6}
                    placeholder="••••••"
                    className="control__input control__input--code"
                    value={code}
                    onChange={(v) => {
                      setCode(digits(v).slice(0, 6));
                      setCodeError('');
                    }}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') verify();
                    }}
                    error={codeError || undefined}
                  />
                  <Button variant="primary" className="otp__send" onClick={verify} loading={phase === 'checking'}>
                    {phase === 'checking' ? 'Checking' : 'Confirm number'}
                  </Button>
                </div>
              </div>
            ) : null}
            {draft.mobileVerified ? (
              <p className="otp__done reveal" role="status">
                Number confirmed for this preview. No real verification took place.
              </p>
            ) : null}
          </div>

          <TextField
            id="email"
            label="Email address"
            type="email"
            autoComplete="email"
            inputMode="email"
            placeholder="name@yourboutique.in"
            hint="Application updates and order summaries will go here."
            value={draft.email}
            onChange={(v) => {
              update({ email: v });
              form.clear('email');
            }}
            error={form.errors.email}
          />

          <Checkbox
            id="terms"
            checked={draft.termsAccepted}
            onChange={(v) => {
              update({ termsAccepted: v });
              form.clear('terms');
            }}
            error={form.errors.terms}
          >
            I agree to the MYOON Seller Terms and Privacy Policy.
            <span className="check__sub">Both documents are still being drafted. They will be linked here before launch.</span>
          </Checkbox>
        </div>
      </div>

      <Notice tone="secure" title="What happens with these details">
        This preview does not create an account, send messages or share anything you type. Once sign-in is connected, your number is how you return to this application.
      </Notice>
    </OnboardingLayout>
  );
}
