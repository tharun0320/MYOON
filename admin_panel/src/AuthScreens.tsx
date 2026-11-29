import { useState } from 'react';
import type { SubmitEvent, ReactNode } from 'react';
import { formText } from './forms';
import type { AdminApi, TotpFactor } from './api';
import { errorText } from './errors';
import type { PasswordLink } from './guard';

export function Brand() {
  return (
    <div className="brand" aria-label="MYOON Admin">
      <img src="/myoon-mark.png" width="38" height="38" alt="" />
      <span>MYOON <small>Admin</small></span>
    </div>
  );
}

export function AuthFrame({ children }: { children: ReactNode }) {
  return (
    <main className="auth-layout">
      <aside className="auth-aside">
        <Brand />
        <div className="auth-aside-copy">
          <div className="aside-rule" />
          <p>Employee<br />Operations</p>
          <span>MYOON’s internal workspace for authorized employees.</span>
        </div>
        <span className="environment"><i /> Local environment</span>
      </aside>
      <section className="auth-main">
        <div className="auth-content">{children}</div>
      </section>
    </main>
  );
}

export function Notice({ text, tone = 'error' }: { text: string; tone?: 'error' | 'success' }) {
  return <p className={`notice notice-${tone}`} role={tone === 'error' ? 'alert' : 'status'}>{text}</p>;
}

export function CodeField({ label = 'Authenticator code' }: { label?: string }) {
  return (
    <label className="field">
      <span>{label}</span>
      <input name="code" className="code-input" type="text" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} placeholder="000000" required />
    </label>
  );
}

export function LoginForm({ api, initialEmail, notice, onFactor }: {
  api: AdminApi;
  initialEmail: string;
  notice: string;
  onFactor: (factor: TotpFactor) => void;
}) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const passwordField = event.currentTarget.elements.namedItem('password');
    if (passwordField instanceof HTMLInputElement) passwordField.value = '';
    setBusy(true);
    setError('');
    try {
      onFactor(await api.signIn(formText(form, 'email').trim(), formText(form, 'password')));
    } catch (problem) {
      setError(errorText(problem));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <h1>Employee sign in</h1>
      <p className="auth-intro">Use your company email and password to continue.</p>
      {notice && !error && <Notice text={notice} tone="success" />}
      {error && <Notice text={error} />}
      <form className="form-stack" onSubmit={(event) => void submit(event)}>
        <label className="field" htmlFor="employee-email"><span>Work email</span>
          <input id="employee-email" name="email" type="email" autoComplete="username" defaultValue={initialEmail} required />
        </label>
        <label className="field" htmlFor="employee-password"><span>Password</span>
          <input id="employee-password" name="password" type="password" autoComplete="current-password" required />
        </label>
        <button className="button primary" type="submit" disabled={busy}>{busy ? 'Signing in…' : 'Continue'}</button>
      </form>
      <p className="auth-help">Need access or account recovery? Contact your Super Admin.</p>
    </>
  );
}

export function MultiFactorForm({ factor, onVerified, onCancel }: {
  factor: TotpFactor;
  onVerified: (code: string) => Promise<void>;
  onCancel: () => void;
}) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const setup = factor.enrollment;

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    event.currentTarget.reset();
    setBusy(true);
    setError('');
    try {
      await onVerified(formText(form, 'code'));
    } catch (problem) {
      setError(errorText(problem));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <h1>{setup ? 'Set up your authenticator' : 'Verify your sign-in'}</h1>
      <p className="auth-intro">{setup ? 'Add MYOON Admin to your authenticator app, then enter its six-digit code.' : 'Enter the six-digit code from your authenticator app.'}</p>
      {setup && (
        <div className="totp-credentials">
          <img src={setup.qr} className="totp-qr" width="160" height="160" alt="Scan this QR code with your authenticator app" />
          <details><summary>Enter a setup key manually</summary><code className="totp-secret">{setup.secret}</code></details>
        </div>
      )}
      {error && <Notice text={error} />}
      <form className="form-stack" onSubmit={(event) => void submit(event)}>
        <CodeField />
        <button className="button primary" type="submit" disabled={busy}>{busy ? 'Verifying…' : 'Verify and sign in'}</button>
        <button className="button text-button" type="button" onClick={onCancel} disabled={busy}>Back to sign in</button>
      </form>
    </>
  );
}

export function PasswordLinkForm({ api, type, available, claimLink, onComplete, onCancel }: {
  api: AdminApi;
  type: PasswordLink['type'];
  available: boolean;
  claimLink: () => PasswordLink | null;
  onComplete: (email: string) => void;
  onCancel: () => void;
}) {
  const [canOpen, setCanOpen] = useState(available);
  const [email, setEmail] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const invite = type === 'invite';

  async function openLink() {
    if (busy || !canOpen) return;
    const link = claimLink();
    if (!link) return;
    setBusy(true);
    setCanOpen(false);
    try {
      setEmail(await api.openPasswordLink(link));
    } catch (problem) {
      setError(errorText(problem));
    } finally {
      setBusy(false);
    }
  }

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const fields = new FormData(event.currentTarget);
    const password = formText(fields, 'password');
    if (password.length < 12) {
      setError('Use at least 12 characters.');
      return;
    }
    if (password !== formText(fields, 'passwordAgain')) {
      setError('The passwords must match.');
      return;
    }
    event.currentTarget.reset();
    setBusy(true);
    setError('');
    try {
      await api.setPassword(password);
      onComplete(email);
    } catch (problem) {
      setError(errorText(problem));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <h1>{invite ? 'Accept your invitation' : 'Recover your account'}</h1>
      <p className="auth-intro">{email ? `Set a password for ${email}. Sign in with it to set up your authenticator.` : 'Continue using the one-time link sent to your work email.'}</p>
      {(error || (!canOpen && !email && !busy)) && <Notice text={error || 'This link is missing or expired. Ask a Super Admin for a new link.'} />}
      {email ? (
        <form className="form-stack" onSubmit={(event) => void submit(event)}>
          <div className="field"><label htmlFor="new-password">New password</label>
            <input id="new-password" name="password" type="password" autoComplete="new-password" minLength={12} aria-describedby="password-length" required />
            <small id="password-length">Use at least 12 characters.</small>
          </div>
          <label className="field"><span>Confirm password</span>
            <input name="passwordAgain" type="password" autoComplete="new-password" minLength={12} required />
          </label>
          <button className="button primary" type="submit" disabled={busy}>{busy ? 'Saving…' : 'Save password'}</button>
        </form>
      ) : (canOpen || busy) && <button className="button primary" type="button" disabled={busy} onClick={() => void openLink()}>{busy ? 'Checking link…' : 'Continue'}</button>}
      <button className="button text-button auth-back" type="button" disabled={busy} onClick={onCancel}>Back to sign in</button>
    </>
  );
}
