# Step 03C: Final Seller Onboarding Audit (Local)

Date: 28 November 2026  
Status: **Audit only — no code, SQL, contracts, frontend design, or hosted Supabase changed.**  
Scope: Independent pre-Admin-Panel verification of the local seller onboarding implementation (Steps 01B–03B) against every approved Step 03A decision (D1–D16), core security requirements, eight owner-raised concerns, non-destructive SQL rebuild & recovery backup checks, skipped browser tests, and local database security advisors.

> **Strict boundaries kept:**
> - **Local development only.** Hosted Supabase was never modified or queried for writes (`local-dev/seller-auth/scripts/guard.mjs` verified unlinked, no hosted credentials, no migrations).
> - **No destructive operations.** `supabase db reset` was not run; edge-case database checks ran inside rolled-back transactions (`BEGIN ... ROLLBACK`).
> - **No new dependencies, downloads, or real personal/business data.** All evidence uses synthetic local accounts (`+91 90000 001xx`, `ABCZE1234F`, `33ABCZE1234F1ZY`, `TEST0000000001`).
> - **All authentication, legal, CA, and production launch blockers remain OPEN.**

---

## 1. Plain-Language Executive Summary

### What did we check?
1. Every approved Step 03A decision (**D1 through D16**) compared line-by-line against the actual SQL, Edge Function, shared contract, and React screens.
2. Complete **GST-registered** and **non-GST (PAN + Enrolment ID)** seller onboarding journeys, freshly re-run against the real local Supabase stack in Node integration tests and a real Microsoft Edge browser.
3. **Eight security controls:** cross-seller data isolation, direct database access restrictions, expired and unauthorized sessions, PAN encryption and masking, concurrent saves and duplicate submissions, rate limits, agreement acceptance, and verifying zero store creation or seller privileges after submission.
4. **Eight specific concerns:** 5-character vs 4-character PAN masking, duplicate PAN detection across rotated HMAC key versions, consistency when updating/clearing PAN or switching GST status, abuse of application history deletion, non-GST eligibility declarations and Enrolment ID approval rules, keeping login contact details out of public customer-care fields, local-only guards and release bundle protections, and whether `/apply` can be retired now.
5. **Rebuildability & backup integrity:** non-destructive inspection of all 14 SQL files loaded by `config.toml` and SHA-256 verification of every file in `docs/recovery/step03b-pre-business-registration/`.
6. **Skipped browser tests:** exact inspection of why 2 tests are reported as skipped in the fixture browser suite.
7. **Local database security, performance, and PL/pgSQL advisors:** run directly against `127.0.0.1:54322` using the already-installed Supabase CLI v3.2.0 with zero downloads.

### Why did we check it?
Step 04 (the **Admin Panel**) will sit directly on top of these onboarding tables, masked PAN views, duplicate flags, verification statuses, and contact snapshots to approve real sellers and create stores. Catching data-integrity, security, or rebuild defects now prevents building Admin Panel workflows on top of subtle bugs.

### What is working?
- **Core storage, RLS, and access control:** Every new table has Row Level Security enabled and forced; `anon` has zero access; `authenticated` has `SELECT` only on own rows; `seller_private` is completely hidden from the API (`PGRST106`) with zero grants even to `service_role`; all applicant mutations run through `SECURITY DEFINER` RPCs with `search_path = ''` reading `auth.uid()` from the session.
- **Both onboarding journeys work end-to-end locally:** Fresh runs passed **84/84** onboarding integration checks, **42/42** sign-in checks, **73/73** registration checks, **2/2** real-browser Edge journeys (non-GST with PAN and GST-registered, with axe WCAG 2.1 A/AA checks on Screens 2–7), **140/140** contract tests, **645/645** portal unit tests, typecheck, lint, and the **79-file / 25-rule** release bundle scan.
- **PAN encryption:** Real AES-256-GCM inside the `seller-tax-identity` Edge Function before the database ever sees the value, with fresh random 12-byte `UNIQUE` nonces, AAD bound to `user_id` and key version, separate 32-byte HMAC key in git-ignored `functions/.env`, and zero plaintext PAN in database rows, API replies, browser storage, or logs.
- **Concurrency, idempotency, rate limits, and agreement gating:** Per-user advisory lock + row lock + revision compare-and-set + `(user_id, request_id)` SHA-256 payload fingerprinting, 60 changes per 10 minutes rate limit, versioned `seller_agreements` enforcement (`LOCAL-DRAFT-0`), and verified **zero** stores, memberships, store hours, or tax profiles created on submission.
- **Recovery backup:** All **396 / 396** files in `docs/recovery/step03b-pre-business-registration/` match their `MANIFEST.sha256` hashes with zero missing or corrupted files.
- **Local database security advisors:** **0 errors** and **0 warnings** from `supabase db advisors` on `127.0.0.1:54322`.

### What problems did we find?
We found **11 concrete defects/gaps** — **6 that should be fixed now** (before Admin Panel implementation) and **5 that can be handled before hosted production launch**:

