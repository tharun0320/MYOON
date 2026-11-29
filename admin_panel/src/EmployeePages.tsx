import { useQuery } from '@tanstack/react-query';
import { useEffect, useRef, useState } from 'react';
import type { SubmitEvent } from 'react';
import type { AdminContext, AdminEmployee, AdminRole } from '@myoon/contracts';
import { adminRole } from '@myoon/contracts';
import { formText } from './forms';
import type { AdminApi, EmployeeAction } from './api';
import { AdminFailure, errorText } from './errors';
import { CodeField, Notice } from './AuthScreens';
import { formatTime, roles, statuses } from './labels';

const staffActions = {
  set_role: { label: 'Change role', success: 'Employee role changed.' },
  revoke: { label: 'Revoke access', success: 'Employee access revoked.' },
  recover: { label: 'Send recovery', success: 'Recovery email sent.' },
};

type Edit = { action: 'invite' } | { action: keyof typeof staffActions; employee: AdminEmployee };

function EmployeeDialog({ edit, api, factorId, onDone, onDismiss, onFailure }: {
  edit: Edit;
  api: AdminApi;
  factorId: string;
  onDone: (notice: string) => void;
  onDismiss: () => void;
  onFailure: (problem: unknown) => void;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const action = edit.action;
  const title = action === 'invite' ? 'Invite employee' : staffActions[action].label;
  const employee = action === 'invite' ? null : edit.employee;

  useEffect(() => {
    const element = dialog.current;
    element?.showModal();
    return () => element?.close();
  }, []);

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const fields = new FormData(event.currentTarget);
    const reason = formText(fields, 'reason').trim();
    const codeField = event.currentTarget.elements.namedItem('code');
    if (codeField instanceof HTMLInputElement) codeField.value = '';
    if (reason.length < 3 || /\p{Cc}/u.test(reason)) {
      setError('Enter a reason of 3 to 160 characters on a single line.');
      return;
    }
    let request: EmployeeAction;
    if (action === 'invite') {
      request = { action, email: formText(fields, 'email').trim(), role: adminRole.parse(fields.get('role')), reason };
    } else if (action === 'set_role') {
      const role = adminRole.parse(fields.get('role'));
      if (role === edit.employee.role) {
        setError('Select a different role.');
        return;
      }
      request = { action, userId: edit.employee.userId, expectedRevision: edit.employee.revision, role, reason };
    } else {
      request = { action, userId: edit.employee.userId, expectedRevision: edit.employee.revision, reason };
    }
    setBusy(true);
    setError('');
    try {
      await api.verifyCode(factorId, formText(fields, 'code'));
      await api.changeEmployee(request);
      onDone(action === 'invite' ? 'Invitation email sent.' : staffActions[action].success);
    } catch (problem) {
      if (problem instanceof AdminFailure && (problem.kind === 'revision' || problem.kind === 'access')) {
        onFailure(problem);
      } else {
        setError(errorText(problem));
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <dialog ref={dialog} className="action-dialog" aria-labelledby="employee-action-title" onCancel={(event) => {
      event.preventDefault();
      if (!busy) onDismiss();
    }}>
      <h2 id="employee-action-title">{title}</h2>
      {employee && <p className="dialog-description">{employee.email}</p>}
      {action === 'revoke' && <p>Revocation ends the employee’s admin access and active sessions.</p>}
      {action === 'recover' && <p>Confirm the employee’s identity before sending recovery. The employee will need to set a new password and authenticator.</p>}
      {action === 'invite' && <p>Use a dedicated @myoon-admin.test email for the local invitation.</p>}
      {error && <Notice text={error} />}
      <form className="form-stack" onSubmit={(event) => void submit(event)}>
        {action === 'invite' && <label className="field"><span>Work email</span><input name="email" type="email" autoComplete="off" required /></label>}
        {(action === 'set_role' || action === 'invite') && <label className="field"><span>Role</span>
          <select name="role" defaultValue={employee?.role ?? 'verification_officer'}>
            {adminRole.options.map((role: AdminRole) => <option key={role} value={role}>{roles[role]}</option>)}
          </select>
        </label>}
        <label className="field"><span>Reason</span>
          <input name="reason" type="text" minLength={3} maxLength={160} aria-describedby="employee-reason-note" required />
          <small id="employee-reason-note">Saved in the audit log. Keep personal details out of this field.</small>
        </label>
        <div className="step-up"><CodeField label="Current authenticator code" /><p>Use a new code from your authenticator app for each change.</p></div>
        <div className="dialog-actions">
          <button className="button secondary" type="button" disabled={busy} onClick={onDismiss}>Cancel</button>
          <button className={`button ${action === 'revoke' ? 'danger' : 'primary'}`} type="submit" disabled={busy}>{busy ? 'Verifying…' : title}</button>
        </div>
      </form>
    </dialog>
  );
}

export function EmployeesPage({ api, context, factorId, onDenied }: {
  api: AdminApi;
  context: AdminContext;
  factorId: string;
  onDenied: () => void;
}) {
  const result = useQuery({ queryKey: ['admin', 'employees'], queryFn: ({ signal }) => api.employees(signal) });
  const [edit, setEdit] = useState<Edit | null>(null);
  const [feedback, setFeedback] = useState<{ text: string; tone: 'error' | 'success' } | null>(null);
  const queryDenied = result.error instanceof AdminFailure && result.error.kind === 'access';

  useEffect(() => {
    if (queryDenied) onDenied();
  }, [queryDenied, onDenied]);

  function refresh(text: string, tone: 'error' | 'success') {
    setEdit(null);
    setFeedback({ text, tone });
    void result.refetch();
  }

  return (
    <section aria-labelledby="employees-title">
      <header className="page-header">
        <div>
          <h1 id="employees-title">Employees</h1>
          <p>Manage employee invitations, roles, access and recovery.</p>
        </div>
        <button className="button primary" type="button" onClick={() => { setFeedback(null); setEdit({ action: 'invite' }); }}>Invite employee</button>
      </header>
      {feedback && <Notice text={feedback.text} tone={feedback.tone} />}
      <div className="panel">
        <div className="panel-header"><h2>Employee accounts</h2></div>
        {result.isPending && <p className="empty" role="status">Loading employee accounts…</p>}
        {result.isError && <ReadError error={result.error} onRetry={() => void result.refetch()} />}
        {result.isSuccess && result.data.length === 0 && <p className="empty">No employee accounts to show.</p>}
        {result.isSuccess && result.data.length > 0 && (
          <div className="table-scroll" tabIndex={0} aria-label="Employee accounts">
            <table>
              <thead><tr><th scope="col">Work email</th><th scope="col">Role</th><th scope="col">Status</th><th scope="col">Actions</th></tr></thead>
              <tbody>
                {result.data.map((employee) => (
                  <tr key={employee.userId}>
                    <th scope="row">{employee.email}{employee.userId === context.userId && <span className="you-label">You</span>}</th>
                    <td>{roles[employee.role]}</td>
                    <td><span className={`badge badge-${employee.status}`}>{statuses[employee.status]}</span></td>
                    <td>
                      {employee.userId !== context.userId && employee.status !== 'revoked' ? <div className="row-actions">
                        {employee.status === 'active' && <button type="button" aria-label={`Change role for ${employee.email}`} onClick={() => { setEdit({ action: 'set_role', employee }); }}>Change role</button>}
                        {(employee.status === 'active' || employee.status === 'recovery_pending') && <button type="button" aria-label={`Send recovery for ${employee.email}`} onClick={() => { setEdit({ action: 'recover', employee }); }}>Send recovery</button>}
                        <button type="button" aria-label={`Revoke access for ${employee.email}`} onClick={() => { setEdit({ action: 'revoke', employee }); }}>Revoke access</button>
                      </div> : <span className="muted">—</span>}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
      {edit && <EmployeeDialog edit={edit} api={api} factorId={factorId} onDismiss={() => { setEdit(null); }} onDone={(text) => { refresh(text, 'success'); }} onFailure={(problem) => { refresh(errorText(problem), 'error'); }} />}
    </section>
  );
}

function ReadError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  return <div className="read-error"><Notice text={errorText(error)} /><button className="button secondary" type="button" onClick={onRetry}>Try again</button></div>;
}

function auditAction(action: string): string {
  const names: Record<string, string> = {
    bootstrap_reserved: 'Super Admin invite reserved',
    bootstrap_invite_expired: 'Expired initial invite replaced',
    employee_invite_reserved: 'Employee invite reserved',
    employee_invite_expired: 'Expired employee invite replaced',
    employee_invite_bound: 'Employee invite delivered',
    employee_activated: 'Employee activated',
    employee_role_changed: 'Employee role changed',
    employee_revoked: 'Employee access revoked',
    employee_recovery_started: 'Employee recovery started',
    owner_recovery_started: 'Sole Super Admin recovery started',
    employee_recovered: 'Employee recovery completed',
    session_started: 'Admin session started',
    session_ended: 'Admin session ended',
  };
  return Object.hasOwn(names, action) ? names[action] ?? action : action.replace(/[._]/g, ' ').replace(/^./, (letter) => letter.toUpperCase());
}

export function AuditPage({ api, onDenied }: { api: AdminApi; onDenied: () => void }) {
  const result = useQuery({ queryKey: ['admin', 'audit'], queryFn: ({ signal }) => api.audit(signal) });
  const queryDenied = result.error instanceof AdminFailure && result.error.kind === 'access';
  useEffect(() => {
    if (queryDenied) onDenied();
  }, [queryDenied, onDenied]);

  return (
    <section aria-labelledby="audit-title">
      <header className="page-header"><div><h1 id="audit-title">Audit log</h1><p>Read-only history of employee access, account changes and admin sessions.</p></div></header>
      <div className="panel">
        <div className="panel-header"><h2>Recent activity</h2><button className="button secondary" type="button" disabled={result.isFetching} onClick={() => void result.refetch()}>Refresh</button></div>
        {result.isPending && <p className="empty" role="status">Loading audit events…</p>}
        {result.isError && <ReadError error={result.error} onRetry={() => void result.refetch()} />}
        {result.isSuccess && result.data.length === 0 && <p className="empty">No audit events to show.</p>}
        {result.isSuccess && result.data.length > 0 && (
          <div className="table-scroll" tabIndex={0} aria-label="Recent administrative activity">
            <table className="audit-table">
              <thead><tr><th scope="col">Event</th><th scope="col">Time</th><th scope="col">Actor ID</th><th scope="col">Target ID</th><th scope="col">Reason</th></tr></thead>
              <tbody>{result.data.map((event) => <tr key={event.id}>
                <th scope="row">{auditAction(event.action)}</th>
                <td><time dateTime={event.createdAt}>{formatTime(event.createdAt)}</time></td>
                <td className="identifier">{event.actorUserId ?? '—'}</td>
                <td className="identifier">{event.targetUserId ?? '—'}</td>
                <td>{event.reason}</td>
              </tr>)}</tbody>
            </table>
          </div>
        )}
      </div>
    </section>
  );
}
