import { useActiveStore } from '../../stores/active-store';

export type CatalogAccess = 'manage' | 'read_only_role' | 'store_suspended';

/**
 * What the product screens should offer. A rendering hint only: the proposed
 * catalog RPCs re-check role and store status on every call.
 */
export function useCatalogAccess(): CatalogAccess {
  const { membership, can } = useActiveStore();
  if (can('catalog.manage')) return 'manage';
  return membership.storeStatus === 'suspended' ? 'store_suspended' : 'read_only_role';
}
