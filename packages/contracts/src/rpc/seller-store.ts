/**
 * PROPOSED seller store configuration RPC contracts (Stage S1B-4A, S0 §7.3, Proposal 026).
 *
 * NONE OF THESE FUNCTIONS EXIST IN HOSTED SQL. They define the future server contract for:
 * - `seller_store_get`: full store profile, weekly hours, exceptions, delivery and tax summaries
 * - `seller_store_profile_update`: updates boutique name, description, address, contacts, images
 * - `seller_store_hours_replace`: atomically replaces weekly schedule
 * - `seller_store_hour_exception_set`: sets a single-day closure or special hours exception
 * - `seller_store_hour_exception_delete`: removes a date-specific exception
 *
 * Existing SQL vs Proposal 026 column status:
 * - Existing SQL `public.stores`: `id`, `name`, `category_label`, `fashion_groups`, `logo_url` (nullable),
 *   `cover_image_url` (NOT NULL DEFAULT ''), `address` (NOT NULL DEFAULT ''), `description` (nullable),
 *   `location_verified`, `time_zone`, `status`, `is_verified`, `is_demo`, `updated_at`.
 * - Proposed Proposal 026 additions (not yet in SQL): `contact_email`, `contact_phone`,
 *   `store_hour_exceptions.reason`, and optimistic-concurrency `p_expected_revision` / `revision` tokens.
 *
 * Server rules enforced per call:
 * - caller membership, role, and store status come from auth.uid(), never from client parameters;
 * - foreign store returns not-found (`P0002`);
 * - `store.edit_profile_hours` (owner, manager) may update profile, hours and exceptions;
 * - staff members are read-only (`42501 unauthorised`);
 * - suspended stores cannot perform any profile or hours mutation (`42501 business_rule`);
 * - updating the physical address automatically resets `location_verified` to false (and `location` to null);
 * - stale `p_expected_revision` rejects with conflict (`40001 REVISION_MISMATCH`);
 * - sellers cannot alter `is_verified`, `location_verified`, or `status` directly.
 */
import { z } from 'zod';
import { StoreIdSchema } from '../domain/ids';
import {
  ContactEmailSchema,
  ContactPhoneSchema,
  SellerStoreDetailsSchema,
  StoreHourExceptionSchema,
  StoreHourSchema,
  StoreHoursReplaceSchema,
  StoreProfileSchema,
  StoreRevisionSchema,
} from '../domain/store-management';

export const SellerStoreRpc = {
  seller_store_get: {
    params: z.object({
      p_store_id: StoreIdSchema,
    }),
    returns: SellerStoreDetailsSchema,
  },
  seller_store_profile_update: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_expected_revision: StoreRevisionSchema,
      p_name: z.string().trim().min(1).max(120),
      p_description: z.string().max(2000).nullable().optional(),
      p_address: z.string().trim().min(1).max(240),
      p_contact_email: ContactEmailSchema.nullable().optional(),
      p_contact_phone: ContactPhoneSchema.nullable().optional(),
      /** Nullable in `public.stores.logo_url`. */
      p_logo_url: z.string().nullable().optional(),
      /** Non-nullable in `public.stores.cover_image_url text NOT NULL DEFAULT ''`. */
      p_cover_image_url: z.string().optional(),
    }),
    returns: StoreProfileSchema,
  },
  seller_store_hours_replace: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_expected_revision: StoreRevisionSchema,
      p_hours: StoreHoursReplaceSchema,
    }),
    returns: z.object({
      scheduleRevision: StoreRevisionSchema,
      weeklyHours: z.array(StoreHourSchema),
    }),
  },
  seller_store_hour_exception_set: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_expected_revision: StoreRevisionSchema,
      p_exception: StoreHourExceptionSchema,
    }),
    returns: z.object({
      scheduleRevision: StoreRevisionSchema,
      exception: StoreHourExceptionSchema,
    }),
  },
  seller_store_hour_exception_delete: {
    params: z.object({
      p_store_id: StoreIdSchema,
      p_expected_revision: StoreRevisionSchema,
      p_local_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
    }),
    returns: z.object({
      success: z.boolean(),
      localDate: z.string(),
      scheduleRevision: StoreRevisionSchema,
    }),
  },
};
