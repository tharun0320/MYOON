import type { AdminEmployee, AdminRole } from '@myoon/contracts';

export const roles: Record<AdminRole, string> = {
  super_admin: 'Super Admin',
  verification_officer: 'Verification Officer',
  approval_manager: 'Approval Manager',
};

export const statuses: Record<AdminEmployee['status'], string> = {
  pending: 'Invite pending',
  active: 'Active',
  recovery_pending: 'Recovery pending',
  revoked: 'Revoked',
};

export function formatTime(iso: string): string {
  return new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(iso));
}
