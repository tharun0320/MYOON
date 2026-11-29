# MYOON Seller Portal — Stage S1B-4A Independent Acceptance Review

**Reviewer:** Independent Code & Verification Audit (Read-Only)  
**Date:** 2026-11-13  
**Scope Audited:**
- `seller_portal` (`/s/:storeId/store`, `/s/:storeId/store/hours`, `src/features/store/`, `src/fixtures/store*.ts`)
- `packages/contracts` (`src/domain/store-management.ts`, `src/rpc/seller-store.ts`, `src/rpc/catalog.ts`, `src/test/seller-store.test.ts`)
- `docs/MYOON_SELLER_S1B4A_STORE_DESIGN.md`, `docs/MYOON_SELLER_S1B4A_STORE.md`
- Read-only SQL reference: `customer_app/supabase/migrations/20261104060738_home_catalog.sql`, `20261105085901_store_hours_exception_fix.sql`, `20261109122703_checkout_quotes.sql`

> [!IMPORTANT]
> **Final Recommendation: `HOLD`**
>
> Typechecking, ESLint, Vitest unit/component tests, bundle scanning, and 153 non-screenshot Playwright/Axe tests pass mechanically, and role-based access boundaries / synthetic isolation are well-structured. However, Stage S1B-4A has **confirmed functional defects** in core Store Hours and Store Profile behavior—including blocking `18:00–02:00` schedules in the UI, broken live open/closed and timezone calculations versus SQL `store_open_state`, double `₹₹` currency formatting in Delivery Policy, inability to clear logo/cover presets, missing concurrency protection, and gaps in closure editing and schedule validation—plus inaccurate claims in `docs/MYOON_SELLER_S1B4A_STORE.md`.

---

## 1. Category Assessment (PASS / FAIL)

| # | Audit Category | Verdict | Summary |
|---|---|---|---|
| 1 | **Contract Accuracy** | **FAIL (Partial Gaps)** | Core store identifiers, 4 store statuses (`draft`, `pending`, `approved`, `suspended`), and Proposal 026 `proposed_s0` tagging are accurate, but contracts/fixtures add columns absent from SQL (`contact_email`, `contact_phone`, `store_hour_exceptions.reason`) and diverge on nullable `cover_image_url`, URL rules (`logoUrl`), and omitted policy/tax/location fields. |
| 2 | **Operating Hours** | **FAIL** | Critical gaps vs SQL `store_open_state` and Task 2: UI dropdowns block `18:00–02:00` (`COMMON_OPEN_TIMES` ends at `12:00`), only 1 interval per weekday is preserved, `opensAt === closesAt` and overlapping intervals are unvalidated, and the live status badge ignores IST timezone, clock time, yesterday's overnight tail, and non-closed special hours. |
| 3 | **Store Profile & Verification** | **FAIL (Medium Defects)** | RBAC (`owner`/`manager` edit, `staff` and `suspended` read-only, `foreign` 404), address-change `locationVerified` invalidation, and rejection of self-verification flags work properly, **but** Delivery Policy renders `₹₹49.00` / `₹₹1,500.00`, users cannot clear logo/cover presets back to `null`, phone numbers are unvalidated, and there is no revision/optimistic concurrency guard. |
| 4 | **Temporary Closures** | **FAIL** | Add and delete flows work via accessible modal/confirm, **but** there is no Edit action for existing closures, adding a duplicate `localDate` silently overwrites without warning, past dates are accepted unvalidated, multi-day closures claimed in design docs are unimplemented, and `setException`/`deleteException` do not refresh `FIXTURE_STORES` live dashboard state. |
| 5 | **Privacy & Security** | **PASS** | 100% synthetic fixture mode (`*.invalid` emails, dummy GSTINs), zero hosted Supabase calls or credentials in `src/` and `dist/`, server-style RBAC checks inside `fixtures/store.ts` independent of UI, opaque 404 on foreign store IDs, and no seller-supplied approval/verification mutation parameters. |
| 6 | **Regression Verification** | **PASS (With Coverage Gaps)** | `verify:seller` (`84` contracts + `210` portal tests, `tsc`, `eslint`, `vite build`, `scan-bundle`) and `153` non-screenshot Playwright + Axe tests pass cleanly; `docs/screenshots/s1b4a/` (21 PNGs) untouched. However, unit/E2E tests do not cover the broken hours/closure/profile edge cases, and `docs/MYOON_SELLER_S1B4A_STORE.md` overstates what is implemented. |

