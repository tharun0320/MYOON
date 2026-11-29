# MYOON Seller Portal — Stage S1B-4A: Store Management Report

**Stage:** S1B-4A (Store Profile, Operating Hours & Temporary Closures — Post-Audit Remediation) · **Date:** 2026-11-13 · **Status:** Remediated, verified, waiting for owner review  
**Design summary:** [MYOON_SELLER_S1B4A_STORE_DESIGN.md](MYOON_SELLER_S1B4A_STORE_DESIGN.md), which records the existing database models (`stores`, `store_hours`, `store_hour_exceptions`, `store_delivery_policies`, `store_tax_profiles`), field-level SQL vs fixture/Proposal 026 distinctions, and shared contract boundaries.

Everything runs on synthetic fixtures:
- No Supabase connection or deployment, and no SQL changes. Proposal 026 is documented for future server RPC development.
- `customer_app`, `admin_panel`, and the recovery copy are untouched.
- Real image uploads are not performed (preset visual selectors used).
- Nothing is committed or pushed.

---

## 1. Deliverables

| # | Deliverable | Location |
|---|---|---|
| 1 | Store Profile Screen (`/s/:storeId/store`) | `seller_portal/src/features/store/presentation/StoreProfilePage.tsx` |
| 2 | Operating Hours Screen (`/s/:storeId/store/hours`) | `seller_portal/src/features/store/presentation/StoreHoursPage.tsx` |
| 3 | Temporary Closures & Special Hours Section | `seller_portal/src/features/store/presentation/StoreClosuresSection.tsx` |
| 4 | Temporary Closure Modal Dialog | `seller_portal/src/features/store/presentation/ClosureModal.tsx` |
| 5 | Store Status & Lifecycle Banner | `seller_portal/src/features/store/presentation/StoreStatusBanner.tsx` |
| 6 | Sub-Navigation Tabs | `seller_portal/src/features/store/presentation/StoreNavTabs.tsx` |
| 7 | Store Configuration Overview Cards | `seller_portal/src/features/store/presentation/StoreConfigOverview.tsx` |
| 8 | Shared Domain Types & Validation Schemas | `packages/contracts/src/domain/store-management.ts` |
| 9 | Proposed Proposal 026 Store RPC Schemas | `packages/contracts/src/rpc/seller-store.ts` |
| 10 | Repository Interface & Synthetic Store Fixture | `seller_portal/src/features/store/domain/store-repository.ts`, `seller_portal/src/fixtures/store.ts` |
| 11 | Fixture Store Seeds (4 stores) | `seller_portal/src/fixtures/store-seed.ts` |
| 12 | Unit & Component Test Suites | `packages/contracts/src/test/seller-store.test.ts`, `seller_portal/src/features/store/store.test.tsx`, `seller_portal/src/fixtures/store.test.ts` |
| 13 | Playwright E2E Test Suite | `seller_portal/e2e/store.spec.ts` |
| 14 | Responsive Screenshots Suite (21 captures) | `seller_portal/e2e/screenshots-store.spec.ts`, `docs/screenshots/s1b4a/` |
| 15 | Architecture & Design Specification | `docs/MYOON_SELLER_S1B4A_STORE_DESIGN.md` |
| 16 | Completion Report (this document) | `docs/MYOON_SELLER_S1B4A_STORE.md` |

---

## 2. Features Implemented

### Store Profile (`/s/:storeId/store`)
- **Boutique Identity:** View and edit boutique name (1..120 chars), description (up to 2000 chars), and category/specialty label.
- **Visual Placeholders:** Select curated boutique logo presets (`logoUrl`, nullable and clearable to `null` via *"No logo"*) and cover photo presets (`coverImageUrl`, `NOT NULL DEFAULT ''` matching SQL, clearable to `''` via *"No cover image"*) without uploading live binary blobs.
- **Contact Information:** Validated contact email (`ContactEmailSchema`) and phone (`ContactPhoneSchema`, accepting Indian/E.164 numbers) stored in fixture/Proposal 026 fields, alongside physical street address (up to 240 chars).
- **Status Badges & Tamper Resistance:** Displays store approval status (`approved`, `pending`, `suspended`, `draft`), business verification badge, and coordinates verification badge. Repository rejects seller-supplied `isVerified`, `locationVerified`, `status`, or `isDemo` keys.
- **Address Change Invalidation & Preservation:** Modifying the physical boutique address from its stored value displays a warning and resets `locationVerified = false` on save; saving without changing the address preserves `locationVerified = true`.
- **Optimistic Concurrency (`revision`):** `updateProfile` checks `expectedRevision`; stale edits raise `REVISION_MISMATCH`, preserve the seller's draft, reload the latest server profile, and allow explicit *"Load latest"* or *"Retry save"*.
- **Save & Discard Actions:** Save changes with instant visual confirmation or discard uncommitted modifications.

