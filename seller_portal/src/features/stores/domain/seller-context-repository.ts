import type { SellerContext } from '@myoon/contracts';

/**
 * Resolves the signed-in user's store memberships and latest application.
 * Backed later by the PROPOSED `seller_context()` RPC (Proposal 025).
 * Identity comes from the session token on the server; no user id is passed.
 */
export interface SellerContextRepository {
  getContext(): Promise<SellerContext>;
}