---

## 2. Confirmed Defects by Severity

### High Severity

1. **Weekly Hours UI blocks `18:00–02:00` and all afternoon/evening opening times**  
   - **Where:** `seller_portal/src/features/store/presentation/StoreHoursPage.tsx:35-36`, `:224-228`  
   - **Detail:** Opening time selection is restricted to `COMMON_OPEN_TIMES = ['08:00', '09:00', '09:30', '10:00', '10:30', '11:00', '12:00']` and closing time to `COMMON_CLOSE_TIMES = ['19:00', '20:00', '20:30', '21:00', '21:30', '22:00', '23:00', '00:00', '01:00', '02:00']`. A seller **cannot enter `18:00–02:00`** (explicitly required by Task 2) or any custom time outside those fixed arrays.  
   - **Impact:** Directly contradicts `docs/MYOON_SELLER_S1B4A_STORE.md:50`, which claims the UI supports `18:00` to `02:00`.

2. **Live open/closed status banner and timezone handling diverge from SQL `store_open_state`**  
   - **Where:** `seller_portal/src/features/store/presentation/StoreHoursPage.tsx:118-131`, `seller_portal/src/fixtures/store.ts:125-133, 153, 176`  
   - **Detail:**  
     - Computes `currentIsoDow` from browser local `new Date().getDay()` while computing `todayDateStr` from UTC (`today.toISOString().slice(0, 10)`), ignoring `details.profile.timeZone` (`Asia/Kolkata`). Near UTC midnight (00:00–05:30 IST), date and weekday disagree.  
     - Sets `isCurrentlyOpen = true` whenever a weekly row exists for `currentIsoDow`, ignoring the current clock time against `opensAt` / `closesAt` (shows green `'Scheduled: 10:30 – 21:00'` badge at all hours).  
     - Ignores yesterday's overnight tail (`closesAt <= opensAt` carrying into today before `closesAt`), including Sunday-to-Monday transitions and yesterday non-closed exceptions evaluated by `public.store_open_state` (`20261105085901_store_hours_exception_fix.sql:35-66`).  
     - Ignores non-closed special-hour exceptions (`todayException` when `!todayException.isClosed`) in the live status branch (`L124-131`).  
     - Never emits `'unknown'` when `weeklyHours` is empty (`20261105085901_store_hours_exception_fix.sql:53-55`), showing `'Closed today'` instead.  
   - **Impact:** Misrepresents live store availability and contradicts `docs/MYOON_SELLER_S1B4A_STORE.md:51`.

### Medium Severity

3. **Double rupee prefix (`₹₹49.00`, `₹₹1,500.00`) in Delivery Policy Overview**  
   - **Where:** `seller_portal/src/features/store/presentation/StoreConfigOverview.tsx:43, 50` vs `packages/contracts/src/domain/money.ts:34-39, 79-85`  
   - **Detail:** `formatPaise()` uses `Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR' })`, which already prepends `₹`. `StoreConfigOverview.tsx` wraps it as `` `₹${formatPaise(...)}` ``, rendering `₹₹49.00` for Base Delivery Fee and `₹₹1,500.00` for Free Delivery Threshold.

4. **Multi-interval schedules silently dropped; overlapping intervals and `opensAt === closesAt` unvalidated**  
   - **Where:** `packages/contracts/src/domain/store-management.ts`, `seller_portal/src/features/store/presentation/StoreHoursPage.tsx:38-59`, `seller_portal/src/fixtures/store.ts:114-136`  
   - **Detail:**  
     - SQL `public.store_hours` has `primary key (store_id, iso_weekday, opens_at)`, allowing multiple intervals per day (e.g., morning + evening shifts). `StoreHoursPage.tsx:41` (`weeklyHours.find((h) => h.isoWeekday === w)`) reads only the first interval per weekday and overwrites any additional intervals on save.  
     - Neither `StoreHourSchema`, `SellerStoreRpc.seller_store_hours_replace`, `fixtures/store.ts`, nor `StoreHoursPage.tsx` checks for overlapping same-day intervals or Sunday-to-Monday overnight tails overlapping Monday opening. (`docs/MYOON_SELLER_S1B4A_STORE.md:87` inaccurately claims `seller_store_hours_replace` rejects overlapping intervals.)  
     - Equal times (`opensAt === closesAt`, e.g., `10:00`–`10:00`) are accepted by schema and UI without error, yet `isOvernightInterval` (`closesAt <= opensAt`) treats them as overnight and SQL `store_open_state` evaluates `v_time >= opens_at and (closes_at <= opens_at or ...)` as always open after `opens_at` (or 24h loop with overnight tail).

