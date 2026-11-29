import { z } from 'zod';
import { StoreIdSchema } from './ids';

/** `stores.status` check constraint (migration 20261104060738_home_catalog.sql). */
export const STORE_STATUSES = ['draft', 'pending', 'approved', 'suspended'] as const;
export const StoreStatusSchema = z.enum(STORE_STATUSES);
export type StoreStatus = z.infer<typeof StoreStatusSchema>;

/**
 * The store fields a seller needs to recognise and pick a store.
 * Columns exist on `public.stores`; the read path for a seller is the
 * PROPOSED `seller_context()` RPC (Proposal 025), which is not written yet.
 */
export const StoreSummarySchema = z.object({
  id: StoreIdSchema,
  name: z.string().min(1).max(120),
  status: StoreStatusSchema,
  /** `stores.address`, at most 240 characters. */
  address: z.string().max(240),
  logoUrl: z.url({ protocol: /^https$/ }).nullable(),
  isVerified: z.boolean(),
  locationVerified: z.boolean(),
  /** `stores.time_zone`, default 'Asia/Kolkata'. */
  timeZone: z.string().min(1),
  /** `stores.is_demo`. Fixture and demo stores must be flagged. */
  isDemo: z.boolean(),
});
export type StoreSummary = z.infer<typeof StoreSummarySchema>;

/** Whether customers can currently see the store (`status = 'approved'` gate). */
export function isStoreCustomerVisible(status: StoreStatus): boolean {
  return status === 'approved';
}
