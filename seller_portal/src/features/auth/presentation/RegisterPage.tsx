import { useEffect, useRef, useState, type SyntheticEvent } from 'react';
import { Link, Navigate, useNavigate } from 'react-router';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { ContactEmailSchema, isRepositoryError } from '@myoon/contracts';
import { BrandMark } from '../../../app/layout/Brand';
import { FixtureBanner } from '../../../app/layout/FixtureBanner';
import { useRepositories } from '../../../app/repositories';
import { Icon } from '../../../shared/ui/Icon';
import { LoadingState } from '../../../shared/ui/States';
import { RegisterDevPanel } from './RegisterDevPanel';
import { FieldShell, OtpInput } from './OtpFields';
import { clock, digitsOnly, groupMobile } from './otp-format';
import { RegisterIcon, type RegisterIconName } from './RegisterIcons';
import { INDIAN_MOBILE_PATTERN, OTP_LENGTH, type EmailCodeChallenge, type OtpChallenge } from '../domain/registration-repository';
import { useSessionQuery } from '../session-queries';
import '../../../shared/styles/register.css';

type Step = 'mobile' | 'otp' | 'email' | 'email-code';
type Field = 'mobile' | 'otp' | 'email' | 'emailCode';

/** Where a newly created account continues: Screen 2 of the seven-screen onboarding. */
const NEXT_SCREEN = '/onboarding/business';

const ONBOARDING_STEPS = 7;
const CURRENT_ONBOARDING_STEP = 1;
const STEP_COPY: Readonly<Record<Step, { title: string; description: string }>> = {
  mobile: { title: 'Create your seller account', description: '' },
  otp: { title: 'Verify your mobile number', description: 'Enter the OTP sent to' },
  email: { title: 'Add your email address', description: 'Order updates and account notices are sent here.' },
  'email-code': { title: 'Verify your email address', description: '' },
};
const FIRST_FIELD: Readonly<Record<Step, string>> = { mobile: 'reg-mobile', otp: 'reg-otp', email: 'reg-email', 'email-code': 'reg-email-code' };
const FIELD_ID: Readonly<Record<Field, string>> = { mobile: 'reg-mobile', otp: 'reg-otp', email: 'reg-email', emailCode: 'reg-email-code' };
const FEATURES: readonly { icon: RegisterIconName; label: string }[] = [
  { icon: 'userPlus', label: 'Easy onboarding' },
  { icon: 'package', label: 'Inventory control' },
  { icon: 'clipboardCheck', label: 'Order management' },
];


interface Problem {
  message: string;
  /** The field the message belongs to; null for a problem with the whole step. */
  field: Field | null;
  expired?: boolean;
  /** The verification is no longer valid: start again from the number. */
  restart?: boolean;
}

function describe(error: unknown, field: Field): Problem {
  if (!isRepositoryError(error)) return { message: 'Something went wrong and nothing was saved. Try again.', field: null };
  switch (error.code) {
    case 'OTP_INCORRECT':
      return { message: 'That OTP is not correct. Check it and try again.', field: 'otp' };
    case 'OTP_EXPIRED':
      return { message: 'This OTP has expired. Request a new one.', field: 'otp', expired: true };
    case 'OTP_RESEND_TOO_SOON':
      return { message: 'An OTP was sent a moment ago. Wait a little before asking for another.', field: null };
    case 'REGISTRATION_EXPIRED':
      return { message: 'Your verification has expired. Verify your mobile number again.', field: null, restart: true };
    case 'EMAIL_CODE_INCORRECT':
      return { message: 'That code is not correct. Check it and try again.', field: 'emailCode' };
    case 'EMAIL_CODE_EXPIRED':
      return { message: 'This code has expired. Request a new one.', field: 'emailCode', expired: true };
    case 'EMAIL_CODE_RESEND_TOO_SOON':
      return { message: 'A code was requested a moment ago. Wait a little before asking for another.', field: null };
    case 'EMAIL_NOT_VERIFIED':
      return { message: 'Verify your email address before continuing.', field: null };
    case 'EMAIL_CODE_LOCKED':
      return { message: 'Too many incorrect codes. Request a new code.', field: 'emailCode', expired: true };
    case 'EMAIL_CODE_LIMIT_REACHED':
      return { message: 'Too many codes were requested. Wait an hour, then try again.', field: null };
    case 'EMAIL_DELIVERY_FAILED':
      return { message: 'The email could not be sent. Check the address and try again.', field: 'email' };
    default:
      break;
  }
  if (error.kind === 'not_configured') {
    const what = field === 'email' || field === 'emailCode' ? 'Email verification' : 'Mobile verification';
    return { message: `${what} is not connected in this build yet, so an account cannot be created here.`, field: null };
  }
  if (error.kind === 'unreachable') return { message: 'MYOON could not be reached. Check your connection and try again.', field: null };
  if (error.kind === 'invalid') return { message: error.message, field };
  return { message: 'Something went wrong and nothing was saved. Try again.', field: null };
}