#### Must Fix Now (before Step 04B Admin Panel implementation)
1. **Clean database rebuild fails on `900_synthetic_seed.sql` (High — blocks reliable local resets):** `010_seller_accounts.sql` runs before `900_synthetic_seed.sql` and inserts user `...108` into `auth.identities`; then `900_synthetic_seed.sql` inserts identities for all `...01%` users without `ON CONFLICT DO NOTHING` / `WHERE NOT EXISTS`, crashing with `duplicate key value violates unique constraint "identities_provider_id_provider_unique" (23505)` before stores, staff, or `910` test sellers load.
2. **Verification flags are NOT reset when a seller edits verified fields during `changes_requested` (Critical Security):** Proved in Postgres: if a reviewer verifies a non-GST seller's Enrolment ID (`enrolment_verification = 'verified'`) or a GST seller's GSTIN/location and requests another fix (`changes_requested`), the seller can wipe their Enrolment ID to `''` or swap in an unverified PAN/GSTIN/address — yet `enrolment_verification`, `gstin_verification`, and `location_verification` stay `'verified'`, allowing D9 approval with a blank Enrolment ID.
3. **Contract v2 `ApplicationFieldSchema` omits `storeCategories`, `landmark`, and `weeklyHours` (High — Admin Panel blocker):** `APPLICATION_FIELDS` in `packages/contracts/src/domain/seller-application.ts` only lists legacy `/apply` fields. If an admin reviewer attaches `fieldIssues` to `storeCategories`, `landmark`, or `weeklyHours` (or `pan` / `enrolmentId`), `SellerApplicationSchema.safeParse()` fails and breaks the seller portal's application load.
4. **PAN mask exposes 5 characters (`•••••1234F`) instead of the approved 4 (`••••••234F`) (Medium — approved spec mismatch):** Across SQL (`pan_last5`), Edge Function (`pan.slice(5)`), and frontend (`maskPan`), 5 characters (all 4 serial digits plus check letter) are stored and returned instead of 4 (`pan_last4` in Step 03A §6.3).
5. **GST ↔ Non-GST switching & adapter hygiene defects (Medium):**
   - Switching Non-GST → GST (or a partial network failure on Screen 2, which runs 2–3 separate requests) can leave an **orphaned encrypted PAN row** locked inside `seller_private.applicant_tax_identity` even after the seller submits as GST-registered (proved in Postgres).
   - Switching GST → Non-GST leaves the old GST `legal_name` stuck in `seller_applications.legal_name`, which Screen 7 displays (while normal non-GST sellers show `"Not provided"`).
   - Screen 6 review summary omits `enrolmentId` for non-GST sellers even when entered.
   - `onboarding.ts` holds `pending` Screen 3/4 edits in a single module variable not cleared on save failure or `signOut()`, risking stale edits leaking across screens or accounts in the same browser tab.
   - PostgREST 16 returns `401 PGRST303` (`JWT expired`) for expired tokens, which `onboarding.ts` / `local-supabase/index.ts` do not recognize alongside `PGRST301`, showing a generic connection error instead of `"Sign in to continue."` (the server still refuses the call).
6. **Seven-screen post-submit / re-apply UI gaps (Medium — blocks D12 in the UI and `/apply` retirement):**
   - Screens 2–6 render `<LockedCard>` whenever the latest application is `rejected` or `withdrawn`, blocking rejected/withdrawn sellers from starting a new draft in the 7-screen UI even though SQL (D12) allows it.
   - `<LockedCard>` (`OnboardingFrame.tsx:175`) still links to legacy `/apply/status` instead of `/onboarding/status`.
   - Screen 7 (`/onboarding/status`) has no **Withdraw** button and no **Start a new application** button, and still prints a stale line *"Submission isn't available yet: the seller agreement and fees are still being finalized"* for drafts even when an agreement is published.

#### Handle Before Production Launch (do not block Admin Panel planning)
7. **Duplicate PAN detection fails across rotated HMAC key versions** (proved in Postgres: key V2 produces `0` flags against a V1 PAN), does not cross-check a GST seller's embedded PAN (`substr(gstin, 3, 10)`) against non-GST PANs, and does not clear stale duplicate flags on `changes_requested` resubmission.
8. **History immutability trigger and cascade retention hardening:** `forbid_event_change()` allows any trigger with `pg_trigger_depth() > 1` rather than verifying the parent `seller_applications` row is deleted, lacks a `BEFORE TRUNCATE` guard and `REVOKE DELETE, TRUNCATE ... FROM service_role`, and `ON DELETE CASCADE` from `auth.users` would erase legal agreement records and audit history of approved/decided applications if an auth user were ever deleted.
9. **Non-GST Notification 34/2023 explicit seller declaration & CA/legal sign-off (D16, OD-10):** Screen 2 currently shows only a passive info note; no explicit declaration of Notification 34/2023 conditions (goods only, single-state intra-state supply, below threshold, no supply before Enrolment ID) is collected or stored yet.
10. **Minor database & bundle-scanner hygiene:** 5 unindexed foreign keys on Step 03B tables (especially `seller_application_events(application_id)`), `seller_private.hours_issues` marked `IMMUTABLE` instead of `STABLE`, `scan-bundle.mjs` test-OTP regex covering `50010[1-5]` instead of `5001\d\d`, retiring `/apply` once fixture tests move to `/onboarding/*`, and removing local synthetic-Z/`TEST` guards before hosted deployment.
11. **All previously deferred features & open launch blockers:** Bank payouts (D7/OD-05), store photos (D6), KYC documents (D10/OD-07), 90-day PAN retention (D14), real legal agreement & fees (OD-10), CA confirmation (D16), hosted PostgREST 16.x + Orders bundle, and all 8 authentication launch blockers from `02C_LOCAL_NETWORK_SECURITY.md` §8.

### Are we ready to begin Admin Panel planning (Step 04A)?
**Conditionally YES for planning — with a short Step 03D fix pass strongly recommended before any Admin Panel implementation (Step 04B).**  
Because Step 04A is *planning only*, we already have complete clarity on what Step 04A must require (including private-only handling of login contact details and non-empty `enrolment_id` checks on approval). However, **Option 1 (Recommended)** is to run a focused **Step 03D fix pass** first to resolve defects #1–#6 so local SQL rebuilds cleanly and onboarding has zero open defects before starting Step 04A. **Option 2** is to start Step 04A planning now and fold defects #1–#6 into a pre-Step-04B fix pass. Both options await your approval at the end of this report.

---

## 2. Step 03A Decisions (D1–D16) vs Step 03B Implementation