5. **Cannot clear Logo or Cover Image preset back to `null`**  
   - **Where:** `seller_portal/src/fixtures/store.ts:93-94`, `seller_portal/src/features/store/presentation/StoreProfilePage.tsx:167-212`  
   - **Detail:** Selecting `<option value="">No logo</option>` or `"No cover image"` passes `null` in `StoreProfileUpdateInput`, but `fixtures/store.ts:93-94` computes `logoUrl: profileInput.logoUrl ?? store.profile.logoUrl` and `coverImageUrl: profileInput.coverImageUrl ?? store.profile.coverImageUrl`, silently keeping the existing image.

6. **Missing Closure Edit UI, silent duplicate-date overwrite, and missing multi-day closure support**  
   - **Where:** `seller_portal/src/features/store/presentation/StoreClosuresSection.tsx:79-111`, `ClosureModal.tsx`, `seller_portal/src/fixtures/store.ts:138-160`  
   - **Detail:**  
     - The closures table only provides a `Remove` button (`StoreClosuresSection.tsx:96-106`); there is no `Edit` action to modify an existing exception.  
     - Entering an already-scheduled `localDate` in `ClosureModal` silently replaces the existing exception (`fixtures/store.ts:147`) with no warning or confirmation.  
     - `docs/MYOON_SELLER_S1B4A_STORE_DESIGN.md:66` claims support for `"one-day or multi-day closure date"`, whereas `ClosureModal.tsx` only accepts a single `localDate` input.  
     - `ClosureModal.tsx` and `fixtures/store.ts` do not reject past dates (`localDate < today`) or same-time special hours (`opensAt === closesAt`), and `setException`/`deleteException` do not sync `FIXTURE_STORES` dashboard open state.

7. **No optimistic concurrency / revision conflict detection on Profile or Hours**  
   - **Where:** `packages/contracts/src/rpc/seller-store.ts`, `seller_portal/src/features/store/domain/store-repository.ts`, `seller_portal/src/fixtures/store.ts`  
   - **Detail:** Unlike S1B-1 products and S1B-2 inventory/pricing, neither profile updates nor hours/exception mutations pass or verify an expected `updatedAt` / revision token. Concurrent edits silently overwrite prior changes with no conflict error path.

### Low Severity

8. **Missing contact phone/email Zod validation & minor UI details**  
   - `StoreProfileSchema` (`packages/contracts/src/domain/store-management.ts:39-57`) types `contactEmail` and `contactPhone` as unconstrained `z.string().nullable()` rather than validating email or Indian phone syntax (`StoreProfilePage.tsx` relies solely on `<input type="email">` and has no phone validation at all).
   - `StoreProfilePage.tsx:324` keys `<StoreProfileForm>` on `${updatedAt}-${id}`, while `StoreHoursPage.tsx:335` keys `<StoreHoursForm>` only on `JSON.stringify(storeDetails.weeklyHours)`, which resets dirty unsaved form inputs if weekly hours refetch, yet does not include `storeId` in the key explicitly.

---

## 3. Verification Results (Observed Execution Outputs)

All verification commands below were executed on **2026-11-13** without modifying application files or overwriting `docs/screenshots/s1b4a/`.

### Build, Static Analysis, Bundle Scan & Unit Tests (`npm run verify:seller`)

