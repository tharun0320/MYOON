import type { SellerCapability } from '@myoon/contracts';
import type { IconName } from '../../shared/ui/Icon';

export interface NavItem {
  /** Relative to `/s/:storeId`; empty string is the dashboard. */
  readonly path: string;
  readonly label: string;
  readonly shortLabel: string;
  readonly icon: IconName;
  /** Hide the entry for roles without this capability (rendering hint only). */
  readonly requires?: SellerCapability;
  /** Restrict entry using Phase 9 Owner-only finance access check (rendering hint only). */
  readonly requiresPayments?: true;
  /** Apply the fixture Analytics role and store lifecycle rule. */
  readonly requiresAnalytics?: true;
  /** Show this scoped help route to active store members. */
  readonly requiresSupportHelp?: true;
  /** Show in the phone bottom bar; others go under "More". */
  readonly primaryOnPhone: boolean;
  /** Begins the sidebar's second group (a divider above it). */
  readonly startsGroup?: true;
}

export const NAV_ITEMS: readonly NavItem[] = [
  { path: '', label: 'Overview', shortLabel: 'Overview', icon: 'home', primaryOnPhone: true },
  { path: 'orders', label: 'Orders', shortLabel: 'Orders', icon: 'orders', primaryOnPhone: true },
  { path: 'products', label: 'Products', shortLabel: 'Products', icon: 'products', primaryOnPhone: true },
  { path: 'inventory', label: 'Inventory', shortLabel: 'Inventory', icon: 'inventory', primaryOnPhone: true },
  {
    path: 'payments',
    label: 'Payments & settlements',
    shortLabel: 'Payments',
    icon: 'rupee',
    requiresPayments: true,
    primaryOnPhone: false,
  },
  { path: 'analytics', label: 'Analytics', shortLabel: 'Analytics', icon: 'analytics', requiresAnalytics: true, primaryOnPhone: false },
  { path: 'store', label: 'Store settings', shortLabel: 'Store', icon: 'store', primaryOnPhone: false, startsGroup: true },
  { path: 'team', label: 'Team', shortLabel: 'Team', icon: 'team', requires: 'team.view', primaryOnPhone: false },
  { path: 'support', label: 'Help & Support', shortLabel: 'Support', icon: 'inbox', requiresSupportHelp: true, primaryOnPhone: false },
];