/**
 * `/register` — Screen 1 of seller onboarding: mobile number, OTP, then email, as three
 * states of one card.
 *
 * Verification goes through the PROPOSED registration port. Only the fixture adapter
 * implements it, so outside fixture mode the screen says it is not connected and creates
 * nothing. The screen never learns whether a number has an account until its OTP is proved;
 * an existing account is then signed in and routed by the normal landing rule.
 */
export function RegisterPage() {
  const { registration, fixtureControls } = useRepositories();
  const sessionQuery = useSessionQuery();
  const queryClient = useQueryClient();
  const navigate = useNavigate();

  const [step, setStep] = useState<Step>('mobile');
  const [mobile, setMobile] = useState('');
  const [code, setCode] = useState('');
  const [email, setEmail] = useState('');
  const [challenge, setChallenge] = useState<OtpChallenge | null>(null);
  const [token, setToken] = useState<string | null>(null);
  const [emailChallenge, setEmailChallenge] = useState<EmailCodeChallenge | null>(null);
  const [emailCode, setEmailCode] = useState('');
  /** True only after the code for the current address was accepted. */
  const [emailVerified, setEmailVerified] = useState(false);
  const [problem, setProblem] = useState<Problem | null>(null);
  const [resendIn, setResendIn] = useState(0);
  /** Set once registration has signed the seller in, so the redirect below goes to the same place. */
  const [leavingTo, setLeavingTo] = useState<string | null>(null);
  const shown = useRef<Step>('mobile');
  const inFlight = useRef(false);

  const request = useMutation({ mutationFn: (input: { mobile: string }) => registration.requestOtp(input) });
  const verify = useMutation({ mutationFn: (input: { challengeId: string; code: string }) => registration.verifyOtp(input) });
  const requestEmail = useMutation({ mutationFn: (input: { registrationToken: string; email: string }) => registration.requestEmailCode(input) });
  const verifyEmail = useMutation({ mutationFn: (input: { challengeId: string; code: string }) => registration.verifyEmailCode(input) });
  const complete = useMutation({ mutationFn: (input: { registrationToken: string; email: string }) => registration.complete(input) });
  const busy = request.isPending || verify.isPending || requestEmail.isPending || verifyEmail.isPending || complete.isPending;

  // Step 02B: a signed-in caller may have an unfinished registration (e.g. after a reload). It is
  // continued at the email step, never discarded; anyone else follows the normal landing rule.
  const signedIn = sessionQuery.data != null;
  const resume = useMutation({
    mutationFn: () => registration.resume(),
    onSuccess: (resumed) => {
      if (resumed === null) return;
      setToken(resumed.registrationToken);
      setMobile(resumed.mobile ?? '');
      setEmail(resumed.email ?? '');
      if (resumed.emailVerified && resumed.email !== null) {
        // Proved before the interruption: only account completion is left.
        setEmailVerified(true);
        setEmailChallenge({ challengeId: 'resumed', resendAfterSeconds: 0, expiresInSeconds: 0, delivery: 'sent' });
        setStep('email-code');
      } else {
        setStep('email');
      }
    },
  });
  const shouldResume = signedIn && leavingTo === null && token === null;
  const { isIdle: resumeIdle, mutate: startResume } = resume;
  useEffect(() => {
    if (shouldResume && resumeIdle) startResume();
  }, [shouldResume, resumeIdle, startResume]);

  useEffect(() => {
    if (resendIn <= 0) return;
    const timer = window.setTimeout(() => {
      setResendIn((seconds) => seconds - 1);
    }, 1000);
    return () => {
      window.clearTimeout(timer);
    };
  }, [resendIn]);

  // A new state puts the cursor in its first field. Nothing moves on first load.
  useEffect(() => {
    if (shown.current === step) return;
    shown.current = step;
    document.getElementById(FIRST_FIELD[step])?.focus();
  }, [step]);

  if (signedIn && token === null) {
    const resuming = resume.isIdle || resume.isPending || (resume.isSuccess && resume.data !== null);
    if (leavingTo === null && resuming) return <LoadingState label="Checking your registration" />;
    return <Navigate to={leavingTo ?? '/'} replace />;
  }

  const fail = (error: unknown, field: Field) => {
    const next = describe(error, field);
    setProblem(next);
    if (next.expired === true) setResendIn(0);
    if (next.restart === true) {
      setToken(null);
      setCode('');
      setEmailChallenge(null);
      setEmailCode('');
      setEmailVerified(false);
      setStep('mobile');
    } else if (next.field !== null) {
      document.getElementById(FIELD_ID[next.field])?.focus();
    }
  };

  /**
   * The session now exists: drop every cached query, then go on. An existing account goes to
   * the landing rule ('/'); a new one continues to Screen 2.
   */
  const enter = async (to: string) => {
    setLeavingTo(to);
    queryClient.clear();
    await navigate(to, { replace: true });
  };

  const sendOtp = async () => {
    if (!INDIAN_MOBILE_PATTERN.test(mobile)) {
      setProblem({ message: 'Enter a valid 10-digit mobile number.', field: 'mobile' });
      document.getElementById('reg-mobile')?.focus();
      return;
    }
    setProblem(null);
    try {
      const next = await request.mutateAsync({ mobile });
      setChallenge(next);
      setCode('');
      setResendIn(next.resendAfterSeconds);
      setStep('otp');
    } catch (error) {
      fail(error, 'mobile');
    }
  };

  const verifyOtp = async () => {
    if (challenge === null) return;
    if (code.length !== OTP_LENGTH) {
      setProblem({ message: `Enter all ${String(OTP_LENGTH)} digits of the OTP.`, field: 'otp' });
      document.getElementById('reg-otp')?.focus();
      return;
    }
    setProblem(null);
    try {
      const result = await verify.mutateAsync({ challengeId: challenge.challengeId, code });
      if (result.outcome === 'existing_account') {
        await enter('/');
        return;
      }
      setToken(result.registrationToken);
      setStep('email');
    } catch (error) {
      setCode('');
      fail(error, 'otp');
    }
  };

  const sendEmailCode = async () => {
    if (token === null) return;
    const value = email.trim();
    if (value === '') {
      setProblem({ message: 'Enter your email address.', field: 'email' });
      document.getElementById('reg-email')?.focus();
      return;
    }
    if (!ContactEmailSchema.safeParse(value).success) {
      setProblem({ message: 'Enter a valid email address, like you@yourstore.in.', field: 'email' });
      document.getElementById('reg-email')?.focus();
      return;
    }
    setProblem(null);
    try {
      const next = await requestEmail.mutateAsync({ registrationToken: token, email: value });
      setEmailChallenge(next);
      setEmailCode('');
      setEmailVerified(false);
      setResendIn(next.resendAfterSeconds);
      setStep('email-code');
    } catch (error) {
      fail(error, step === 'email-code' ? 'emailCode' : 'email');
    }
  };

  /** Proves the code (once), then creates the account. A failed account step can be retried without a new code. */
  const verifyEmailAndFinish = async () => {
    if (token === null || emailChallenge === null) return;
    if (!emailVerified) {
      if (emailCode.length !== OTP_LENGTH) {
        setProblem({ message: `Enter all ${String(OTP_LENGTH)} digits of the code.`, field: 'emailCode' });
        document.getElementById('reg-email-code')?.focus();
        return;
      }
      setProblem(null);
      try {
        await verifyEmail.mutateAsync({ challengeId: emailChallenge.challengeId, code: emailCode });
        setEmailVerified(true);
      } catch (error) {
        setEmailCode('');
        fail(error, 'emailCode');
        return;
      }
    }
    setProblem(null);
    try {
      await complete.mutateAsync({ registrationToken: token, email: email.trim() });
      await enter(NEXT_SCREEN);
    } catch (error) {
      fail(error, 'email');
    }
  };

  /** One request at a time, even when two submits arrive before the button re-renders as disabled. */
  const once = (action: () => Promise<void>) => {
    if (inFlight.current) return;
    inFlight.current = true;
    void action().finally(() => {
      inFlight.current = false;
    });
  };

  const onSubmit = (event: SyntheticEvent) => {
    event.preventDefault();
    once(step === 'mobile' ? sendOtp : step === 'otp' ? verifyOtp : step === 'email' ? sendEmailCode : verifyEmailAndFinish);
  };

  const editMobile = () => {
    setProblem(null);
    setCode('');
    setStep('mobile');
  };

  /** Back to the address, kept as typed. Any code or proof for it no longer counts. */
  const editEmail = () => {
    setProblem(null);
    setEmailChallenge(null);
    setEmailCode('');
    setEmailVerified(false);
    setResendIn(0);
    setStep('email');
  };

  const errorFor = (field: Field) => (problem?.field === field ? problem.message : undefined);
  const number = `+91 ${groupMobile(mobile)}`;
  const copy = STEP_COPY[step];

  return (
    <div className="reg">
      <FixtureBanner />

      <header className="reg-header">
        <BrandMark />
        <p className="reg-header__signin">
          <span className="reg-header__lead">Already selling on MYOON?</span>{' '}
          <Link className="reg-link reg-link--strong" to="/sign-in">
            Sign in
          </Link>
        </p>
      </header>

      <main className="reg__main">
        <div className="reg-hero">
          <p className="reg-hero__title">
            Start selling <br />
            on <span className="reg-hero__brand">MYOON</span>
          </p>
          <p className="reg-hero__lede">Open your online store, reach more customers, and manage your business—all in one place.</p>
          <ul className="reg-features">
            {FEATURES.map((feature) => (
              <li key={feature.icon} className="reg-feature">
                <RegisterIcon name={feature.icon} size={32} />
                <span>{feature.label}</span>
              </li>
            ))}
          </ul>
        </div>

        <div className="reg__aside">
          <section className="reg__card" aria-labelledby="reg-title">
            <div className="reg__card-icon" aria-hidden="true">
              <RegisterIcon name="storefront" size={30} />
            </div>
            <h1 className="reg__title" id="reg-title">
              {copy.title}
            </h1>
            <div className="reg-progress">
              <p className="reg-progress__label">
                Step {CURRENT_ONBOARDING_STEP} of {ONBOARDING_STEPS}
              </p>
              <div className="reg-progress__bar" aria-hidden="true">
                {Array.from({ length: ONBOARDING_STEPS }, (_, index) => {
                  const stepNumber = index + 1;
                  const state =
                    stepNumber < CURRENT_ONBOARDING_STEP
                      ? 'is-complete'
                      : stepNumber === CURRENT_ONBOARDING_STEP
                        ? 'is-current'
                        : undefined;
                  return <span key={stepNumber} className={state} />;
                })}
              </div>
            </div>
            {step === 'otp' ? (
              <p className="reg__description">
                {copy.description} <strong className="reg__number">{number}</strong>.{' '}
                <button type="button" className="reg-link reg-link--inline" onClick={editMobile} disabled={busy}>
                  Edit number
                </button>
              </p>
            ) : null}
            {step === 'email' ? <p className="reg__description">{copy.description}</p> : null}
            {step === 'email-code' ? (
              <p className="reg__description">
                {/* The fixture wording is compiled out of release builds, which never get a simulated delivery. */}
                {emailChallenge?.delivery === 'simulated' && (!import.meta.env.PROD || import.meta.env.MODE === 'fixtures')
                  ? 'This preview sends no email. Enter the test code for'
                  : 'Enter the 6-digit code we sent to'}{' '}
                <strong className="reg__number">{email.trim()}</strong>.{' '}
                <button type="button" className="reg-link reg-link--inline" onClick={editEmail} disabled={busy}>
                  Change email
                </button>
              </p>
            ) : null}

            {problem !== null && problem.field === null ? (
              <div className="reg-alert" role="alert">
                <Icon name="alert" size={18} />
                <p>{problem.message}</p>
              </div>
            ) : null}

            <form className="reg-form" noValidate onSubmit={onSubmit}>
              {step === 'mobile' ? (
                <>
                  <FieldShell id="reg-mobile" label="Mobile number" error={errorFor('mobile')}>
                    <div className="reg-control">
                      <span className="reg-control__prefix" aria-hidden="true">
                        +91
                      </span>
                      <input
                        id="reg-mobile"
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
                        aria-describedby={errorFor('mobile') !== undefined ? 'reg-mobile-error reg-mobile-hint' : 'reg-mobile-hint'}
                        onChange={(event) => {
                          setMobile(digitsOnly(event.target.value).slice(0, 10));
                          if (problem?.field === 'mobile') setProblem(null);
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
              ) : null}

              {step === 'otp' ? (
                <>
                  <FieldShell id="reg-otp" label="6-digit OTP" error={errorFor('otp')}>
                    <OtpInput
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
                    <span>{verify.isPending ? 'Verifying' : 'Verify and continue'}</span>
                    {verify.isPending ? null : <RegisterIcon name="arrowRight" size={18} />}
                  </button>
                </>
              ) : null}

              {step === 'email' ? (
                <>
                  <FieldShell id="reg-email" label="Email address" error={errorFor('email')}>
                    <div className="reg-control">
                      <input
                        id="reg-email"
                        name="email"
                        className="reg-control__input"
                        type="email"
                        inputMode="email"
                        autoComplete="email"
                        value={email}
                        disabled={busy}
                        aria-invalid={errorFor('email') !== undefined || undefined}
                        aria-describedby={errorFor('email') !== undefined ? 'reg-email-error' : undefined}
                        onChange={(event) => {
                          setEmail(event.target.value);
                          if (problem?.field === 'email') setProblem(null);
                        }}
                      />
                    </div>
                  </FieldShell>
                  <button type="submit" className="reg-btn" disabled={busy} aria-busy={requestEmail.isPending || undefined}>
                    {requestEmail.isPending ? <span className="reg-spinner" aria-hidden="true" /> : null}
                    <span>{requestEmail.isPending ? 'Getting code' : 'Continue'}</span>
                    {requestEmail.isPending ? null : <RegisterIcon name="arrowRight" size={18} />}
                  </button>
                </>
              ) : null}

              {step === 'email-code' ? (
                <>
                  <FieldShell id="reg-email-code" label="6-digit email code" error={errorFor('emailCode')}>
                    <OtpInput
                      id="reg-email-code"
                      name="emailCode"
                      value={emailCode}
                      invalid={errorFor('emailCode') !== undefined}
                      disabled={busy || emailVerified}
                      onChange={(next) => {
                        setEmailCode(next);
                        if (problem?.field === 'emailCode' && next !== '') setProblem(null);
                      }}
                    />
                  </FieldShell>
                  <button type="submit" className="reg-btn" disabled={busy} aria-busy={verifyEmail.isPending || complete.isPending || undefined}>
                    {verifyEmail.isPending || complete.isPending ? <span className="reg-spinner" aria-hidden="true" /> : null}
                    <span>{verifyEmail.isPending ? 'Verifying' : complete.isPending ? 'Creating account' : 'Verify and continue'}</span>
                    {verifyEmail.isPending || complete.isPending ? null : <RegisterIcon name="arrowRight" size={18} />}
                  </button>
                </>
              ) : null}
            </form>

            <div className="reg__note">
              {step === 'mobile' ? <p id="reg-mobile-hint">We’ll text a 6-digit code to confirm it’s yours.</p> : null}
              {step === 'otp' ? (
                resendIn > 0 ? (
                  <p>
                    Resend OTP in <span className="reg__timer">{clock(resendIn)}</span>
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
                      Resend OTP
                    </button>
                  </p>
                )
              ) : null}
              {step === 'email' ? (
                <p className="reg__verified">
                  <Icon name="check" size={16} />
                  {number} verified
                </p>
              ) : null}
              {step === 'email-code' ? (
                emailVerified ? (
                  <p className="reg__verified">
                    <Icon name="check" size={16} />
                    {email.trim()} verified
                  </p>
                ) : resendIn > 0 ? (
                  <p>
                    Request a new code in <span className="reg__timer">{clock(resendIn)}</span>
                  </p>
                ) : (
                  <p>
                    Need a new code?{' '}
                    <button
                      type="button"
                      className="reg-link"
                      disabled={busy}
                      onClick={() => {
                        once(sendEmailCode);
                      }}
                    >
                      Request another code
                    </button>
                  </p>
                )
              ) : null}
            </div>
          </section>
        </div>
      </main>

      {(!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') && fixtureControls !== null ? (
        <RegisterDevPanel registration={fixtureControls.registration} />
      ) : null}
    </div>
  );
}