| Check | Command | Exact Result |
|---|---|---|
| Contracts Typecheck | `npm run verify --workspace @myoon/contracts` (`tsc --noEmit -p tsconfig.json`) | **PASS** (0 errors) |
| Contracts Vitest | `vitest run` (`@myoon/contracts`) | **8 / 8 files passed, 84 / 84 tests passed** (`668ms`; includes `src/test/seller-store.test.ts`: 7 tests) |
| Portal Typecheck | `tsc -b --noEmit` (`@myoon/seller-portal`) | **PASS** (0 errors) |
| Portal ESLint | `eslint . --max-warnings 0` | **PASS** (0 errors, 0 warnings) |
| Portal Vitest | `vitest run` (`@myoon/seller-portal`) | **16 / 16 files passed, 210 / 210 tests passed** (`16.95s`; includes `store.test.ts`: 8 tests, `store.test.tsx`: 9 tests) |
| Production Build | `tsc -b && vite build` | **PASS** (`359 modules`, built in `396ms`; route-split chunks: `StoreProfilePage-BCE4fl9U.js` `12.80 kB`, `StoreHoursPage-Biwhd9Bt.js` `11.90 kB`, `StoreStatusBanner-wXvlEMvM.js` `3.79 kB`, `store-management-B6ejNH8B.js` `2.31 kB`, `index-BbOA9c2u.js` `338.13 kB` / gzip `102.54 kB`) |
| Bundle Scan | `node scripts/scan-bundle.mjs` | **PASS** (`45` files in `dist/` scanned against 8 rules; 0 leaks, 0 secrets, 0 Supabase URLs) |
| Static Secret Scan | `Select-String` across `seller_portal/src` & `packages/contracts/src` | **PASS** (`0` matches for `supabase\.co`, `service_role`, real personal domains, JWTs, or live keys) |

### Playwright E2E & Axe Accessibility Regression Suite

Executed explicitly across the **7 non-screenshot spec files** (`e2e/a11y.spec.ts`, `e2e/inventory-review-fixes.spec.ts`, `e2e/inventory.spec.ts`, `e2e/navigation.spec.ts`, `e2e/orders.spec.ts`, `e2e/products.spec.ts`, `e2e/store.spec.ts`) across all 3 viewports (`mobile-360`, `tablet-768`, `desktop-1280`, Microsoft Edge channel):

- **Total Executed:** **153 / 153 passed (`3.1m`)**, 0 failed, 0 skipped.
  - **`e2e/a11y.spec.ts`:** 24 / 24 passed (8 flows × 3 viewports, Axe WCAG 2.1 AA, including S1B-4A Store Profile, Store Hours, and Closure Modal).
  - **`e2e/store.spec.ts`:** 12 / 12 passed (4 tests × 3 viewports).
  - **Prior Stage Regression (`navigation`, `products`, `inventory`, `inventory-review-fixes`, `orders`):** 117 / 117 passed.
- **Excluded Intentionally:** The 5 `e2e/screenshots*.spec.ts` files (`33` screenshot-writing tests = 11 tests × 3 viewports, accounting for the `186` total cited in `docs/MYOON_SELLER_S1B4A_STORE.md:103`) were omitted so existing screenshot artifacts remained untouched. Verified all 21 PNGs in `docs/screenshots/s1b4a/` still carry original timestamps `2026-11-12 22:42–22:45`.

---

## 4. Missing Test Coverage

1. **Operating Hours Edge Cases (Untested in Unit, Component & E2E suites):**
   - Entering and saving `18:00–02:00` or custom/afternoon opening hours (currently blocked in UI).
   - Multi-interval weekdays (e.g., two intervals on the same day), overlapping intervals, `opensAt === closesAt`, and Sunday-to-Monday overnight crossover.
   - Timezone-pinned (`Asia/Kolkata`) live open/closed calculation near UTC midnight (`00:00–05:30 IST`), closed-window boundaries (`opensAt` inclusive, `closesAt` exclusive), overnight tails from the previous day, and special-hours exceptions (`isClosed: false`).
   - Empty `weeklyHours` (`unknown` state parity with `store_open_state`).
2. **Store Profile Edge Cases:**
   - Updating unchanged address preserving `locationVerified: true` via UI submit, and clearing `logoUrl` / `coverImageUrl` back to `null` ("No logo" / "No cover image").
   - Unchanged-flag enforcement if a malicious/modified caller attempts to inject `isVerified`, `locationVerified`, or `status` into `updateProfile`.
   - Manager role profile/hours mutation E2E test (`store.spec.ts` only tests Owner, Staff, and Suspended).
   - Store-switching / account-switching cache isolation specifically on `/s/:storeId/store` and `/s/:storeId/store/hours`.
   - Revision / `updatedAt` conflict handling and discard-unsaved-changes behavior.
