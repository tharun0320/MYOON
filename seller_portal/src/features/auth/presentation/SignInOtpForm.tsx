import { useEffect, useRef, useState, type SyntheticEvent } from 'react';
import { Link, useNavigate } from 'react-router';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { isRepositoryError } from '@myoon/contracts';
import { Icon } from '../../../shared/ui/Icon';
import { INDIAN_MOBILE_PATTERN, OTP_LENGTH } from '../domain/registration-repository';
import type { SignInOtpChallenge, SignInRepository } from '../domain/sign-in-repository';
import { clearStashedInviteIntent } from '../../team/pending-invite-intent';
import { FieldShell, OtpInput } from './OtpFields';
import { clock, digitsOnly, groupMobile } from './otp-format';
import { RegisterIcon } from './RegisterIcons';

type Field = 'mobile' | 'otp';
interface Problem {
  readonly message: string;
  readonly field: Field | null;
  readonly noSellerAccount?: boolean;
}

// One message for a wrong and an expired code: the server does not tell them apart.
function describe(error: unknown, field: Field): Problem {
  if (isRepositoryError(error)) {
    if (error.code === 'OTP_INCORRECT') return { message: 'That code is not correct or has expired. Check it or request a new one.', field: 'otp' };
    if (error.code === 'OTP_RESEND_TOO_SOON') return { message: 'A code was sent a moment ago. Wait a little before asking for another.', field: null };
    if (error.code === 'RATE_LIMITED') return { message: 'Too many attempts. Wait a few minutes, then try again.', field: null };
    if (error.kind === 'invalid') return { message: error.message, field };
    if (error.kind === 'unreachable') return { message: 'MYOON could not be reached. Check your connection and try again.', field: null };
    if (error.kind === 'not_configured') return { message: error.message, field: null };
  }
  return { message: 'Sign-in did not work. Try again.', field: null };
}

/**
 * The live `/sign-in` card body (Phase 13B §5.2): mobile number, then the 6-digit code. Rendered
 * only when the build has a sign-in backend; otherwise SignInPage keeps its disabled form.
 * Signing in proves identity only. Where the seller lands is decided by `seller_context()`.
 */
