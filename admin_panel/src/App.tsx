import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { useCallback, useEffect, useRef, useState } from 'react';
import { Link, Navigate, NavLink, Route, Routes, useNavigate } from 'react-router';
import type { AdminContext } from '@myoon/contracts';
import type { AdminApi, TotpFactor } from './api';
import { AdminFailure } from './errors';
import { AuthFrame, Brand, LoginForm, MultiFactorForm, PasswordLinkForm } from './AuthScreens';
import { AuditPage, EmployeesPage } from './EmployeePages';
import type { PasswordLink } from './guard';
import { formatTime, roles } from './labels';

const futureModules = ['Seller applications', 'Store activation', 'Product moderation', 'Finance and payouts'];
const idleLimit = 15 * 60_000;

type AuthPhase =
  | { name: 'link'; type: PasswordLink['type'] }
  | { name: 'login'; email: string; notice: string }
  | { name: 'mfa'; factor: TotpFactor }
  | { name: 'protected'; context: AdminContext; factorId: string }
  | { name: 'closing' };

function loginState(notice = '', email = ''): AuthPhase {
  return { name: 'login', email, notice };
}

export function App({ api, passwordLink, claimPasswordLink }: {
  api: AdminApi | null;
  passwordLink: { type: PasswordLink['type']; available: boolean } | null;
  claimPasswordLink: () => PasswordLink | null;
}) {
  const navigate = useNavigate();
  const [phase, setPhase] = useState<AuthPhase>(() => passwordLink ? { name: 'link', type: passwordLink.type } : loginState());

  useEffect(() => api?.onSignedOut(() => {
    setPhase((current) => current.name === 'protected' || current.name === 'mfa' ? loginState('Sign in again to continue.') : current);
  }), [api]);

  const leave = useCallback(async (endSession: boolean, notice = '', email = '') => {
    claimPasswordLink();
    setPhase({ name: 'closing' });
    try {
      await api?.signOut(endSession);
    } finally {
      setPhase(loginState(notice, email));
    }
  }, [api, claimPasswordLink]);

  const endSession = useCallback((notice?: string) => {
    void leave(true, notice);
  }, [leave]);

  if (!api) return (
    <AuthFrame>
      <h1>Local admin unavailable</h1>
      <p className="auth-intro">Open this app at http://localhost:5175 with the local Admin Panel Supabase settings configured.</p>
    </AuthFrame>
  );

  if (phase.name === 'protected') return <AdminWorkspace api={api} initialContext={phase.context} factorId={phase.factorId} onLeave={endSession} />;

  return (
    <AuthFrame>
      {phase.name === 'link' && <PasswordLinkForm api={api} type={phase.type} available={passwordLink?.available ?? false} claimLink={claimPasswordLink} onCancel={() => { void navigate('/', { replace: true }); void leave(false); }} onComplete={(email) => {
        void navigate('/', { replace: true });
        setPhase(loginState('Password saved. Sign in with your work email and new password.', email));
      }} />}
      {phase.name === 'login' && <LoginForm api={api} initialEmail={phase.email} notice={phase.notice} onFactor={(factor) => { setPhase({ name: 'mfa', factor }); }} />}
      {phase.name === 'mfa' && <MultiFactorForm factor={phase.factor} onCancel={() => void leave(false)} onVerified={async (code) => {
        await api.verifyCode(phase.factor.factorId, code);
        try {
          const context = await api.start();
          setPhase({ name: 'protected', context, factorId: phase.factor.factorId });
        } catch (problem) {
          if (problem instanceof AdminFailure && problem.kind === 'access') {
            await leave(true, 'This account could not open an Admin Panel session. Contact your Super Admin.');
            return;
          }
          throw problem;
        }
      }} />}
      {phase.name === 'closing' && <p className="auth-intro" role="status">Closing your session…</p>}
    </AuthFrame>
  );
}

