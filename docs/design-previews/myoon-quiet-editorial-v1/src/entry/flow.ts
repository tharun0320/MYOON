/**
 * Account entry flow for the preview: create an account or sign in, both by mobile number
 * and a one-time code.
 *
 * NOTHING HERE TALKS TO A PROVIDER. Sending and checking the code are timers, the code is a
 * fixed preview value shown on screen, and "which account this number has" is chosen in the
 * preview bar. The landing rule is the Seller Portal's own (`resolveLanding`, S0 §9.4):
 * one active store → that store; several → the store picker; otherwise an application →
 * its status; otherwise → apply.
 */
import { useCallback, useEffect, useRef, useState } from 'react';

export const PREVIEW_CODE = '246810';

export type Mode = 'create' | 'signin';
export type Stage = 'number' | 'code' | 'email' | 'missing' | 'done';
export type Busy = null | 'sending' | 'verifying' | 'creating';
export type SimAccount = 'none' | 'apply' | 'application' | 'store' | 'stores';

export const SIM_ACCOUNTS: readonly { id: SimAccount; label: string }[] = [
  { id: 'none', label: 'No seller account' },
  { id: 'apply', label: 'Account, no application yet' },
  { id: 'application', label: 'Account with an application' },
  { id: 'store', label: 'Seller with one store' },
  { id: 'stores', label: 'Seller with several stores' },
];

export interface Landing {
  title: string;
  route: string;
  reason: string;
}

const LANDING: Readonly<Record<Exclude<SimAccount, 'none'>, Landing>> = {
  apply: { title: 'Start your application', route: '/apply', reason: 'This account has no application yet.' },
  application: { title: 'Application status', route: '/apply/status', reason: 'This account already has an application.' },
  store: { title: 'Your store', route: '/s/:storeId', reason: 'This account manages one store.' },
  stores: { title: 'Choose a store', route: '/select-store', reason: 'This account manages several stores.' },
};
const AFTER_CREATE: Landing = { title: 'Business details', route: '/apply', reason: 'Step 2 of 7 of your seller application.' };

export interface Outcome {
  kind: 'created' | 'signed-in' | 'existing';
  landing: Landing;
}

export const COPY: Readonly<Record<Mode, { title: string; formTitle: string; lede: string; switchPrompt: string; switchAction: string }>> = {
  create: {
    title: 'Open your boutique on MYOON.',
    formTitle: 'Create your account',
    lede: 'Create your seller account with a mobile number.',
    switchPrompt: 'Already selling on MYOON?',
    switchAction: 'Sign in',
  },
  signin: {
    title: 'Welcome back.',
    formTitle: 'Sign in',
    lede: 'Sign in with your registered mobile number.',
    switchPrompt: 'New to MYOON?',
    switchAction: 'Create an account',
  },
};

export const digits = (value: string) => value.replace(/\D/g, '');
export const formatMobile = (value: string) => (value.length > 5 ? `${value.slice(0, 5)} ${value.slice(5)}` : value);
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

type Errors = Partial<Record<'mobile' | 'code' | 'email', string>>;

export function useEntryFlow(sim: SimAccount) {
  const [mode, setMode] = useState<Mode>('create');
  const [stage, setStage] = useState<Stage>('number');
  const [mobile, setMobile] = useState('');
  const [code, setCode] = useState('');
  const [email, setEmail] = useState('');
  const [errors, setErrors] = useState<Errors>({});
  const [busy, setBusy] = useState<Busy>(null);
  const [resendIn, setResendIn] = useState(0);
  const [resent, setResent] = useState(false);
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  const timer = useRef<number | undefined>(undefined);

  useEffect(() => () => window.clearTimeout(timer.current), []);

  useEffect(() => {
    if (resendIn <= 0) return;
    const t = window.setTimeout(() => setResendIn((s) => s - 1), 1000);
    return () => window.clearTimeout(t);
  }, [resendIn]);

  /** Stands in for a network call. */
  const later = (ms: number, fn: () => void) => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(fn, ms);
  };

  const sendCode = useCallback(() => {
    if (!/^[6-9][0-9]{9}$/.test(mobile)) {
      setErrors({ mobile: 'Enter a 10-digit mobile number.' });
      return;
    }
    setErrors({});
    setBusy('sending');
    later(900, () => {
      setBusy(null);
      setCode('');
      setResent(false);
      setResendIn(30);
      setStage('code');
    });
  }, [mobile]);

  const resend = useCallback(() => {
    setErrors({});
    setCode('');
    setResent(true);
    setResendIn(30);
  }, []);

  const verify = useCallback(() => {
    if (code.length !== 6) {
      setErrors({ code: 'Enter all 6 digits.' });
      return;
    }
    setErrors({});
    setBusy('verifying');
    later(700, () => {
      setBusy(null);
      if (code !== PREVIEW_CODE) {
        setErrors({ code: 'That code doesn’t match. Check it and try again.' });
        return;
      }
      if (sim === 'none') {
        setStage(mode === 'create' ? 'email' : 'missing');
        return;
      }
      setOutcome({ kind: mode === 'create' ? 'existing' : 'signed-in', landing: LANDING[sim] });
      setStage('done');
    });
  }, [code, mode, sim]);

  const createAccount = useCallback(() => {
    const value = email.trim();
    if (value === '') {
      setErrors({ email: 'Enter your email address.' });
      return;
    }
    if (!EMAIL.test(value)) {
      setErrors({ email: 'Enter an email address, like name@shop.in.' });
      return;
    }
    setErrors({});
    setBusy('creating');
    later(900, () => {
      setBusy(null);
      setOutcome({ kind: 'created', landing: AFTER_CREATE });
      setStage('done');
    });
  }, [email]);

  const changeNumber = useCallback(() => {
    setErrors({});
    setCode('');
    setStage('number');
  }, []);

  const switchMode = useCallback(() => {
    window.clearTimeout(timer.current);
    setBusy(null);
    setErrors({});
    setCode('');
    setOutcome(null);
    setStage('number');
    setMode((m) => (m === 'create' ? 'signin' : 'create'));
  }, []);

  /** From "no account uses this number": keep the verified number and finish as a new account. */
  const createWithThisNumber = useCallback(() => {
    setErrors({});
    setMode('create');
    setStage('email');
  }, []);

  const restart = useCallback((next: Mode = 'create') => {
    window.clearTimeout(timer.current);
    setBusy(null);
    setErrors({});
    setMobile('');
    setCode('');
    setEmail('');
    setOutcome(null);
    setMode(next);
    setStage('number');
  }, []);

  return {
    mode,
    stage,
    busy,
    errors,
    mobile,
    code,
    email,
    resendIn,
    resent,
    outcome,
    copy: COPY[mode],
    setMobile: (v: string) => {
      setMobile(digits(v).slice(0, 10));
      setErrors((e) => (e.mobile ? {} : e));
    },
    setCode: (v: string) => {
      setCode(digits(v).slice(0, 6));
      setErrors((e) => (e.code ? {} : e));
    },
    setEmail: (v: string) => {
      setEmail(v);
      setErrors((e) => (e.email ? {} : e));
    },
    sendCode,
    resend,
    verify,
    createAccount,
    changeNumber,
    switchMode,
    createWithThisNumber,
    restart,
  };
}

export type EntryFlow = ReturnType<typeof useEntryFlow>;