export function SignInOtpForm({ signIn, returnTo }: { signIn: SignInRepository; returnTo: string | null }) {
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const [mobile, setMobile] = useState('');
  const [code, setCode] = useState('');
  const [challenge, setChallenge] = useState<SignInOtpChallenge | null>(null);
  const [resendIn, setResendIn] = useState(0);
  const [problem, setProblem] = useState<Problem | null>(null);
  const inFlight = useRef(false);
  const request = useMutation({ mutationFn: (input: { mobile: string }) => signIn.requestOtp(input) });
  const verify = useMutation({ mutationFn: (input: { challengeId: string; code: string }) => signIn.verifyOtp(input) });
  const busy = request.isPending || verify.isPending;
  const step: Field = challenge === null ? 'mobile' : 'otp';

  useEffect(() => {
    if (resendIn <= 0) return;
    const timer = window.setTimeout(() => {
      setResendIn((s) => s - 1);
    }, 1000);
    return () => {
      window.clearTimeout(timer);
    };
  }, [resendIn]);

  useEffect(() => {
    document.getElementById(step === 'mobile' ? 'signin-mobile' : 'signin-otp')?.focus();
  }, [step]);

  const sendOtp = async () => {
    if (!INDIAN_MOBILE_PATTERN.test(mobile)) {
      setProblem({ message: mobile === '' ? 'Enter your 10-digit mobile number.' : 'Enter a valid 10-digit mobile number.', field: 'mobile' });
      document.getElementById('signin-mobile')?.focus();
      return;
    }
    setProblem(null);
    try {
      const next = await request.mutateAsync({ mobile });
      setChallenge(next);
      setCode('');
      setResendIn(next.resendAfterSeconds);
    } catch (error) {
      setProblem(describe(error, 'mobile'));
    }
  };

  const verifyOtp = async () => {
    if (challenge === null) return;
    if (code.length !== OTP_LENGTH) {
      setProblem({ message: `Enter all ${String(OTP_LENGTH)} digits of the code.`, field: 'otp' });
      return;
    }
    setProblem(null);
    try {
      const result = await verify.mutateAsync({ challengeId: challenge.challengeId, code });
      if (result.outcome === 'no_seller_account') {
        setChallenge(null);
        setCode('');
        setProblem({ message: 'This mobile number does not have seller access.', field: null, noSellerAccount: true });
        return;
      }
      // Nothing cached from before sign-in may leak into this account.
      queryClient.clear();
      const target = returnTo ?? '/';
      if (!target.startsWith('/accept-invite')) clearStashedInviteIntent();
      await navigate(target, { replace: true });
    } catch (error) {
      setCode('');
      setProblem(describe(error, 'otp'));
      document.getElementById('signin-otp')?.focus();
    }
  };

  const once = (action: () => Promise<void>) => {
    if (inFlight.current) return;
    inFlight.current = true;
    void action().finally(() => {
      inFlight.current = false;
    });
  };
  const onSubmit = (event: SyntheticEvent) => {
    event.preventDefault();
    once(step === 'mobile' ? sendOtp : verifyOtp);
  };
  const errorFor = (field: Field) => (problem?.field === field ? problem.message : undefined);

  return (
    <>
      {step === 'otp' && challenge !== null ? (
        <p className="signin-card__welcome">
          Enter the code sent to <strong className="reg__number">{challenge.maskedDestination}</strong>.{' '}
          <button
            type="button"
            className="reg-link reg-link--inline"
            disabled={busy}
            onClick={() => {
              setChallenge(null);
              setCode('');
              setProblem(null);
            }}
          >
            Change mobile number
          </button>
        </p>
      ) : null}

      {step === 'otp' && challenge?.delivery === 'simulated' ? (
        <div className="signin-notice" role="note">
          <Icon name="info" size={18} />
          <p>Simulated verification preview. No SMS was sent.</p>
        </div>
      ) : null}

      {problem !== null && problem.field === null ? (
        <div className="reg-alert" role="alert">
          <Icon name="alert" size={18} />
          <p>
            {problem.message}
            {problem.noSellerAccount === true ? (
              <>
                {' '}
                <Link className="reg-link reg-link--strong" to="/register">
                  Create an account
                </Link>
              </>
            ) : null}
          </p>
        </div>
      ) : null}

      <form className="reg-form signin-form" noValidate onSubmit={onSubmit}>
        {step === 'mobile' ? (
          <>
            <FieldShell id="signin-mobile" label="Mobile number" error={errorFor('mobile')}>
              <div className="reg-control">
                <span className="reg-control__prefix" aria-hidden="true">
                  +91
                </span>
                <input
                  id="signin-mobile"
                  name="mobile"
                  className="reg-control__input"
                  type="tel"
                  inputMode="numeric"
                  autoComplete="tel-national"
                  placeholder="Enter your mobile number"
                  maxLength={11}
                  value={groupMobile(mobile)}
                  disabled={busy}
                  aria-invalid={errorFor('mobile') !== undefined || undefined}
                  aria-describedby={errorFor('mobile') !== undefined ? 'signin-mobile-error signin-hint' : 'signin-hint'}
                  onChange={(event) => {
                    setMobile(digitsOnly(event.target.value).slice(0, 10));
                    if (problem !== null) setProblem(null);
                  }}
                />
              </div>
            </FieldShell>
            <button type="submit" className="reg-btn" disabled={busy} aria-busy={request.isPending || undefined}>
              {request.isPending ? <span className="reg-spinner" aria-hidden="true" /> : null}
              <span>{request.isPending ? 'Sending code' : 'Send code'}</span>
              {request.isPending ? null : <RegisterIcon name="arrowRight" size={18} />}
            </button>
          </>
        ) : (
          <>
            <FieldShell id="signin-otp" label="6-digit code" error={errorFor('otp')}>
              <OtpInput
                id="signin-otp"
                value={code}
                invalid={errorFor('otp') !== undefined}
                disabled={busy}
                onChange={(next) => {
                  setCode(next);
                  if (problem?.field === 'otp' && next !== '') setProblem(null);
                }}
              />
            </FieldShell>
            <button type="submit" className="reg-btn" disabled={busy} aria-busy={verify.isPending || undefined}>
              {verify.isPending ? <span className="reg-spinner" aria-hidden="true" /> : null}
              <span>{verify.isPending ? 'Verifying' : 'Verify and sign in'}</span>
              {verify.isPending ? null : <RegisterIcon name="arrowRight" size={18} />}
            </button>
          </>
        )}
      </form>

      <div className="reg__note signin-card__footer">
        {step === 'mobile' ? (
          <p id="signin-hint">Use the mobile number registered with MYOON.</p>
        ) : resendIn > 0 ? (
          <p>
            Resend code in <span className="reg__timer">{clock(resendIn)}</span>
          </p>
        ) : (
          <p>
            Didn’t get it?{' '}
            <button
              type="button"
              className="reg-link"
              disabled={busy}
              onClick={() => {
                once(sendOtp);
              }}
            >
              Resend code
            </button>
          </p>
        )}
      </div>
    </>
  );
}
