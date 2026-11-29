# MYOON Seller Portal — Stage S1B-4A Store Management: Design Summary

**Date:** 2026-11-12  
**Stage:** S1B-4A (Store Profile, Business Hours, Closures & Configuration)  
**Status:** Approved Design for Synthetic Fixture Implementation  

---

## 1. Existing SQL Architecture & Table Alignment

The implementation strictly uses the existing Customer App SQL tables and constraints without inventing a second store model:

1. **`public.stores`** (Migration `20261104060738_home_catalog.sql`):
   - Identity: `id` (text slug, e.g. `devfx-indigo-loom`), `name` (1..120 chars), `category_label` (<=80 chars), `fashion_groups` (text[]).
   - Presentation: `logo_url` (text nullable, clearable to `null`), `cover_image_url` (text `NOT NULL DEFAULT ''`, clearable to `''`).
   - Location & Address: `address` (<=240 chars), `description` (<=2000 chars), `location` (geography point), `location_verified` (boolean, requires non-null location; preserved when address is unchanged, cleared when address changes).
   - Configuration & Status: `time_zone` (default `'Asia/Kolkata'`), `status` (`'draft' | 'pending' | 'approved' | 'suspended'`), `is_verified` (boolean business verification), `is_demo` (boolean).
   - Fixture / Proposal 026 Extensions (not yet SQL columns on `public.stores`): `contact_email`, `contact_phone`, `revision` (optimistic concurrency CAS token), and `schedule_revision`.
   - *Key Invariant:* Sellers can edit presentation and address, but **cannot** mark their store as approved or verified. Updating the address clears `location_verified` and generates a simulated pending review; keeping the address unchanged preserves `location_verified`.

2. **`public.store_hours`** (Migration `20261104060738_home_catalog.sql`):
   - `store_id text references stores(id) on delete cascade`
   - `iso_weekday smallint check (iso_weekday between 1 and 7)` (1 = Monday ... 7 = Sunday)
   - `opens_at time not null`, `closes_at time not null`
   - Primary key: `(store_id, iso_weekday, opens_at)` (supports multiple intervals per weekday).
   - *Overnight Hours:* `closes_at < opens_at` signifies an overnight interval crossing midnight into the next day (e.g. `18:00–02:00`). Equal opening and closing times (`opens_at == closes_at`) are rejected unless a future schema explicitly adds an `is_24_hours` flag.
   - *Closed Days:* Omission of an `iso_weekday` denotes a closed day.

3. **`public.store_hour_exceptions`** (Migration `20261104060738_home_catalog.sql` & `20261105085901_store_hours_exception_fix.sql`):
   - `store_id text references stores(id) on delete cascade`
   - `local_date date not null`
   - `is_closed boolean not null default true`
   - `opens_at time`, `closes_at time`
   - Primary key: `(store_id, local_date)` (one single-day exception row per date; multi-day closures are not modeled in S1B-4A and would require separate per-date rows).
   - Constraint: `check (is_closed or (opens_at is not null and closes_at is not null))`
   - *Fixture / Proposal 026 Metadata:* `reason` (optional holiday/closure note such as `"Diwali Holiday"` — not yet stored as an SQL column on `public.store_hour_exceptions`).

4. **`public.store_delivery_policies` & `store_serviceable_pincodes`** (Migration `20261109122703_checkout_quotes.sql`):
   - Read-only overview for S1B-4A: `status`, `coverage_mode`, `base_fee_paise`, `free_delivery_threshold_paise`, and active PIN code count.
   - Formal policy modification requires administrative approval (Proposal 026 `seller_delivery_policy_propose`).

5. **`public.store_tax_profiles`** (Migration `20261109122703_checkout_quotes.sql`):
   - Read-only overview for S1B-4A: `legal_name`, `trade_name`, `gstin`, `taxpayer_type`, `tax_model`, `delivery_tax_rate_basis_points`, and `verification_status`.
   - *Security Rule:* Sellers cannot self-verify GSTIN. Displayed with explicit "Pending MYOON verification" or "Verified" badges.

---

## 2. Route & Screen Structure

The store management features are exposed under `/s/:storeId/store` with responsive tabbed sub-navigation:

1. **Store Profile & Details** (`/s/:storeId/store`):
   - Status & Verification banner (Store approval status, Business verification, Location verification).
   - Boutique Name and Description editor.
   - Logo and Cover Image placeholder controls (preset synthetic visuals, no real file uploads).
   - Store Physical Address and Contact Information.
   - Address change warning: altering the address flags location verification as pending.

