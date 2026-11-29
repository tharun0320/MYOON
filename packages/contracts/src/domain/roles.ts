import { z } from 'zod';
import { StoreIdSchema, TimestampSchema, UserIdSchema } from './ids';
import { StoreStatusSchema, type StoreStatus } from './store';

/** `store_staff.role` check constraint (Proposal 011). */
export const STORE_STAFF_ROLES = ['owner', 'manager', 'staff'] as const;
export const StoreStaffRoleSchema = z.enum(STORE_STAFF_ROLES);
export type StoreStaffRole = z.infer<typeof StoreStaffRoleSchema>;

/**
 * One active `store_staff` row joined with its store. Shape of an element of
 * the PROPOSED `seller_context()` response (Proposal 025). Not deployed.
 */
export const SellerMembershipSchema = z.object({
  storeId: StoreIdSchema,
  storeName: z.string().min(1).max(120),
  storeStatus: StoreStatusSchema,
  role: StoreStaffRoleSchema,
  isActive: z.boolean(),
  joinedAt: TimestampSchema,
});
export type SellerMembership = z.infer<typeof SellerMembershipSchema>;

/**
 * Seller capabilities from the PROPOSED matrix in S0 report section 8.2.
 * The authoritative check will be `seller_private.store_capability()` in SQL.
 * The browser uses this list only to decide what to render.
 */
export const SELLER_CAPABILITIES = [
  'orders.view_and_advance',
  'orders.cancel_and_review',
  'stock.adjust',
  'offers.price_and_activation',
  'catalog.manage',
  'store.edit_profile_hours',
  'store.propose_delivery_tax',
  'team.view',
  'team.manage',
  'ownership.transfer',
  'dashboard.view_revenue',
] as const;
export const SellerCapabilitySchema = z.enum(SELLER_CAPABILITIES);
export type SellerCapability = z.infer<typeof SellerCapabilitySchema>;

const ROLE_CAPABILITIES: Readonly<Record<StoreStaffRole, ReadonlySet<SellerCapability>>> = {
  owner: new Set<SellerCapability>(
    // Ownership transfer is intentionally deferred until high-assurance owner verification ships.
    SELLER_CAPABILITIES.filter((capability) => capability !== 'ownership.transfer'),
  ),
  manager: new Set<SellerCapability>([
    'orders.view_and_advance',
    'orders.cancel_and_review',
    'stock.adjust',
    'offers.price_and_activation',
    'catalog.manage',
    'store.edit_profile_hours',
    'team.view',
    'dashboard.view_revenue',
  ]),
  staff: new Set<SellerCapability>(['orders.view_and_advance', 'stock.adjust']),
};

/** Capabilities a suspended store keeps (S0 section 8.2; S1B-4B-1 suspended stores keep read-only team view). */
const SUSPENDED_STORE_CAPABILITIES: ReadonlySet<SellerCapability> = new Set<SellerCapability>([
  'orders.view_and_advance',
  'dashboard.view_revenue',
  'team.view',
]);

/** Capabilities a draft or pending store does not get, because it receives no orders yet. */
const PRE_APPROVAL_BLOCKED: ReadonlySet<SellerCapability> = new Set<SellerCapability>([
  'orders.view_and_advance',
  'orders.cancel_and_review',
]);

/**
 * UI rendering hint only. Fails closed: an unknown role or capability yields
 * `false`. The server must re-check every call; never treat `true` here as
 * permission to perform an action.
 */
export function roleHasCapabilityHint(
  role: StoreStaffRole,
  capability: SellerCapability,
  storeStatus: StoreStatus,
): boolean {
  const granted = ROLE_CAPABILITIES[role]?.has(capability) ?? false;
  if (!granted) return false;
  if (storeStatus === 'suspended') return SUSPENDED_STORE_CAPABILITIES.has(capability);
  if (storeStatus === 'draft' || storeStatus === 'pending') return !PRE_APPROVAL_BLOCKED.has(capability);
  return storeStatus === 'approved';
}

export const SellerContextSchema = z.object({
  userId: UserIdSchema,
  memberships: z.array(SellerMembershipSchema),
  /** Latest seller application, if any (PROPOSED `seller_applications`, Proposal 025). */
  application: z
    .object({
      status: z.enum(['draft', 'submitted', 'changes_requested', 'approved', 'rejected', 'withdrawn']),
      proposedStoreName: z.string().min(1).max(120),
      updatedAt: TimestampSchema,
    })
    .nullable(),
  /**
   * Seller account-creation status (Step 02B, D4). Additive and optional so older responses and
   * fixtures stay valid. Missing or null means "no seller account": it never grants access, and
   * even `registered` grants no store privilege (those come only from active memberships).
   */
  account: z
    .object({ status: z.enum(['email_pending', 'registered']) })
    .nullish(),
});
export type SellerContext = z.infer<typeof SellerContextSchema>;