3. **Temporary Closures Edge Cases:**
   - Editing an existing exception, duplicate-date conflict/warning, past-date rejection, special-hours (`isClosed: false`) add/display in UI (`store.spec.ts` and `store.test.tsx` only exercise closed-all-day additions), and exception-delete confirmation/cancellation.

---

## 5. Fixture vs SQL Compatibility Findings

Reference SQL migrations: `20261104060738_home_catalog.sql`, `20261105085901_store_hours_exception_fix.sql`, `20261109122703_checkout_quotes.sql`. All 5 `seller_store_*` RPCs in `packages/contracts/src/rpc/seller-store.ts` are correctly marked `proposed_s0` in `packages/contracts/src/rpc/catalog.ts:42-46` and do not exist in SQL yet.

| Entity / Concept | SQL Ground Truth (`customer_app/supabase/migrations`) | Contracts & S1B-4A Fixtures (`packages/contracts` & `seller_portal`) | Compatibility Finding |
|---|---|---|---|
| **Identifiers & Statuses** | `stores.id` regex `^[a-z0-9]+(-[a-z0-9]+)*$`; `status in ('draft', 'pending', 'approved', 'suspended')` | `StoreIdSchema`, `STORE_STATUSES` | **Match** |
| **Store Contact Fields** | *No `contact_email` or `contact_phone` columns on `public.stores`* | `StoreProfile.contactEmail`, `contactPhone` and `seller_store_profile_update` params (`p_contact_email`, `p_contact_phone`) | **Fixture/Contract-Only** — requires SQL migration or separate table in Proposal 026. |
| **Cover Image Nullability** | `stores.cover_image_url text not null default ''` | `seller_store_profile_update.p_cover_image_url` is `.nullable().optional()`; `StoreProfile.coverImageUrl` is `z.string().nullable()` | **Mismatch** — server RPC must coalesce `null` to `''` if column stays `NOT NULL`. |
| **Logo / Cover URL Format** | `logo_url text`, `cover_image_url text not null default ''` (no HTTPS check in SQL) | `StoreProfileSchema` allows any string (`/placeholder-logo.png`); `StoreSummarySchema` (`domain/store.ts:20`) requires `https://` URL | **Internal Contract Divergence** — fixture presets fail `StoreSummarySchema` if mapped without `null` coercion (currently worked around by hardcoding `logoUrl: null` in `fixtures/index.ts:263`). |
| **Omitted Store Columns** | `stores.location` (`geography(point, 4326)`), `check (not location_verified or location is not null)`, `stores.created_at` | Omitted from `StoreProfile` / `SellerStoreDetails` | **Expected** for summary UI, **must** be enforced atomically in SQL when `address` changes (`location = null`, `location_verified = false`). |
| **Store Hours PK & Multiple Intervals** | `public.store_hours`: `primary key (store_id, iso_weekday, opens_at)` | `StoreHoursPage` stores a single 7-day map (`1` entry max per weekday) | **Mismatch** — UI/replace flow drops multi-interval rows supported by SQL. |
| **Hours Exceptions & `reason`** | `public.store_hour_exceptions` has `(store_id, local_date, is_closed, opens_at, closes_at, created_at)` — *no `reason` column* | `StoreHourExceptionSchema` and `seller_store_hour_exception_set` include `reason` | **Fixture/Contract-Only** — requires adding `reason text` column to `store_hour_exceptions` in Proposal 026 (or dropping it). |
| **Open State Function** | `public.store_open_state(p_store_id, p_at)` handles `v_tz`, `isodow`, today exception, yesterday overnight tail & yesterday non-closed exception, and `'unknown'` if no rows | `StoreHoursPage.tsx` and `fixtures/store.ts` use browser local weekday + UTC date + schedule-existence check | **Broken Parity** — frontend calculation must mirror `store_open_state` using `Intl.DateTimeFormat` with `profile.timeZone`. |
| **Delivery Policy & Tax Profile** | `store_delivery_policies` (`id`, `revision`, `is_current`, `created_at`, plus `store_delivery_zones`), `store_tax_profiles` (`id`, `revision`, `is_current`, `created_at`) | `StoreDeliveryPolicySummarySchema` & `StoreTaxProfileSummarySchema` omit revision/id metadata and delivery zones | **Summary Subset** — acceptable for read-only overview, provided Proposal 026 `seller_store_get` queries `is_current = true`. |