### Business Hours (`/s/:storeId/store/hours`)
- **Weekly Schedule Editor:** Complete Monday through Sunday schedule table supporting open/closed toggles and **multiple intervals per weekday** (*"+ Add interval"* / *"Remove"*).
- **24-Hour Time Controls:** Native `<input type="time">` 24-hour `HH:MM` controls supporting any minute-accurate schedule including overnight ranges (`18:00–02:00`).
- **Validation Rules:** Rejects equal opening and closing times (`opensAt == closesAt`) and rejects all overlapping intervals — including same-day overlaps, cross-midnight overlaps, and Sunday-to-Monday rollover overlaps — with per-day field errors.
- **Timezone & SQL-Parity Live Status:** Displays the store timezone (`Asia/Kolkata`) alongside live status computed by `evaluateStoreOpenState` matching `public.store_open_state` SQL semantics (`open`, `closed`, or `unknown` when no hours exist), including yesterday overnight continuation, holiday exception precedence, and automatic Dashboard synchronization.
- **Optimistic Concurrency (`scheduleRevision`):** `replaceHours` uses compare-and-set `expectedRevision` and offers *"Retry save"* / *"Load latest"* recovery on conflict.

### Temporary Closures & Holiday Exceptions
- **Single-Day Exceptions Table:** View scheduled single-day closures and special operating hours matching `public.store_hour_exceptions` `(store_id, local_date)` primary key.
- **Add & Edit Closure Modal:** Supports both creating new exceptions and editing existing ones (`Edit` / `Remove`):
  - Date picker enforcing `localDate >= todayLocalDate` in the store timezone (rejects past-date creation/editing).
  - Duplicate-date guard when adding on an already scheduled date, requiring explicit confirmation checkbox before overwriting.
  - Radio options: *"Closed all day"* or *"Special custom hours"* (`opensAt != closesAt`, 24-hour intervals).
  - Reason / holiday label (fixture/Proposal 026 field).
  - Full keyboard accessibility: traps focus, dismisses on `Escape` or backdrop click, returns focus to opener, and recovers cleanly from `REVISION_MISMATCH`.

### Store Configuration Overview
- **Delivery Policy Summary:** Displays coverage mode (`PIN Allowlist`), base delivery fee (`₹49.00`), free delivery threshold (`₹1,500.00`), serviceable PIN count (42 active PINs), and sample PIN tags (using `formatPaise` directly with single `₹` symbol).
- **Tax Profile Summary:** Displays legal entity name, trade name, GSTIN (`33AABCI1234F1Z5`), taxpayer type (`regular`), tax model (`GST Inclusive`), and delivery GST rate (`18%`).
- **Admin Review Notices:** Explains with alert callouts that delivery policies and GSTIN profiles are platform-moderated configurations established via administrative proposals and government certificate validation; sellers cannot self-verify these details.

---

## 3. Security & Role Restrictions

| Role / State | Permissions & Presentation |
|---|---|
| **Owner** | Full edit access: update profile, change business hours, add/delete temporary closures. |
| **Manager** | Full edit access: update profile, change business hours, add/delete temporary closures. |
| **Staff** | Read-only presentation: blue informational banner displayed (*"Staff view. You have read-only access to store settings."*), all inputs disabled, save and add buttons hidden. Fixture repository enforces `42501 Insufficient privilege` on any mutation. |
| **Suspended Store** | Read-only presentation: red danger banner displayed (*"Store is suspended. All configuration modifications are disabled."*), all form inputs disabled, save and add buttons hidden. Fixture repository enforces `42501 Store suspended`. |
| **Foreign Store** | Accessing a store ID the user does not belong to returns an opaque `404 Not Found` (`P0002`), leaking zero store metadata. |

---

## 4. Shared Contracts (Proposal 026)

Shared contracts are authored in `@myoon/contracts` (`src/domain/store-management.ts` and `src/rpc/seller-store.ts`). All 5 RPCs are **proposed, undeployed Proposal 026 contracts** (none exist in Customer App SQL yet):

1. **`seller_store_get`**: Returns `SellerStoreDetails` (profile with `revision`, weekly hours, single-day exceptions, `schedule_revision`, delivery policy summary, and tax profile summary).
2. **`seller_store_profile_update`**: Requires `p_expected_revision`, enforces role checks (`owner`, `manager`) and suspended-store block, preserves `location_verified` when address is unchanged (resets when changed), validates email/phone, permits `p_logo_url: null` and `p_cover_image_url: ''`, and rejects verification/approval tampering.
3. **`seller_store_hours_replace`**: Requires `p_expected_revision`, replaces the full weekly operating schedule across weekdays 1–7, supports multiple intervals per weekday and overnight `closes_at < opens_at`, and rejects equal times or overlapping intervals (including Sun→Mon crossover).
4. **`seller_store_hour_exception_set`**: Requires `p_expected_revision`, upserts a single-day closure or custom special hours exception (`p_local_date >= store_today`), and guards duplicate dates via `p_allow_replace`.
5. **`seller_store_hour_exception_delete`**: Requires `p_expected_revision` and removes a scheduled single-day exception for a given local date.

