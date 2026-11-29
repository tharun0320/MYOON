import { describe, expect, it, vi } from 'vitest';
import { createAdminApi } from './api';
import { AdminFailure, errorText } from './errors';
import { formatTime, roles, statuses } from './labels';

const localConfig = { url: 'http://127.0.0.1:54321', key: 'sb_publishable_LocalTestKey123' };

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

describe('admin error and label helpers', () => {
  it('maps AdminFailure kinds to safe user-facing copy and hides unknown errors', () => {
    expect(errorText(new AdminFailure('fresh-mfa'))).toMatch(/fresh authenticator code/i);
    expect(errorText(new AdminFailure('address'))).toMatch(/work email is unavailable/i);
    expect(errorText(new Error('raw database stack trace'))).toBe('The local service could not complete this request. Try again.');
  });

  it('provides human-readable labels for every employee role, status, and timestamp', () => {
    expect(roles.super_admin).toBe('Super Admin');
    expect(roles.verification_officer).toBe('Verification Officer');
    expect(roles.approval_manager).toBe('Approval Manager');
    expect(statuses.pending).toBe('Invite pending');
    expect(statuses.recovery_pending).toBe('Recovery pending');
    expect(formatTime('2026-11-29T06:00:00Z').length).toBeGreaterThan(4);
  });
});

describe('createAdminApi error handling and expiry checks', () => {
  it('rejects expired admin_context payloads even if the HTTP call succeeded', async () => {
    const fetchSpy = vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(jsonResponse({
      userId: '90a4ad43-aa62-40d9-8280-fb46151df879',
      email: 'owner@myoon-admin.test',
      role: 'super_admin',
      capabilities: ['employees.manage', 'audit.view'],
      expiresAt: '2020-01-01T00:00:00Z',
    }));
    try {
      const api = createAdminApi(localConfig);
      await expect(api.context()).rejects.toMatchObject({ kind: 'access' });
    } finally {
      fetchSpy.mockRestore();
    }
  });

  it('maps RPC errors to typed AdminFailure kinds', async () => {
    const cases: Array<[Record<string, string>, string]> = [
      [{ code: '42501', message: 'MFA_FRESH_REQUIRED' }, 'fresh-mfa'],
      [{ code: '40001', message: 'REVISION_CONFLICT' }, 'revision'],
      [{ code: '42501', message: 'ACCESS_DENIED' }, 'access'],
      [{ code: '22023', message: 'INVALID_INPUT' }, 'validation'],
    ];
    for (const [pgError, expectedKind] of cases) {
      const fetchSpy = vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(jsonResponse(pgError, 400));
      try {
        const api = createAdminApi(localConfig);
        await expect(api.changeEmployee({
          action: 'revoke',
          userId: '90a4ad43-aa62-40d9-8280-fb46151df879',
          expectedRevision: 1,
          reason: 'Synthetic unit test reason',
        })).rejects.toMatchObject({ kind: expectedKind });
      } finally {
        fetchSpy.mockRestore();
      }
    }
  });

  it('maps admin-employee Edge Function failure results cleanly', async () => {
    const cases: Array<[number, string, string]> = [
      [409, 'email_unavailable', 'address'],
      [403, 'mfa_required', 'fresh-mfa'],
      [502, 'delivery_failed', 'delivery'],
      [409, 'revision_conflict', 'revision'],
    ];
    for (const [status, result, expectedKind] of cases) {
      const fetchSpy = vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(jsonResponse({ result }, status));
      try {
        const api = createAdminApi(localConfig);
        await expect(api.changeEmployee({
          action: 'invite',
          email: 'officer@myoon-admin.test',
          role: 'verification_officer',
          reason: 'Synthetic unit test invite',
        })).rejects.toMatchObject({ kind: expectedKind });
      } finally {
        fetchSpy.mockRestore();
      }
    }
  });

  it('rejects a password link with a missing token hash without hitting Auth', async () => {
    const fetchSpy = vi.spyOn(globalThis, 'fetch');
    try {
      const api = createAdminApi(localConfig);
      await expect(api.openPasswordLink({ type: 'invite', tokenHash: null })).rejects.toMatchObject({ kind: 'link' });
      expect(fetchSpy).not.toHaveBeenCalled();
    } finally {
      fetchSpy.mockRestore();
    }
  });
});
