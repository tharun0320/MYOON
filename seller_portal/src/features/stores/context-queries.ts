import { useQuery } from '@tanstack/react-query';
import type { SellerContext, UserId } from '@myoon/contracts';
import { useRepositories } from '../../app/repositories';
import { queryKeys } from '../../shared/lib/query-keys';

export function useSellerContextQuery(userId: UserId) {
  const { sellerContext } = useRepositories();
  return useQuery({
    queryKey: queryKeys.sellerContext(userId),
    queryFn: () => sellerContext.getContext(),
    // Membership is re-resolved often; the server re-checks every call anyway.
    staleTime: 30_000,
  });
}

export type LandingTarget =
  | { kind: 'store'; path: string }
  | { kind: 'select-store' }
  | { kind: 'application-status' }
  /** Step 02B: phone verified, business email not yet: resume /register at the email step. */
  | { kind: 'resume-registration' }
  /** Step 02B: account created, no application yet: continue onboarding (grants no store access). */
  | { kind: 'onboarding' }
  | { kind: 'apply' };

/** Landing decision from S0 §9.4 step 3. Purely a navigation choice. */
export function resolveLanding(context: SellerContext): LandingTarget {
  const active = context.memberships.filter((membership) => membership.isActive);
  const [only] = active;
  if (active.length === 1 && only !== undefined) return { kind: 'store', path: `/s/${only.storeId}` };
  if (active.length > 1) return { kind: 'select-store' };
  if (context.application !== null) return { kind: 'application-status' };
  if (context.account?.status === 'email_pending') return { kind: 'resume-registration' };
  if (context.account?.status === 'registered') return { kind: 'onboarding' };
  return { kind: 'apply' };
}