### Field Origin Distinction (Existing SQL vs Fixture / Proposal 026 Only)
- **Existing SQL (`public.stores`, `store_hours`, `store_hour_exceptions`, `store_delivery_policies`, `store_tax_profiles`):** `id`, `name`, `category_label`, `fashion_groups`, `logo_url` (nullable), `cover_image_url` (`NOT NULL DEFAULT ''`), `address`, `description`, `location_verified`, `time_zone`, `status`, `is_verified`, `is_demo`, `updated_at`, `(store_id, iso_weekday, opens_at, closes_at)`, `(store_id, local_date, is_closed, opens_at, closes_at)`.
- **Fixture / Proposal 026 Only (not yet columns/RPCs in Customer App SQL):** `contact_email`, `contact_phone`, `exception.reason`, `profile.revision`, and `schedule_revision`.

---

## 5. Verification Results

### Summary Matrix
- **Contracts Unit Tests:** 86 passed / 86 total (8 test files)
- **Portal Unit & Component Tests:** 219 passed / 219 total (16 test files)
- **TypeScript:** 0 errors across `@myoon/contracts` and `@myoon/seller-portal`
- **ESLint:** 0 warnings, 0 errors (`--max-warnings 0`)
- **Production Build:** `tsc -b && vite build` succeeded in 294 ms (360 modules transformed)
- **Bundle Scanner:** Scanned 45 files in `dist/` against 8 rules — 0 findings (no secrets, keys, Supabase URLs, phone numbers, or real emails)
- **Playwright Suite (E2E + Axe WCAG 2.1 AA + S1B-4A Screenshots):** 171 passed / 171 total across `mobile-360`, `tablet-768`, and `desktop-1280` (24 Axe a11y checks, 21 store E2E tests, 9 screenshot captures producing 21 PNGs, and 117 prior-stage S1A–S1B-3 E2E tests)

### Bundle Size & Chunk Analysis
- `dist/index.html`: 0.96 kB (gzip: 0.43 kB)
- `dist/assets/index-_x6mn0dr.js`: 338.14 kB (gzip: 102.53 kB)
- `dist/assets/StoreProfilePage-DXBezRDY.js`: 14.75 kB (gzip: 4.10 kB)
- `dist/assets/StoreHoursPage-BNV0utHN.js`: 20.32 kB (gzip: 5.74 kB)
- `dist/assets/StoreStatusBanner-BDf9QcEB.js`: 4.31 kB (gzip: 1.27 kB)
- `dist/assets/store-management-DoDJuCXp.js`: 7.84 kB (gzip: 3.09 kB)

---

## 6. Responsive Screenshots Inventory

21 review screenshots have been captured and saved to `docs/screenshots/s1b4a/`:

| Screenshot File | Description |
|---|---|
| `desktop-1280-01-store-profile.png` | Store profile screen on desktop (identity, address, status banner, delivery/tax cards) |
| `desktop-1280-02-store-profile-address-warning.png` | Address modification warning alert displayed when address changes |
| `desktop-1280-03-store-hours.png` | Weekly operating hours schedule table with timezone banner and live status |
| `desktop-1280-04-store-closure-modal.png` | Accessible temporary closure modal dialog open with form controls |
| `desktop-1280-05-store-closures-table.png` | Temporary closures and holiday exceptions list |
| `desktop-1280-06-store-staff-view.png` | Staff view showing read-only notification and disabled controls |
| `desktop-1280-07-store-suspended-view.png` | Suspended store view with danger alert and disabled configuration |
| `tablet-768-01-store-profile.png` | Store profile screen on tablet (768 px) |
| `tablet-768-02-store-profile-address-warning.png` | Address change warning on tablet |
| `tablet-768-03-store-hours.png` | Weekly operating hours schedule on tablet |
| `tablet-768-04-store-closure-modal.png` | Closure modal on tablet |
| `tablet-768-05-store-closures-table.png` | Closures table on tablet |
| `tablet-768-06-store-staff-view.png` | Staff read-only view on tablet |
| `tablet-768-07-store-suspended-view.png` | Suspended store view on tablet |
| `mobile-360-01-store-profile.png` | Store profile screen on mobile phone (360 px, zero horizontal scroll) |
| `mobile-360-02-store-profile-address-warning.png` | Address change warning on mobile |
| `mobile-360-03-store-hours.png` | Weekly operating hours schedule on mobile |
| `mobile-360-04-store-closure-modal.png` | Closure modal on mobile |
| `mobile-360-05-store-closures-table.png` | Closures table on mobile |
| `mobile-360-06-store-staff-view.png` | Staff read-only view on mobile |
| `mobile-360-07-store-suspended-view.png` | Suspended store view on mobile |

---

## 7. Next Steps (Stage S1B-4B)

The implementation of Stage S1B-4A is complete and verified. Per instructions, execution is stopped for owner review before proceeding to **Stage S1B-4B: Team Management & Onboarding**:
- Team member list (`/s/:storeId/team`)
- Invite staff / manager flow
- Role management and revocation
- New seller onboarding checklist