2. **Business Hours & Closures** (`/s/:storeId/store/hours`):
   - Weekly operating schedule editor (Monday–Sunday) supporting multiple intervals per weekday (e.g. morning and evening split shifts) and arbitrary 24-hour `HH:MM` opening and closing times.
   - Open/Closed toggle per day with add/remove controls for individual intervals.
   - Validation rejecting equal opening/closing times and overlapping intervals (including same-day, cross-midnight, and Sunday-to-Monday overlaps).
   - Overnight schedule indicator (e.g. `18:00–02:00` marked as closing next morning).
   - Store time zone display (`Asia/Kolkata (IST)`).
   - Live open/closed calculation banner matching SQL `public.store_open_state` semantics (`open`, `closed`, or `unknown` when no hours exist).
   - Temporary closures & holiday exceptions section:
     - Add or edit single-day date exceptions (matching `(store_id, local_date)` primary key; consecutive closure dates are added individually).
     - Past-date exceptions are rejected; creating on an existing exception date requires explicit confirmation before replacing it.
     - Specify holiday / special closure reason (fixture/Proposal 026 field).
     - Option for custom special hours (including overnight intervals) on a specific date.
     - Delete existing exception with optimistic concurrency checks (`scheduleRevision`) and instant schedule/dashboard refresh.

3. **Store Configuration Overview** (`/s/:storeId/store` Configuration Tab / Section):
   - Delivery policy summary (Coverage mode, base fee in Rupees, free delivery threshold, active serviceable PIN count).
   - Tax profile summary (Legal name, Trade name, masked/formatted GSTIN, GST registration, tax model).
   - Clear advisory notice: changes to delivery policy and tax profiles require owner submission and MYOON administrative approval.

---

## 3. Role & Store Lifecycle Authorization Matrix

| Actor / Store Status | View Profile & Hours | Edit Profile | Edit Weekly Hours | Manage Closures | Propose Delivery/Tax (Future) |
|---|---|---|---|---|---|
| **Owner** | Allowed | Allowed | Allowed | Allowed | Allowed |
| **Manager** | Allowed | Allowed | Allowed | Allowed | Refused (Owner only) |
| **Staff** | Allowed | Read-Only | Read-Only | Read-Only | Refused |
| **Suspended Store** | Allowed | Read-Only | Read-Only | Read-Only | Refused |
| **Draft / Pending Store**| Allowed | Allowed | Allowed | Allowed | Allowed |
| **Foreign Store** | 404 Opaque | 404 Opaque | 404 Opaque | 404 Opaque | 404 Opaque |

- In the UI, actions disabled for Staff or Suspended stores display clear contextual explanations rather than unhandled errors.
- At the repository layer, mutation attempts from unauthorized roles or suspended stores reject with typed business errors (e.g. `42501 unauthorised`).

---

## 4. Proposed Contracts (Proposal 026)

Stored in `packages/contracts/src/domain/store-management.ts` and `rpc/seller-store.ts`:
- `seller_store_get(p_store_id)`: returns full store details (`profile` with `revision`, `hours`, `exceptions`, `schedule_revision`, `delivery_policy_summary`, and `tax_profile_summary`).
- `seller_store_profile_update(p_store_id, p_expected_revision, p_profile)`: updates boutique name, description, address, contact email/phone, logo (`null` allowed), and cover image (`''` allowed); preserves `location_verified` when address is unchanged, resets `location_verified` when address changes, rejects stale `p_expected_revision` (`REVISION_MISMATCH`), and ignores/rejects seller-supplied verification/approval flags.
- `seller_store_hours_replace(p_store_id, p_expected_revision, p_hours)`: validates non-equal, non-overlapping weekly intervals (including cross-midnight and Sunday-to-Monday overlaps) and replaces weekly schedule with CAS `schedule_revision` check.
- `seller_store_hour_exception_set(p_store_id, p_expected_revision, p_local_date, p_is_closed, p_opens_at, p_closes_at, p_reason, p_allow_replace)`: sets or updates a single-day closure/special hours exception (`p_local_date >= store_today`), guards duplicate creation unless `p_allow_replace` is true, and checks `p_expected_revision`.
- `seller_store_hour_exception_delete(p_store_id, p_expected_revision, p_local_date)`: deletes a date-specific exception with CAS `schedule_revision` check.

All functions are **proposed, undeployed Proposal 026 RPCs** (none exist in Customer App SQL yet).
