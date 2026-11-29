import { describe, expect, it } from 'vitest';
import {
  adminAuditEvent,
  adminAuditLog,
  adminCapability,
  adminContext,
  adminEmployee,
  adminEmployees,
  adminEmployeeStatus,
  adminRole,
} from '../src/domain/admin';

const sampleUserId = '90a4ad43-aa62-40d9-8280-fb46151df879';
const sampleEventId = 'a6d81848-9279-4f7d-9b4e-36446074ec30';

describe('admin contracts', () => {
  it('accepts only the three Step 04B.1 employee roles and rejects legacy roles', () => {
    expect(adminRole.parse('super_admin')).toBe('super_admin');
    expect(adminRole.parse('verification_officer')).toBe('verification_officer');
    expect(adminRole.parse('approval_manager')).toBe('approval_manager');
    expect(adminRole.safeParse('support_admin').success).toBe(false);
    expect(adminRole.safeParse('ops_admin').success).toBe(false);
  });

  it('validates employee statuses and server capabilities', () => {
    for (const status of ['pending', 'active', 'recovery_pending', 'revoked']) {
      expect(adminEmployeeStatus.parse(status)).toBe(status);
    }
    expect(adminEmployeeStatus.safeParse('disabled').success).toBe(false);
    expect(adminCapability.parse('employees.manage')).toBe('employees.manage');
    expect(adminCapability.parse('audit.view')).toBe('audit.view');
    expect(adminCapability.safeParse('stores.activate').success).toBe(false);
  });

  it('validates adminContext with offset ISO timestamp and rejects missing fields', () => {
    const valid = {
      userId: sampleUserId,
      email: 'owner@myoon-admin.test',
      role: 'super_admin',
      capabilities: ['employees.manage', 'audit.view'],
      expiresAt: '2026-11-29T12:00:00+00:00',
    };
    expect(adminContext.parse(valid)).toEqual(valid);
    expect(adminContext.safeParse({ ...valid, expiresAt: 'not-a-date' }).success).toBe(false);
    expect(adminContext.safeParse({ ...valid, userId: 'not-a-uuid' }).success).toBe(false);
  });

  it('validates employee directory and audit log payloads including operator null actors', () => {
    const directory = {
      employees: [
        {
          userId: sampleUserId,
          email: 'owner@myoon-admin.test',
          role: 'super_admin',
          status: 'active',
          revision: 2,
        },
      ],
    };
    expect(adminEmployees.parse(directory)).toEqual(directory);
    expect(adminEmployee.safeParse({ ...directory.employees[0], revision: -1 }).success).toBe(false);

    const operatorEvent = {
      id: sampleEventId,
      actorUserId: null,
      actorRole: null,
      action: 'owner_recovery_started',
      targetUserId: sampleUserId,
      reason: 'Verified synthetic owner identity',
      createdAt: '2026-11-29T11:30:00Z',
    };
    expect(adminAuditEvent.parse(operatorEvent)).toEqual(operatorEvent);
    expect(adminAuditLog.parse({ events: [operatorEvent] }).events).toHaveLength(1);
    expect(adminAuditEvent.safeParse({ ...operatorEvent, actorRole: 'support_admin' }).success).toBe(false);
  });
});
