import {
  adminAuditLog,
  adminContext,
  adminEmployees,
  type AdminRole,
} from '@myoon/contracts';
import { createClient, FunctionsHttpError, type PostgrestError } from '@supabase/supabase-js';
import { z } from 'zod';
import type { LocalAdminConfig, PasswordLink } from './guard';
import { AdminFailure, type AdminFailureKind } from './errors';

const actionResult = z.object({ result: z.string() });
const loginEligibility = z.object({ eligible: z.literal(true) });

function rpcFailure(error: { code: string; message: string }): AdminFailure {
  if (error.message === 'MFA_FRESH_REQUIRED') return new AdminFailure('fresh-mfa');
  if (error.code === '40001') return new AdminFailure('revision');
  if (error.code === '42501' || error.code === 'PGRST301') return new AdminFailure('access');
  if (error.code === '22023') return new AdminFailure('validation');
  return new AdminFailure('temporary');
}

const edgeFailures: Record<string, AdminFailureKind> = {
  unauthenticated: 'access',
  forbidden: 'access',
  mfa_required: 'fresh-mfa',
  revision_conflict: 'revision',
  email_unavailable: 'address',
  delivery_failed: 'delivery',
  invalid_request: 'validation',
};

export interface TotpFactor {
  factorId: string;
  enrollment?: { qr: string; secret: string };
}

export type EmployeeAction =
  | { action: 'invite'; email: string; role: AdminRole; reason: string }
  | { action: 'recover' | 'revoke'; userId: string; expectedRevision: number; reason: string }
  | { action: 'set_role'; userId: string; expectedRevision: number; role: AdminRole; reason: string };

export function createAdminApi(config: LocalAdminConfig) {
  const client = createClient(config.url, config.key, {
    auth: {
      persistSession: false,
      detectSessionInUrl: false,
      autoRefreshToken: true,
      storageKey: 'myoon-local-employee-session',
    },
    global: {
      fetch: (input, init) => fetch(input, { ...init, redirect: 'error', credentials: 'omit' }),
    },
  });

  async function context(signal?: AbortSignal) {
    const call = client.rpc('admin_context');
    const response: { data: unknown; error: PostgrestError | null } = await (signal ? call.abortSignal(signal) : call);
    const { data, error } = response;
    if (error) throw rpcFailure(error);
    const parsed = adminContext.safeParse(data);
    if (!parsed.success || Date.parse(parsed.data.expiresAt) <= Date.now()) throw new AdminFailure('access');
    return parsed.data;
  }

  async function signOut(endAdminSession: boolean) {
    if (endAdminSession) {
      await client.rpc('admin_session_end').abortSignal(AbortSignal.timeout(4000));
    }
    await client.auth.signOut({ scope: 'local' });
  }

  return {
    context,
    signOut,
    onSignedOut(callback: () => void) {
      const { data } = client.auth.onAuthStateChange((event) => {
        if (event === 'SIGNED_OUT') callback();
      });
      return () => { data.subscription.unsubscribe(); };
    },
    async signIn(email: string, password: string): Promise<TotpFactor> {
      const { error: authError } = await client.auth.signInWithPassword({ email, password });
      if (authError) throw new AdminFailure('sign-in');
      try {
        const response: { data: unknown; error: PostgrestError | null } = await client.rpc('admin_login_eligible');
        const { data: eligibility, error: eligibilityError } = response;
        if (eligibilityError || !loginEligibility.safeParse(eligibility).success) throw new AdminFailure('sign-in');
        const { data: factors, error: listError } = await client.auth.mfa.listFactors();
        if (listError) throw new AdminFailure('temporary');
        const active = factors.totp[0];
        if (active) return { factorId: active.id };
        for (const abandoned of factors.all.filter(({ factor_type, status }) => factor_type === 'totp' && status === 'unverified')) {
          const { error } = await client.auth.mfa.unenroll({ factorId: abandoned.id });
          if (error) throw new AdminFailure('temporary');
        }
        const { data: enrolled, error } = await client.auth.mfa.enroll({ factorType: 'totp', issuer: 'MYOON Admin' });
        if (error) throw new AdminFailure('temporary');
        return { factorId: enrolled.id, enrollment: { qr: enrolled.totp.qr_code, secret: enrolled.totp.secret } };
      } catch (error) {
        await signOut(false);
        throw error;
      }
    },
    async verifyCode(factorId: string, code: string) {
      const { error } = await client.auth.mfa.challengeAndVerify({ factorId, code });
      if (error) throw new AdminFailure('code');
    },
    async start() {
      const { error } = await client.rpc('admin_session_start');
      if (error) throw rpcFailure(error);
      return context();
    },
    async openPasswordLink(link: PasswordLink) {
      if (!link.tokenHash) throw new AdminFailure('link');
      const { data, error } = await client.auth.verifyOtp({ type: link.type, token_hash: link.tokenHash });
      if (error || !data.session || !data.user?.email) throw new AdminFailure('link');
      return data.user.email;
    },
    async setPassword(password: string) {
      const { error } = await client.auth.updateUser({ password });
      if (error) throw new AdminFailure(error.code === 'weak_password' ? 'validation' : 'temporary');
      await signOut(false);
    },
    async employees(signal: AbortSignal) {
      const response: { data: unknown; error: PostgrestError | null } = await client.rpc('admin_employees_list').abortSignal(signal);
      const { data, error } = response;
      if (error) throw rpcFailure(error);
      const parsed = adminEmployees.safeParse(data);
      if (!parsed.success) throw new AdminFailure('temporary');
      return parsed.data.employees;
    },
    async audit(signal: AbortSignal) {
      const response: { data: unknown; error: PostgrestError | null } = await client.rpc('admin_audit_log_list').abortSignal(signal);
      const { data, error } = response;
      if (error) throw rpcFailure(error);
      const parsed = adminAuditLog.safeParse(data);
      if (!parsed.success) throw new AdminFailure('temporary');
      return parsed.data.events;
    },
    async changeEmployee(request: EmployeeAction) {
      if (request.action === 'invite' || request.action === 'recover') {
        const response: { data: unknown; error: Error | null } = await client.functions.invoke<unknown>('admin-employee', { body: request });
        const { data, error } = response;
        if (error) {
          if (error instanceof FunctionsHttpError && error.context instanceof Response) {
            const payload: unknown = await error.context.json().catch(() => null);
            const parsed = actionResult.safeParse(payload);
            if (parsed.success && Object.hasOwn(edgeFailures, parsed.data.result)) {
              throw new AdminFailure(edgeFailures[parsed.data.result] ?? 'temporary');
            }
          }
          throw new AdminFailure('temporary');
        }
        const result = actionResult.safeParse(data);
        const expected = request.action === 'invite' ? 'invited' : 'recovery_sent';
        if (!result.success || result.data.result !== expected) throw new AdminFailure('temporary');
        return;
      }
      const { error } = await client.rpc('admin_employee_change', {
        p_user_id: request.userId,
        p_expected_revision: request.expectedRevision,
        p_role: request.action === 'set_role' ? request.role : null,
        p_action: request.action,
        p_reason: request.reason,
      });
      if (error) throw rpcFailure(error);
    },
  };
}

export type AdminApi = ReturnType<typeof createAdminApi>;