function AdminWorkspace({ api, initialContext, factorId, onLeave }: {
  api: AdminApi;
  initialContext: AdminContext;
  factorId: string;
  onLeave: (notice?: string) => void;
}) {
  const [context, setContext] = useState<AdminContext | null>(initialContext);
  const denyAccess = useRef<(() => void) | null>(null);
  const [queryClient] = useState(() => new QueryClient({
    defaultOptions: { queries: { retry: false, refetchOnWindowFocus: false, refetchOnReconnect: false, gcTime: 0 } },
  }));

  useEffect(() => {
    let request: AbortController | null = null;
    let sessionExpiresAt = Date.parse(initialContext.expiresAt);
    let lastInteraction = Date.now();
    let lastValidated = lastInteraction;
    let covered = false;
    let stopped = false;

    function cover(): void {
      request?.abort();
      request = null;
      covered = true;
      queryClient.clear();
      setContext(null);
    }

    function expire(): void {
      if (stopped) return;
      stopped = true;
      cover();
      onLeave('Your admin session ended. Sign in again to continue.');
    }

    function expired(now: number): boolean {
      return now >= sessionExpiresAt || now - lastInteraction >= idleLimit;
    }

    function validate(): void {
      if (stopped) return;
      const now = Date.now();
      if (expired(now)) {
        expire();
        return;
      }
      if (document.visibilityState !== 'visible' || !document.hasFocus() || request) return;
      const check = new AbortController();
      request = check;
      void api.context(check.signal).then((result) => {
        if (check.signal.aborted || stopped) return;
        if (result.userId !== initialContext.userId || result.role !== initialContext.role) {
          expire();
          return;
        }
        sessionExpiresAt = Date.parse(result.expiresAt);
        lastValidated = now;
        covered = false;
        setContext(result);
      }).catch(() => {
        if (!check.signal.aborted) expire();
      }).finally(() => {
        if (request === check) request = null;
      });
    }

    function focus(): void {
      if (covered) validate();
    }

    function visibility(): void {
      if (document.visibilityState !== 'visible' || !document.hasFocus()) cover();
      else focus();
    }

    function interact(): void {
      const now = Date.now();
      if (expired(now)) {
        expire();
        return;
      }
      lastInteraction = now;
    }

    denyAccess.current = expire;
    const interval = window.setInterval(() => {
      if (stopped) return;
      const now = Date.now();
      if (expired(now)) expire();
      else if (!covered && document.hasFocus() && lastInteraction > lastValidated && now - lastValidated >= 30_000) validate();
    }, 1000);
    window.addEventListener('blur', cover);
    window.addEventListener('focus', focus);
    document.addEventListener('visibilitychange', visibility);
    window.addEventListener('pointerdown', interact);
    window.addEventListener('keydown', interact);
    window.addEventListener('scroll', interact, { passive: true, capture: true });
    if (document.visibilityState !== 'visible' || !document.hasFocus()) cover();
    return () => {
      stopped = true;
      request?.abort();
      queryClient.clear();
      window.clearInterval(interval);
      window.removeEventListener('blur', cover);
      window.removeEventListener('focus', focus);
      document.removeEventListener('visibilitychange', visibility);
      window.removeEventListener('pointerdown', interact);
      window.removeEventListener('keydown', interact);
      window.removeEventListener('scroll', interact, true);
    };
  }, [api, initialContext, onLeave, queryClient]);

  const onDenied = useCallback(() => denyAccess.current?.(), []);
  if (!context) return <AuthFrame><h1>Session locked</h1><p className="auth-intro" role="status">Return to this tab to check your admin access.</p><button className="button secondary" type="button" onClick={() => { onLeave(); }}>Sign out</button></AuthFrame>;

  const canManage = context.capabilities.includes('employees.manage');
  const canAudit = context.capabilities.includes('audit.view');
  return (
    <QueryClientProvider client={queryClient}>
      <div className="workspace">
        <a href="#main-content" className="skip-link">Skip to content</a>
        <aside className="sidebar">
          <Brand />
          <nav aria-label="Admin navigation" className="main-nav">
            <NavLink to="/" end><span className="nav-symbol" aria-hidden="true">⌂</span>Overview</NavLink>
            {canManage && <NavLink to="/employees"><span className="nav-symbol" aria-hidden="true">◎</span>Employees</NavLink>}
            {canAudit && <NavLink to="/audit"><span className="nav-symbol" aria-hidden="true">≡</span>Audit log</NavLink>}
          </nav>
          <span className="environment"><i /> Local environment</span>
        </aside>
        <div className="workspace-body">
          <header className="workspace-header">
            <p>Admin workspace</p>
            <div className="account">
              <span className="account-avatar" aria-hidden="true">{context.email.substring(0, 1).toUpperCase()}</span>
              <div><strong>{context.email}</strong><small>{roles[context.role]}</small></div>
              <button className="button secondary" type="button" onClick={() => { queryClient.clear(); onLeave(); }}>Sign out</button>
            </div>
          </header>
          <main id="main-content" className="workspace-content" tabIndex={-1}>
            <Routes>
              <Route index element={<Dashboard context={context} />} />
              <Route path="employees" element={canManage ? <EmployeesPage api={api} context={context} factorId={factorId} onDenied={onDenied} /> : <Unavailable />} />
              <Route path="audit" element={canAudit ? <AuditPage api={api} onDenied={onDenied} /> : <Unavailable />} />
              <Route path="*" element={<Navigate to="/" replace />} />
            </Routes>
          </main>
        </div>
      </div>
    </QueryClientProvider>
  );
}

function Unavailable() {
  return <div className="page-header"><div><h1>Access unavailable</h1><p>This page requires a different employee role.</p><Link className="text-link" to="/">Return to overview</Link></div></div>;
}

function Dashboard({ context }: { context: AdminContext }) {
  return (
    <>
      <header className="page-header dashboard-header"><div><h1>Admin overview</h1><p>Employee operations for the MYOON local environment.</p></div></header>
      <section className="overview" aria-label="Workspace summary">
        <div className="overview-lead panel">
          <div className="overview-copy"><span className="section-rule" /><h2>Employee access</h2><p>{context.capabilities.includes('employees.manage') ? 'Invite employees, update their roles and manage account access.' : `You’re signed in as ${roles[context.role]}.`}</p>
            {context.capabilities.includes('employees.manage') && <Link className="button overview-button" to="/employees">Manage employees <span aria-hidden="true">→</span></Link>}
          </div>
          <div className="overview-decoration" aria-hidden="true" />
        </div>
        <div className="panel session-panel">
          <span className="badge badge-active"><i /> MFA verified</span>
          <h2>Your admin session</h2>
          <dl><div><dt>Role</dt><dd>{roles[context.role]}</dd></div><div><dt>Session expires</dt><dd><time dateTime={context.expiresAt}>{formatTime(context.expiresAt)}</time></dd></div></dl>
        </div>
      </section>
      <section className="dashboard-tools" aria-labelledby="admin-tools-title">
        <h2 id="admin-tools-title">Workspace modules</h2>
        <div className="module-grid">
          {context.capabilities.includes('audit.view') && <Link className="panel module module-link" to="/audit"><span><strong>Audit log</strong><small>View recent administrative activity</small></span><span aria-hidden="true">→</span></Link>}
          {futureModules.map((module) => <div className="panel module" key={module} aria-disabled="true"><strong>{module}</strong><span className="badge badge-disabled">Unavailable</span></div>)}
        </div>
      </section>
    </>
  );
}
