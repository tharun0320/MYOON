import type { StoreStatus } from '@myoon/contracts';

export const STORE_APPROVAL = {
  approved: { label: 'Approved', tone: 'ok' },
  pending: { label: 'Awaiting approval', tone: 'warning' },
  suspended: { label: 'Suspended', tone: 'danger' },
  draft: { label: 'Draft', tone: 'muted' },
} as const satisfies Record<StoreStatus, { label: string; tone: string }>;

export const STORE_SETTINGS_SECTIONS = [
  { path: '', label: 'Store profile' },
  { path: 'location', label: 'Location and contact' },
  { path: 'hours', label: 'Business hours' },
  { path: 'availability', label: 'Store availability' },
  { path: 'business', label: 'Business and tax' },
] as const;
