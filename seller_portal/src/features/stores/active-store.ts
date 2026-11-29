import { createContext, use } from 'react';
import { roleHasCapabilityHint, type SellerCapability, type SellerContext, type SellerMembership } from '@myoon/contracts';
import type { SellerSession } from '../auth/domain/session-repository';

export interface ActiveStore {
  readonly session: SellerSession;
  readonly context: SellerContext;
  readonly membership: SellerMembership;
  /** `/s/:storeId` */
  readonly basePath: string;
  /** Rendering hint only; the server re-checks every action. */
  readonly can: (capability: SellerCapability) => boolean;
}

export const ActiveStoreContext = createContext<ActiveStore | null>(null);

export function useActiveStore(): ActiveStore {
  const value = use(ActiveStoreContext);
  if (value === null) throw new Error('useActiveStore must be used inside a /s/:storeId route.');
  return value;
}

export function createActiveStore(session: SellerSession, context: SellerContext, membership: SellerMembership): ActiveStore {
  return {
    session,
    context,
    membership,
    basePath: `/s/${membership.storeId}`,
    can: (capability) => roleHasCapabilityHint(membership.role, capability, membership.storeStatus),
  };
}