| # | Approved Step 03A Decision | Step 03B Implementation | Verdict |
|---|---|---|---|
| **D1** | Application backend per Proposal 025 as local seeds (`020_seller_applications.sql`) | Built as local seed `local-dev/seller-auth/supabase/seller/020_seller_applications.sql` (`migrations/` stays empty). Adds `seller_agreements` and `application_review_flags`; keys `applicant_tax_identity` by `user_id` instead of `application_id`; `seller_application_events.actor` allows `applicant`/`myoon_reviewer` (no `system` yet). | **Mostly matches** (note `user_id` keying impact on D14 and GST switching) |
| **D2** | Typed columns rather than a JSON blob | `public.seller_applications` uses typed columns with SQL `CHECK` constraints (`char_length`, regexes, category allow-list, `validate_gstin`). | **Matches** |
| **D3** | Additive Contract v2 (`storeCategories`, `landmark`, `weeklyHours`, `applicationSubmitIssuesV2`); keep v1 for `/apply` | Added optionally in `packages/contracts/src/domain/seller-application.ts` and `src/rpc/seller-application.ts`; v1 preserved. **Gap:** `storeCategories`, `landmark`, and `weeklyHours` were omitted from `APPLICATION_FIELDS` / `ApplicationFieldSchema` (Defect #3). | **Partial — Defect #3** |
| **D4** | Adopt the 16 broad categories on Screen 3 for now | Shared `STORE_CATEGORIES` in `@myoon/contracts`, mirrored identically in `020_seller_applications.sql:54-57`. | **Matches** |
| **D5** | PAN encrypted by Edge Function with AES-256-GCM, local Edge secrets, mask + keyed hash; synthetic only locally | Real AES-256-GCM, random 12B `UNIQUE` nonce, seller-bound AAD, separate 32B HMAC key in git-ignored `functions/.env`, synthetic 4th-letter `Z` guard. **Mismatch:** mask exposes **5 chars** (`pan_last5`, `•••••1234F`) instead of approved **4 chars** (`pan_last4`) (Defect #4); HMAC rotation blind spot (Defect #7). | **Partial — Defects #4 & #7** |
| **D6** | Defer store logo and storefront photo | Picker hidden outside fixture mode (`StoreSetupPage.tsx:348`); local adapter rejects `replace` with `not_configured`. | **Matches** |
| **D7** | Do not store bank details until payout provider chosen (OD-05); Screen 5 disabled / "after approval" | No bank SQL objects; `bankDetails.collection = 'after_approval'`, all Screen 5 inputs disabled, button reads **Continue**, `save` rejects `not_configured`. | **Matches** |
| **D8** | Enable Screen 6 Submit only with published agreement (`LOCAL-DRAFT-0` locally); real text from legal (OD-10) | `public.seller_agreements` stores `LOCAL-DRAFT-0` + SHA-256 + `is_temporary = true`; Screen 6 disables Submit when `agreement === null`; server rejects wrong/missing version. Minor stale copy on Screen 7 draft view (`GettingStartedPage.tsx:139`). | **Matches** (minor Screen 7 draft copy) |
| **D9** | Non-GST Enrolment ID optional at submit, required before approval | DB `CHECK` (`020_seller_applications.sql:114`) blocks `status = 'approved'` for `unregistered` unless `enrolment_verification = 'verified'`. **Gap:** editing/blanking `enrolment_id` during `changes_requested` does not reset `enrolment_verification` (Defect #2); future Admin RPC must also verify `enrolment_id <> ''`. | **Partial — Defect #2** |
| **D10** | No KYC document uploads now (OD-07) | No upload tables, storage buckets, or endpoints built. | **Matches** |
| **D11** | Flag duplicate GSTIN or PAN for reviewer; never block | `seller_private.application_review_flags` populated in `seller_application_submit`, hidden from sellers. **Gaps:** fails across rotated HMAC key versions (Defect #7), does not cross-check GSTIN's embedded PAN vs non-GST PAN, and does not clear stale flags on resubmit. | **Partial — Defect #7** |
| **D12** | New draft allowed after `rejected`/`withdrawn`; blocked after `approved`; `EXISTING_SELLER` blocked | Enforced correctly in `seller_application_save` (`020_seller_applications.sql:551-560`). **Gap:** 7-screen UI locks `rejected`/`withdrawn` sellers out via `<LockedCard>` and offers no "Start a new application" button (Defect #6). | **SQL matches; UI broken — Defect #6** |
| **D13** | Save and submit rate limits (60 changes / 10 min / user) | Enforced in `seller_private.request_begin` across all 5 mutating onboarding RPCs. | **Matches** |
| **D14** | PAN retention: delete ciphertext 90 days after rejection/withdrawal (pending legal) | Deferred pending legal confirmation. Note: `pan_ciphertext` is `NOT NULL` and `applicant_tax_identity` is keyed by `user_id`, so future cleanup must check for no newer live/approved application. | **Deferred as approved** |
| **D15** | Retire `/apply` after Step 03B passes | Kept in fixture mode; 4 small UI/test couplings remain before deletion (Section 5.8). | **Pending cleanup** |
| **D16** | CA confirmation of Notification 34/2023, §393(1) TDS, and CGST §52 TCS before launch | Still open; explicitly kept as a production launch blocker. | **Open as required** |

---

## 3. Complete GST & Non-GST Journey Verification (Live Test Evidence)

All suites below were executed freshly during this audit against the running local stack (`127.0.0.1:54321`, Postgres `17.12`, PostgREST `16.5`, GoTrue `2.198.0`, Edge Runtime `1.79.1`, Mailpit `1.31.3`):

| Suite / Command | Result | What It Proved |
|---|---|---|
| `node ../local-dev/seller-auth/scripts/guard.mjs` | **Passed** (exit 0) | Local-only config, unlinked, empty `migrations/`, placeholder SMS, Mailpit-only email, `verify_jwt = true`, PAN keys only in `functions/.env`. |
| `node ../local-dev/seller-auth/tests/auth-integration.mjs` | **42 / 42 passed** | Step 01B phone OTP sign-in, session refresh/restore/local logout, cross-store isolation, customer-app compatibility. |
| `node ../local-dev/seller-auth/tests/registration-integration.mjs` | **73 / 73 passed** (+ 3 notes) | Step 02B account creation, Mailpit email verification, HMAC codes, phone-only session assurance, zero store privileges. |
| `node ../local-dev/seller-auth/tests/onboarding-integration.mjs` | **84 / 84 passed** | Step 03B GST & non-GST lifecycle, RLS, direct-write refusals, PAN AES-256-GCM decrypt + cross-user AAD failure + separate HMAC key + unique nonces, 3-tab race, 2-submit race, duplicate flags, D9 check constraint, 60/10min rate limit, zero stores/memberships created. |
| `npx playwright test --config playwright.local.config.ts e2e-local/local-onboarding.spec.ts` | **2 / 2 passed** (`2.4m`, Edge) | Full real-browser non-GST (PAN `ABCZE1234F`, Enrolment `TEST0000000001`, reload persistence on Screen 6, agreement acceptance, under-review status, zero plaintext PAN in DB/browser storage, `/s/local-test-store-a` refused) and GST (`33ABCZE1234F1ZY`, 0 PAN rows) journeys with axe WCAG 2.1 A/AA checks on every screen. |
| `packages/contracts`: `npm test` | **140 / 140 passed** (12 files) | Contract v1 & v2 schemas, GSTIN checksums, `applicationSubmitIssuesV2`, agreement schema. |
| `seller_portal`: `npm run typecheck && npm run lint && npm run test` | **Clean; 645 / 645 passed** (60 files) | TypeScript strict build, ESLint `--max-warnings 0`, all portal unit tests including `onboarding-local.test.tsx`. |
| `seller_portal`: `npm run scan:bundle` | **Passed** (79 files, 25 rules) | Zero secrets, Supabase URLs, phone numbers, source maps, fixture chunks, or local-supabase chunks in `dist/`. |

---

## 4. Security Requirements Audit

### 4.1 Cross-seller data isolation — **PASS**
- RLS is **enabled and forced** on all 6 onboarding tables (`seller_applications`, `seller_application_hours`, `seller_application_events`, `applicant_tax_identity`, `application_requests`, `application_review_flags`) plus `seller_accounts` and `store_staff`.
- Every applicant RPC derives the caller exclusively from `auth.uid()` (via `seller_private.current_applicant()`). Supplying another seller's `applicationId` to save, submit, or withdraw returns `NOT_FOUND` (verified in `onboarding-integration.mjs`).
- Direct `SELECT` on `seller_applications`, `seller_application_hours`, and `seller_application_events` returns only the caller's rows; `seller_private` is not exposed by PostgREST (`PGRST106`).
- PAN ciphertext uses AES-256-GCM with AAD `myoon-pan-v1|<userId>|<keyVersion>`, so ciphertext copied to another user fails decryption (verified live).

### 4.2 Direct database access restrictions — **PASS (with 1 pre-launch note)**
Verified directly from `information_schema.role_table_grants` and `pg_proc`:
- **`anon`:** `0` table privileges on all seller tables and `0` `EXECUTE` grants on all seller functions (`42501`).
- **`authenticated`:** `SELECT` only on `seller_accounts`, `seller_agreements`, `seller_applications`, `seller_application_hours`, `seller_application_events`, `store_staff` — zero `INSERT`, `UPDATE`, `DELETE`, or `TRUNCATE` grants (all 6 direct tampering attempts return `42501`).
- **`seller_private.*`:** `0` privileges for `PUBLIC`, `anon`, `authenticated`, **and `service_role`**.
- **`PUBLIC` function grants:** `0` seller functions grant `EXECUTE` to `PUBLIC`.
- *Notes:*
  1. `service_role` retains default table privileges on `public.seller_*` tables (including `DELETE` and `TRUNCATE` on `public.seller_application_events`); fine locally because `service_role` stays inside Docker, but should be revoked for `seller_application_events` before hosted launch.
  2. `public.seller_agreement_current()` and `public.seller_agreements` allow any `authenticated` user to read the published agreement without calling `has_phone_session()` — harmless because the seller agreement text is public terms, not private data.

### 4.3 Expired and unauthorized sessions — **PASS on server (minor UI code-mapping gap)**
Verified via live HTTP calls against `http://127.0.0.1:54321`:

| Request Type | Target | Actual Server Response | Verdict |
|---|---|---|---|
| Anonymous (no user JWT) | All 7 RPCs / `seller-tax-identity` | `42501` / HTTP `401` | **Blocked** |
| Expired JWT (`exp` 1 hour in past) | PostgREST `seller_application_get` | HTTP `401` `{"code":"PGRST303","message":"JWT expired"}` | **Blocked** |
| Expired JWT (`exp` 1 hour in past) | Edge Function `seller-tax-identity` | HTTP `401` `{"code":"UNAUTHORIZED_JWT","message":"Invalid JWT"}` | **Blocked** |
| Forged-signature JWT | PostgREST / Edge Function | HTTP `401 PGRST301` / HTTP `401 UNAUTHORIZED_JWT` | **Blocked** |
| Valid JWT with `amr: [{"method":"password"}]` | `seller_application_get` / `seller_context` / `seller-tax-identity` | `NOT_REGISTERED` / `{memberships:[], application:null, account:null}` / HTTP `403 phone_session_required` | **Blocked** |
| Phone-verified customer (no `seller_accounts` row) | `seller_application_get` | `NOT_REGISTERED` | **Blocked** |

- **Minor frontend mapping gap (included in Defect #5):** `seller_portal/src/local-supabase/onboarding.ts:58` and `src/local-supabase/index.ts:90,111` map `42501` and `PGRST301` to `'unauthenticated'` (`"Sign in to continue."`), but **do not include PostgREST 16's `PGRST303` (`JWT expired`)**. If an expired JWT reaches PostgREST (for example when token refresh fails), the server still rejects it with `401`, but the UI shows a generic network error instead of prompting the seller to sign in again.

### 4.4 PAN encryption and masking — **Encryption PASS / Masking DEFECT**
- Encryption verified live: AES-256-GCM in Edge Function (`seller-tax-identity/index.ts:58-70`), 26-byte ciphertext (10B PAN + 16B GCM tag), 12-byte random `UNIQUE` nonce per save, seller+version AAD, separate 32-byte HMAC-SHA-256 key, zero plaintext in DB rows, API replies, `localStorage`/`sessionStorage`, or logs.
- **Masking defect:** Exposes 5 characters (`•••••1234F`) instead of the approved 4 (`••••••234F`) — see Section 5.1.

### 4.5 Concurrent saves and duplicate submissions — **PASS**
- `seller_private.request_begin` takes `pg_advisory_xact_lock(hashtextextended('seller_application:' || p_user::text, 0))` to serialize all mutations per user, paired with `SELECT ... FOR UPDATE`, `revision` compare-and-set, and `(user_id, request_id)` idempotency with SHA-256 payload fingerprinting.
- Verified live: 3 parallel saves with the same revision → `1 ok, 2 REVISION_MISMATCH`; 2 parallel submits → `1 ok, 1 APPLICATION_UNDER_REVIEW`; identical retry returns cached response with no second write; reused `request_id` with different content returns `IDEMPOTENCY_KEY_REUSED`.

### 4.6 Rate limits — **PASS locally (IP/CAPTCHA still open for hosted)**
- `seller_private.request_begin` (`020_seller_applications.sql:268-271`) enforces `60` mutating operations per `10 minutes` per seller across all 5 write RPCs (`save`, `submit`, `withdraw`, `tax_identity_put`, `tax_identity_clear`).
- Verified live: 61st request returns `RATE_LIMITED`; resets after 10 minutes.
- *Minor note:* `seller_tax_identity_put`'s `exception when check_violation or unique_violation` handler (`020_seller_applications.sql:791`) returns `app_error('INVALID_CONTENT')` without calling `request_finish`, and Edge Function format rejections return before reaching SQL. IP-level rate limiting and CAPTCHA remain open hosted launch blockers (`02C` §8).

### 4.7 Agreement acceptance — **PASS**
- `public.seller_agreements` enforces at most one `is_current` row and a 64-hex SHA-256 digest.
- Screen 6 (`ReviewPage.tsx`) keeps Submit disabled whenever `agreement === null` (fixture and release builds) or either checkbox (accuracy + version-specific agreement acceptance) is unchecked, and displays a clear warning banner when `isTemporary === true`.
- `seller_application_submit` enforces `p_agreement_version = v_agreement.version`, records `agreement_version`, `agreement_sha256`, and `agreement_accepted_at`, and a table `CHECK` constraint forbids any status past `draft`/`withdrawn` without them.

### 4.8 No store creation or seller privileges after submission — **PASS**
- Verified before and after both integration and browser submissions: row counts on `public.stores` (`2`), `public.store_staff` (`3`), `public.store_hours` (`0`), and `public.store_tax_profiles` (`0`) remain unchanged.
- Table `CHECK (resulting_store_id is null or status = 'approved')` blocks linking a store before approval.
- `seller_context()` continues returning `memberships: []`, and navigating directly to `/s/local-test-store-a` shows *"This store is not available to your account"*.

---

## 5. Review of the Eight Specific Concerns

### 5.1 PAN mask exposes 5 characters instead of 4 — **DEFECT (Fix Now)**
- **What we found:** Every layer stores and returns the **last 5 characters** (`1234F`: all 4 serial digits + final check letter):
  - `local-dev/seller-auth/supabase/seller/020_seller_applications.sql:190,714` (`pan_last5 text not null check (pan_last5 ~ '^[0-9]{4}[A-Z]$')`, `'•••••' || t.pan_last5`)
  - `local-dev/seller-auth/supabase/functions/seller-tax-identity/index.ts:69` (`p_pan_last5: pan.slice(5)`)
  - `seller_portal/src/features/onboarding/domain/tax-identity-repository.ts:52-54` (`maskPan(pan)` = `` `•••••${pan.slice(5)}` ``)
- **Why this matters:** Step 03A §6.3 specified `pan_last4 char(4)` (4 exposed characters, e.g. `••••••234F`), matching the approved requirement. Because PAN characters 4 and 5 are holder type (`P`/`C`/etc.) and surname/entity initial (already known from `name_as_per_pan`), exposing 5 characters leaves only 3 letters hidden. Changing `pan_last5` → `pan_last4` (`pan.slice(6)`, regex `^[0-9]{3}[A-Z]$`, mask `••••••` + 4 chars) now ensures the Admin Panel never builds against the wrong mask format.

### 5.2 Duplicate PAN detection across different HMAC key versions — **DEFECT (Fix Before Key Rotation / Launch)**
- **What we found:** `seller-tax-identity/index.ts:65-70` computes only a single HMAC using `PAN_HMAC_KEY_V<KEY_VERSION>`, and `seller_application_submit` (`020_seller_applications.sql:668-677`) compares `WHERE t.pan_hmac = v_hmac`.
- **Live SQL proof (rolled-back transaction):** When Seller B's PAN `ABCZE1234F` was stored under `pan_hmac_key_version = 1` and Seller C submitted the **exact same PAN** computed with a rotated key (`pan_hmac_key_version = 2`), `seller_application_submit` returned `ok` and created **`flags_for_rotated_key_duplicate_pan = 0`**.
- **Related gaps noted:**
  1. A **GST seller** whose GSTIN embeds `ABCZE1234F` (`33ABCZE1234F1ZY`) and a **non-GST seller** submitting PAN `ABCZE1234F` are not cross-matched because GST applications do not compute a PAN HMAC from `substr(gstin, 3, 10)`.
  2. When a `changes_requested` application fixes a typo in its GSTIN or PAN and resubmits, old `application_review_flags` rows are never cleared.
- **How to fix cleanly before key rotation/launch:** Either keep a dedicated blind-index key or compute candidate HMACs across all active+retired `PAN_HMAC_KEY_V*` versions on save/submit (or run an offline re-HMAC job during rotation), plus cross-check `substr(gstin, 3, 10)` and refresh flags on resubmit.

### 5.3 PAN updates, clearing PAN, and switching GST registration status — **4 DEFECTS FOUND (Fix Now)**
Tracing both the UI (`BusinessTaxPage.tsx`, `business-tax.ts`, `onboarding.ts`) and direct SQL RPCs uncovered **four real consistency flaws**:

1. **CRITICAL — Editing PAN/Enrolment ID, GSTIN, or address during `changes_requested` does NOT reset reviewer verification flags:**
   - **Live SQL proof #1 (Non-GST):** Set application `e9c384ab-...` to `status = 'changes_requested'` with `enrolment_verification = 'verified'`. Called `seller_tax_identity_put` to swap the PAN and **blank `enrolment_id = ''`**. Output: `put_after_verified = ok`, `after_pan_swap_enrolment_verif = verified, enrolment_id = ''`, and `UPDATE seller_applications SET status = 'approved'` **succeeded** (`approved_with_blank_enrolment_id = approved, enrolment_id = ''`) — completely bypassing D9!
   - **Live SQL proof #2 (GST):** Set an application to `status = 'changes_requested'` with `gstin_verification = 'verified'` and `location_verification = 'verified'`. Called `seller_application_save` with a brand-new GSTIN (`33ABCZE9999F1ZU`) and new address (`999 Completely Different Road`). Output: `gst_swap_save_result = ok`, and **`gstin_verif = verified, loc_verif = verified` remained unchanged**!
   - **Root cause:** `seller_application_save` (`020_seller_applications.sql:589-597`), `seller_tax_identity_put` (`782-788`), and `seller_tax_identity_clear` (`816`) never reset verification columns when the underlying verified data changes.

2. **Orphaned encrypted PAN row when switching Non-GST → GST (or on partial Screen 2 failure):**
   - `BusinessTaxPage.tsx:195-217` performs `saveTax`, `saveApplication`, and `clearTax` as separate network calls, and SQL has no cross-table guard.
   - **Live SQL proof:** Starting from seller `...109` who had a saved PAN row in `seller_private.applicant_tax_identity`, saving and submitting a GST application (`33ABCZE1234F1ZY`) returned `gst_submit_with_orphan_pan = ok` while leaving **`orphaned_pan_rows_after_gst_submit = 1`** permanently locked in `applicant_tax_identity`!
   - **Fix:** Inside `seller_application_save` (when saving a non-empty `gstin`) and `seller_application_submit` (when `taxpayer_type <> 'unregistered'`), automatically delete any leftover `seller_private.applicant_tax_identity` row for `v_user` inside the same transaction.

3. **Stale `legal_name` when switching GST → Non-GST:**
   - `applyBusinessTax(content, 'no', values)` (`seller_portal/src/features/onboarding/business-tax.ts:128`) resets `gstin: ''` and sets `taxpayerType: 'unregistered'`, **but leaves `legalName` unchanged**. If a seller entered a GST legal name and later switched to Non-GST, the old GST legal name remains in `seller_applications.legal_name` and is shown on Screen 7 (`GettingStartedPage.tsx:190`), whereas fresh non-GST sellers see `"Not provided"` on Screen 7.

4. **Shared in-memory `pending` closure state in `onboarding.ts`:**
   - `seller_portal/src/local-supabase/onboarding.ts:84` stores `let pending = {}` inside `createLocalOnboarding(client)` (created once at app boot) and clears `pending = {}` only *after* `seller_application_save` succeeds (line 100). If a Screen 3/4 save fails and the user navigates back or signs out for another user in the same tab, stale `storeCategories`/`landmark`/`weeklyHours` stay in memory and get merged into the next save.

### 5.4 Application history deletion abuse — **Safe Against Sellers Today; Harden Before Launch**
- **What is protected:** Applicants (`authenticated`) and `anon` have zero `DELETE`/`UPDATE`/`TRUNCATE` privileges on `public.seller_application_events`, `public.seller_applications`, or `public.seller_accounts`. Direct `UPDATE` or `DELETE` on `seller_application_events` is blocked even for `postgres` and `service_role` by `seller_private.forbid_event_change()` at `pg_trigger_depth() = 1` (verified in `onboarding-integration.mjs`).
- **Two hardening weaknesses found (fix before hosted launch):**
  1. `forbid_event_change()` (`020_seller_applications.sql:169`) allows deletion whenever `pg_trigger_depth() > 1` (meaning *any* future nested trigger on any table could selectively delete history rows even while the parent application still exists), has no `BEFORE TRUNCATE` trigger, and `service_role` still holds `DELETE`/`TRUNCATE` grants on `public.seller_application_events` and `public.seller_applications`. It should additionally verify `NOT EXISTS (SELECT 1 FROM public.seller_applications a WHERE a.id = old.application_id)`, add a `BEFORE TRUNCATE` block, and revoke `DELETE, TRUNCATE` from `service_role`.
  2. `seller_applications.applicant_user_id` cascades `ON DELETE CASCADE` from `seller_accounts` ← `auth.users`. For **submitted, approved, or rejected** applications, deleting an `auth.users` row would cascade-destroy the legal agreement acceptance record (`agreement_version`, `agreement_sha256`, `agreement_accepted_at`) and reviewer audit trail (`seller_application_events`). Production should block hard-deleting users who have decided/approved applications (soft-deactivate/anonymize per legal retention rules instead).

### 5.5 Non-GST eligibility declarations and Enrolment ID approval requirements — **Gaps Found**
- **Enrolment ID approval check:** `020_seller_applications.sql:114` enforces `CHECK (status <> 'approved' or taxpayer_type <> 'unregistered' or enrolment_verification = 'verified')` (verified live). However:
  1. As proved in Section 5.3, `enrolment_verification` does not reset when `enrolment_id` is edited or blanked during `changes_requested`, and no check yet enforces `applicant_tax_identity.enrolment_id <> ''` before setting `enrolment_verification = 'verified'` (must be enforced in Step 04's Admin RPC + Step 03D reset trigger).
  2. Screen 6 (`seller_portal/src/features/onboarding/review.ts:140-151`) omits `GST Enrolment ID` from the non-GST review card even when entered.
  3. **Admin feedback schema blocker (Defect #3):** `ApplicationFieldSchema` (`packages/contracts/src/domain/seller-application.ts:255-275`) omits `storeCategories`, `landmark`, and `weeklyHours` (and has no `pan`/`enrolmentId` target). If a reviewer creates a `changes_requested` `fieldIssues` entry pointing to any of those fields, `SellerApplicationSchema.safeParse` in `onboarding.ts:70` throws `"Your application could not be read."` and locks the seller out of viewing their feedback.
- **Non-GST eligibility declarations (Pre-Launch / CA & Legal):** Screen 2 (`BusinessTaxPage.tsx:445-451`) shows only a passive info note (*"Selling without a GSTIN depends on GST rules and MYOON policy..."*). No explicit seller declaration of Notification 34/2023-Central Tax conditions (goods only, below threshold, single-state intra-state supply only, no selling until Enrolment ID is issued and verified) is collected or stored yet. Confirm exact wording with CA (D16) and legal (OD-10) before hosted launch.

### 5.6 Login contact details vs public customer-care information — **Safe Today; Explicit Step 04 Guardrail Required**
- **Today (Step 03B):** Safe. `seller_applications.contact_phone` (snapshotted from `auth.users.phone`, the owner's OTP login number) and `contact_email` (from `seller_accounts.business_email`) are readable only by the applicant via RLS. `public.stores` (`20261104060738_home_catalog.sql:49-70`) currently has **no** email or phone columns, and customer RPCs (`get_home`, `search_catalog`, `search_stores`, `get_product_details`) return zero contact fields.
- **Why this needs an explicit rule in Step 04A:** Verified from `information_schema.role_table_grants` that `anon` holds **table-wide `SELECT`** on `public.stores` (`stores_public_read` policy for `status = 'approved'`). Meanwhile, Proposal 026 (`packages/contracts/src/domain/store-management.ts:137-138`) proposes adding `contact_email` and `contact_phone` to `public.stores`.
- **Mandatory guardrail for Step 04 & Proposal 026:** Never copy `seller_applications.contact_phone` (the seller's login OTP number) or `contact_email` onto `public.stores` or into public customer-care / Consumer Protection Rules Rule 6 fields. Keep application contacts strictly private for MYOON-to-seller operations, and collect dedicated customer-facing support details separately (with explicit seller disclosure and column-level privilege separation).

### 5.7 Local-only guards and release bundle protections — **Strong (1 minor regex update)**
Verified across all 6 layers:
- `local-dev/seller-auth/scripts/guard.mjs`: blocks linked projects, non-empty `migrations/`, hosted env vars, non-placeholder SMS, non-Mailpit mailers, `verify_jwt != true`, and non-PAN entries in `functions/.env`.
- `seller_portal/vite.config.ts`: refuses `vite build` if `local-supabase` mode, `fixtures` env, or local Supabase env vars are present.
- `seller_portal/src/app/bootstrap.ts`: gates `import('../local-supabase')` behind `!import.meta.env.PROD` (compiled out of release builds).
- `seller_portal/src/app/not-configured-repositories.ts`: fails closed (`not_configured` on all repositories; `agreements.current()` returns `null`).
- `seller_portal/scripts/scan-bundle.mjs`: passed all **25 rules** across **79 files** in `dist/` with `0` source maps and `0` fixture or local-supabase chunks.
- Windows Firewall rule `MYOON-LocalSupabase-BlockInbound` (Step 02C) + local synthetic-only guards (`Z` in PAN/GSTIN, `TEST` Enrolment IDs).
- **Minor gap:** `scan-bundle.mjs:40` matches `\b50010[1-5]\b` (Step 01B test codes) and was not updated when Steps 02B/03B added `500106`–`500111` (phone numbers `9190000001\d\d` are already covered and `dist/` has zero matches). Widen to `\b5001\d\d\b` and add `LOCAL-DRAFT-0` as a marker.

### 5.8 Can the old `/apply` wizard be safely retired now? — **Not in one raw delete; 4 small gaps to close first**
The 7-screen onboarding flow works end-to-end for a first-time submission, **but deleting `/apply` and `/apply/status` today would break 4 real things:**
1. **No Withdraw action on Screen 7:** `ApplicationStatusPage.tsx` (`/apply/status`) has the Withdraw button and `WithdrawDialog`; `GettingStartedPage.tsx` (`/onboarding/status`) does not.
2. **D12 re-application blocked in 7-screen UI:** Screens 2–6 render `<LockedCard>` whenever `status` is `rejected` or `withdrawn` (blocking a new draft), and Screen 7 has no "Start a new application" action.
3. **Hardcoded `/apply` links inside current onboarding & store-picker pages:** `OnboardingFrame.tsx:175` (`LockedCard` → `/apply/status`), `SelectStorePage.tsx:47` (`Apply to sell` → `/apply`), and `getting-started.ts:79` (`fixLinkFor` fallback → `/apply?step=...`).
4. **Fixture mode & regression tests:** Fixture mode returns `agreement = null` on Screen 6 (keeping Submit disabled there), so fixture personas (`RootRedirect.tsx:33,39`) and 36+ Playwright tests (`e2e/onboarding.spec.ts`, `business-tax.spec.ts`, `store-setup.spec.ts`, `location-hours.spec.ts`, `bank-payouts.spec.ts`, `review.spec.ts`, `navigation.spec.ts`, `register.spec.ts`) still route through `/apply` and `/apply/status`.

**Recommendation:** Close items 1–3 in the Step 03D fix pass (so real local sellers never hit `/apply` or dead-end on rejection/withdrawal), then retire `/apply` in a small dedicated cleanup once fixture tests are pointed at `/onboarding/*`.

---

## 6. Local Database Rebuild & Recovery Backup Verification (Non-Destructive)

### 6.1 Recovery backup (`docs/recovery/step03b-pre-business-registration/`) — **PASS (Usable)**
Non-destructive SHA-256 verification of every entry in `MANIFEST.sha256` against files on disk:
- **Manifest entries:** `396`
- **Files present in backup (excluding manifest):** `396`
- **SHA-256 hash matches:** `396 / 396` (`0` missing, `0` corrupted)
- **Pre-03B files modified in live workspace since backup:** `26` (all cleanly recoverable from the backup)

### 6.2 Local database SQL rebuild (`config.toml` `sql_paths`) — **FAIL (Defect #1 Found)**
`local-dev/seller-auth/supabase/config.toml:79` defines:
```toml
sql_paths = ["../../../customer_app/supabase/migrations/*.sql", "./seller/*.sql"]
```
All 14 SQL files (9 customer migrations + 5 seller seeds) were audited in exact load order (`001` → `010` → `020` → `900` → `910`).
- **Why a clean rebuild fails today:** Steps 02B and 03B applied `010_seller_accounts.sql` and `020_seller_applications.sql` to the running database with `psql` without running a clean rebuild. On a fresh start or `supabase db reset`:
  1. `010_seller_accounts.sql:413-427` runs *first* and inserts user `0b000000-0000-4000-8000-000000000108` into `auth.users` and `auth.identities` (`provider = 'phone'`).
  2. `900_synthetic_seed.sql:25-29` runs *later* and executes:
     ```sql
     insert into auth.identities (...)
     select u.id::text, u.id, ... from auth.users u
     where u.id::text like '0b000000-0000-4000-8000-0000000001%';
     ```
     Because `...108` matches `like '...01%'` and there is **no `ON CONFLICT DO NOTHING` or `WHERE NOT EXISTS`**, Postgres aborts with:
     ```text
     ERROR: duplicate key value violates unique constraint "identities_provider_id_provider_unique" (SQLSTATE 23505)
     ```
     *(Reproduced live inside a rolled-back `SAVEPOINT` without altering live data.)*
  3. Because `900_synthetic_seed.sql` aborts at line 25, `local-test-store-a`, `local-test-store-b`, `store_staff` rows, and `910_onboarding_test_sellers.sql` never load on a clean rebuild.
- **Additional rebuild notes:**
  - `001`, `010`, and `020` use `CREATE POLICY` without `DROP POLICY IF EXISTS` (works on a clean database, not idempotent if re-run via `psql` against an existing database).
  - `local-dev/seller-auth/supabase/functions/.env` is git-ignored; on a fresh machine, `node ../local-dev/seller-auth/scripts/generate-local-pan-keys.mjs` must be run once before starting the stack.

---

## 7. Explanation of the Two Skipped Browser Tests

In the existing fixture Playwright suite (`484 passed, 2 skipped, 0 failed`), the **only** `test.skip` in the entire `seller_portal/e2e/` directory is in `seller_portal/e2e/payments.spec.ts:159-160`:

```ts
test('responsive matrix across all 10 viewports with bottom-nav clearance', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop-1280', 'Runs explicit multi-viewport sweeps once');
```

- `seller_portal/playwright.config.ts:27-31` runs every test file across **3 projects**: `mobile-360`, `tablet-768`, and `desktop-1280`.
- Because this single Payments test already resizes the browser across **all 10 viewports** (`1920×1080` down to `360×800`) inside a loop, it intentionally runs once under `desktop-1280` and skips under `mobile-360` and `tablet-768` (`1 test × 2 other projects = 2 skipped`) to avoid repeating the identical 10-viewport sweep 3 times.
- **Conclusion:** Intentional, completely healthy, and unrelated to seller onboarding.

---

## 8. Local Database Security, Performance & PL/pgSQL Advisors

Executed locally against `127.0.0.1:54322` using existing CLI tools (`supabase` v3.2.0, zero downloads):
- `npx supabase db advisors --workdir ../local-dev/seller-auth --type all --level info --output-format json`
- `npx supabase db lint --workdir ../local-dev/seller-auth --level warning`

| Tool / Category | Errors | Warnings | Info | Findings Relevant to Seller Onboarding |
|---|---|---|---|---|
| `db advisors` — **SECURITY** | **0** | **0** | **12** | All 12 are `rls_enabled_no_policy` (`0008`), including all 4 `seller_private` tables (`applicant_tax_identity`, `application_requests`, `application_review_flags`, `business_email_challenges`). **This is intentional and secure:** RLS is enabled + forced with zero client policies so only `SECURITY DEFINER` RPCs can access them. |
| `db advisors` — **PERFORMANCE** | **0** | **0** | **30** | `15` `unused_index` (normal on a small local test DB) + `15` `unindexed_foreign_keys`, including **5 on Step 03B tables**: `public.seller_application_events(application_id)` (queried on every `seller_application_get` and cascade delete), `public.seller_applications(resulting_store_id)`, `public.seller_applications(reviewer_user_id)`, `public.seller_applications(agreement_version)`, and `seller_private.application_review_flags(other_application_id)`. |
| `db lint` — **PL/pgSQL** (`seller_private`) | **0** | **8** | — | All 8 warnings are on `seller_private.hours_issues(jsonb)` (`020_seller_applications.sql:333`): marked `IMMUTABLE` while using `STABLE` `time`/`extract` casts, plus `v_segments int4range[] := '{}'` text-cast warning. Easy fix: mark `STABLE` and initialize `array[]::int4range[]`. *(Other `db lint` items are inside PostGIS `extensions.*` and existing `checkout_private.validate_gstin` unused loop var `i`.)* |

---

## 9. Prioritized Action Plan & Open Launch Blockers

### A. Must Fix Now (Recommended Step 03D before Step 04B Admin Panel implementation)
1. **Fix `900_synthetic_seed.sql`** (`ON CONFLICT DO NOTHING` / `WHERE NOT EXISTS` on `auth.users` and `auth.identities`) so clean local DB rebuilds succeed 100%.
2. **Reset verification flags on edits in `changes_requested`** (`enrolment_verification` on PAN/Enrolment change/clear; `gstin_verification` on GSTIN change; `location_verification` on address/city/state/PIN change).
3. **Add `storeCategories`, `landmark`, and `weeklyHours` to `APPLICATION_FIELDS` / `ApplicationFieldSchema`** (and define reviewer feedback support for non-GST `pan`/`enrolmentId`) so Admin `changes_requested` feedback never breaks seller portal parsing.
4. **Update PAN mask from 5 chars (`pan_last5`, `•••••1234F`) to approved 4 chars (`pan_last4`, `••••••234F`)** across SQL, Edge Function, and frontend helper.
5. **Close GST ↔ Non-GST switching & adapter hygiene gaps:** auto-clear `applicant_tax_identity` in SQL when saving/submitting GSTIN, clear stale `legalName` when switching to non-GST, display `enrolmentId` on Screen 6 review, clear `onboarding.ts` `pending` state on error/sign-out, and map PostgREST `PGRST303` to `unauthenticated`.
6. **Close 7-screen lifecycle UI gaps:** allow `rejected`/`withdrawn` sellers to start a new draft on Screens 2–6 (per D12), add Withdraw + Start New Application to Screen 7 (`/onboarding/status`), point `<LockedCard>` to `/onboarding/status` (not `/apply/status`), and remove Screen 7's hardcoded draft "agreement being finalized" notice when an agreement is published.
7. **Carry two explicit rules into Step 04A Admin Panel design:** (a) never copy `seller_applications.contact_phone` / `contact_email` onto `public.stores` (`anon SELECT`), and (b) require `applicant_tax_identity.enrolment_id <> ''` before setting `enrolment_verification = 'verified'`.

### B. Handle Before Production / Hosted Launch (All Open Blockers Preserved)
- Multi-version PAN HMAC lookup across rotated key versions + cross-checking GSTIN's embedded PAN vs non-GST PAN + clearing stale duplicate flags on resubmit.
- Tighten `forbid_event_change()` (`NOT EXISTS` parent application check + `BEFORE TRUNCATE` + revoke `service_role` `DELETE`/`TRUNCATE`), protect decided/approved applications from `ON DELETE CASCADE`, and implement legal-approved PAN retention (D14).
- Add explicit Notification 34/2023 non-GST seller eligibility declaration + CA confirmation (D16) + final legal seller agreement and fees (OD-10).
- Add the 5 missing FK indexes on Step 03B tables, mark `seller_private.hours_issues` `STABLE`, widen `scan-bundle.mjs` test-OTP regex to `\b5001\d\d\b` + `LOCAL-DRAFT-0`, retire `/apply` once fixture tests move to `/onboarding/*`, and remove local synthetic-Z / `TEST` guards for hosted.
- Deferred features: store photos (D6), bank payout onboarding after approval (D7/OD-05), KYC documents (D10/OD-07).
- **All 8 Authentication Launch Blockers from `02C_LOCAL_NETWORK_SECURITY.md` §8 (OPEN):** real SMS & DLT, Resend email delivery, raw API account enumeration, CAPTCHA & abuse protection, phone-vs-email session assurance, account recovery & login-identity changes, unconfirmed-account cleanup, and hosted deployment & security verification (plus hosted PostgREST 16.x + Orders bundle).

---

## 10. Readiness Decision & Next Step (Awaiting Owner Approval)

Seller onboarding's core architecture, encryption, RLS isolation, concurrency controls, and end-to-end local journeys are solid and verified with live evidence. However, **6 concrete local defects** (especially the clean-rebuild failure in `900_synthetic_seed.sql`, the `changes_requested` verification-reset bypass, the `ApplicationFieldSchema` v2 crash on reviewer feedback, and the 5-character PAN mask) directly impact Admin Panel review and approval.

**Please approve how you would like to proceed before Step 04A starts:**
- **Option 1 (Recommended):** Run a focused **Step 03D local remediation pass** first to fix the 6 "Must Fix Now" defects and verify a clean local DB rebuild, then begin **Step 04A (Admin Panel planning)** on a clean baseline.
- **Option 2:** Begin **Step 04A (Admin Panel planning)** now (designing around these findings) and schedule the Step 03B fixes before Step 04B implementation.
