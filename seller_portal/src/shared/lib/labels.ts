import type { BadgeTone } from '../ui/Badge';
import type { OrderStatus, StoreStaffRole, StoreStatus } from '@myoon/contracts';

export const ROLE_LABELS: Readonly<Record<StoreStaffRole, string>> = {
  owner: 'Owner',
  manager: 'Manager',
  staff: 'Staff',
};

export const STORE_STATUS_LABELS: Readonly<Record<StoreStatus, string>> = {
  draft: 'Draft',
  pending: 'Awaiting approval',
  approved: 'Approved',
  suspended: 'Suspended',
};

export const STORE_STATUS_TONE: Readonly<Record<StoreStatus, BadgeTone>> = {
  draft: 'muted',
  pending: 'warn',
  approved: 'ok',
  suspended: 'danger',
};

export const STORE_STATUS_EXPLANATION: Readonly<Record<StoreStatus, string>> = {
  draft: 'Customers cannot see this store. Finish your details and submit them for review.',
  pending: 'MYOON is reviewing this store. You can prepare products, but customers cannot see the store or order yet.',
  approved: 'Customers can find this store and place orders for listed products.',
  suspended: 'Customers cannot see this store. You can finish orders already in progress. Contact MYOON support for details.',
};

export const ORDER_STATUS_TONE: Readonly<Record<OrderStatus, BadgeTone>> = {
  placed: 'warn',
  confirmed: 'brand',
  packing: 'brand',
  ready_for_delivery: 'ok',
  out_for_delivery: 'ok',
  delivered: 'muted',
  cancelled: 'danger',
};
