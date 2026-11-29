import { z } from 'zod';

export const adminRole = z.enum(['super_admin', 'verification_officer', 'approval_manager']);
export const adminEmployeeStatus = z.enum(['pending', 'active', 'recovery_pending', 'revoked']);
export const adminCapability = z.enum([
  'employees.manage',
  'audit.view',
  'applications.read',
  'applications.verify',
  'applications.request_corrections',
  'applications.decide',
]);

export const adminContext = z.object({
  userId: z.uuid(),
  email: z.email(),
  role: adminRole,
  capabilities: z.array(adminCapability),
  expiresAt: z.iso.datetime({ offset: true }),
});

export const adminEmployee = z.object({
  userId: z.uuid(),
  email: z.email(),
  role: adminRole,
  status: adminEmployeeStatus,
  revision: z.number().int().nonnegative(),
});

export const adminEmployees = z.object({ employees: z.array(adminEmployee) });

export const adminAuditEvent = z.object({
  id: z.uuid(),
  actorUserId: z.uuid().nullable(),
  actorRole: adminRole.nullable(),
  action: z.string(),
  targetUserId: z.uuid().nullable(),
  reason: z.string(),
  createdAt: z.iso.datetime({ offset: true }),
});

export const adminAuditLog = z.object({ events: z.array(adminAuditEvent) });

export type AdminRole = z.infer<typeof adminRole>;
export type AdminCapability = z.infer<typeof adminCapability>;
export type AdminContext = z.infer<typeof adminContext>;
export type AdminEmployee = z.infer<typeof adminEmployee>;
export type AdminAuditEvent = z.infer<typeof adminAuditEvent>;