---

## 6. Backend Requirements for Future Proposal 026

Before implementing SQL RPCs for Stage S1B-4A in Proposal 026, backend migrations and functions must address:

1. **Schema Additions & Normalization:**
   - Decide whether to add `contact_email` / `contact_phone` to `public.stores` (with domain/length constraints) and `reason text` to `public.store_hour_exceptions`.
   - Reconcile `cover_image_url` (`NOT NULL DEFAULT ''` vs `NULL`) across SQL, `StoreSummarySchema`, and `StoreProfileSchema`.
2. **Authorization & Lifecycle Guards (`SECURITY DEFINER` RPCs):**
   - Enforce store membership for `owner` and `manager` on all 4 mutating RPCs (`seller_store_profile_update`, `seller_store_hours_replace`, `seller_store_hour_exception_set`, `seller_store_hour_exception_delete`); reject `staff` with `42501`.
   - Reject mutations on `suspended` stores (`42501`); return opaque `P0002` / not-found for foreign `store_id`.
   - Never accept `status`, `is_verified`, `location_verified`, `is_demo`, `location`, delivery policy fields, or GST/tax profile fields from caller parameters.
3. **Atomic Location Invalidation & Optimistic Concurrency:**
   - When `btrim(p_address) <> btrim(existing.address)` (or canonicalized address changes), atomically set `location_verified = false` and `location = null` (respecting SQL constraint `check (not location_verified or location is not null)`).
   - Add `p_expected_updated_at` (or revision token) to `seller_store_profile_update` and `seller_store_hours_replace` so stale writes fail with a conflict error (`40001` / domain conflict).
4. **Operating Hours & Exceptions Integrity:**
   - In `seller_store_hours_replace`, validate `opens_at <> closes_at`, reject overlapping intervals within the same `iso_weekday`, and reject an overnight interval on day `d` whose `(00:00..closes_at)` tail overlaps an interval starting on day `(d % 7) + 1` (including Sunday-to-Monday).
   - In `seller_store_hour_exception_set`, validate special-hours intervals (`opens_at <> closes_at`) and enforce explicit upsert vs conflict semantics if callers need duplicate-date protection.
   - Ensure `seller_store_get` reads current active rows (`is_current = true` for `store_delivery_policies` and `store_tax_profiles`) and delegates live open-state calculation to `public.store_open_state(p_store_id, now())` rather than duplicating logic client-side.

---

## 7. Final Recommendation: **`HOLD`**

Do not promote Stage S1B-4A for owner acceptance yet. Resolve the following blockers before re-review:
1. Replace the restricted `COMMON_OPEN_TIMES` / `COMMON_CLOSE_TIMES` dropdowns so any valid `HH:MM` interval (specifically `18:00–02:00` overnight and custom daytime hours) can be entered and edited, and support/preserve multiple intervals per day or explicitly guard against silent drops.
2. Fix `StoreHoursPage.tsx` and `fixtures/store.ts` live open/closed + weekday/date calculations to use the store's `timeZone` (`Asia/Kolkata`), current local time, yesterday's overnight tail, and non-closed special hours consistently with SQL `store_open_state`, and synchronize `setException`/`deleteException` with Dashboard open state.
3. Add client + schema + fixture validation for `opensAt === closesAt`, overlapping intervals (including Sunday-to-Monday overnight crossover), contact phone/email validation, and past/duplicate closure dates.
4. Fix `StoreConfigOverview.tsx:43,50` removing the extra `₹` prefix (`₹₹49.00` → `₹49.00`), fix `fixtures/store.ts:93-94` so selecting `"No logo"` / `"No cover image"` actually clears `logoUrl` / `coverImageUrl` to `null`, add closure Edit support (and either support multi-day closures or remove the multi-day claim from docs), and add optimistic concurrency (`updatedAt`) conflict checks.
5. Correct inaccurate statements in `docs/MYOON_SELLER_S1B4A_STORE.md` (`18:00–02:00` claim, IST computation claim, overlap validation claim) and add unit/E2E tests covering all repaired scenarios.
