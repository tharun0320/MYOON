# MYOON Seller Portal — Backend Readiness Register

Started in Phase 13 on 26 November 2026. This register tracks what the Seller Portal can do and what each module still needs before it can leave fixture mode. Section 0 records the later local seller backend work and the Admin Panel plan.

This is a status and requirements document. Local implementation evidence and hosted deployment readiness have separate gates.

## The frontend is not a security boundary

Every role check in the Seller Portal is a **rendering hint**. The contract helper `roleHasCapabilityHint` says so in its own documentation.

The fixture repositories re-check membership, role and store status on each call so the browser tests exercise refusals. They still run inside the browser, so they protect nothing.

Production security must come from server-side enforcement:
- Authenticated sessions.
- Row-level security.
- `SECURITY DEFINER` functions that re-derive the caller from the session, never from a parameter.

The frontend cannot provide that.

## How the frontend is wired today

- **Fixture mode** (`--mode fixtures`, written to `dist-fixtures/`). In-browser repositories with synthetic data, 250 ms latency, and controls for the empty, error and slow states.
- **Release build** (`dist/`). Every repository is the *not-configured* implementation in `src/app/not-configured-repositories.ts`. Every call rejects with `RepositoryError('not_configured')`, so the app fails closed instead of falling back to fixture sign-in.
- **Build guard.** `vite.config.ts` refuses a release build that asks for fixtures. `scripts/scan-bundle.mjs` checks `dist/` against 21 rules for secrets, keys, Supabase URLs, phone numbers, real email addresses, fixture personas, fixture IDs and fixture notices. Phase 13 added the "(sample data)" label to the rules.
- **RPC catalog.** `packages/contracts/src/rpc/catalog.ts` records where each named server function stands. It also defines a `hosted_dev` stage (applied to the hosted development project); no seller entry uses it today.
  - `local_proposal_on_hold`: SQL written in Proposals 011–023 and verified only locally. On hold until hosted PostgREST is 16.x.
  - `proposed_s0`: named in Proposals 024–030. No SQL written.
  - Nothing in the catalog calls a server.

## Conventions used in every entry

- **Required APIs/RPCs** use the catalog names where they exist. *Not yet named* means no server contract has been proposed.
- **Integration tests** are the server-side tests needed before the adapter replaces the fixture. The existing unit and browser tests remain the frontend contract.

---

## 0. Progress, 28 November 2026 (Steps 03B, 03C & 03D)

> **Seller business registration (onboarding Screens 2–7): LOCAL DEVELOPMENT ONLY. Not deployed, and not production-ready.**
>
> **What works locally** (local seed `020_seller_applications.sql`):
> - application draft, save and resume, submit, withdraw;
> - GST and non-GST paths;
> - PAN encrypted by the Edge Function `seller-tax-identity` (AES-256-GCM, unique nonces, a separate HMAC key, versioned keys);
> - a versioned seller agreement accepted before submit (a temporary local text only);
> - duplicate-identity flags for the reviewer;
> - revision, idempotency and rate-limit protection.
>
> **What a submission does not do:** create a store, membership or approval.
>
> **Step 03C Final Seller Onboarding Audit (28 November 2026, `docs/backend-learning/03C_SELLER_ONBOARDING_AUDIT.md`):**
> - **Fresh verification passed:** 84/84 onboarding integration, 42/42 sign-in integration, 73/73 registration integration, 2/2 real-browser local E2E journeys (non-GST PAN + GST, axe on every screen), 140/140 contract tests, 645/645 portal unit tests, typecheck, lint, 79-file/25-rule bundle scan, 396/396 recovery backup SHA-256 check, and local `supabase db advisors` (0 errors, 0 warnings; 12 intentional private-table `rls_enabled_no_policy` info items). The 2 skipped fixture E2E tests are an intentional single-project viewport sweep in `e2e/payments.spec.ts:160`.
> - **Defects found — fix now before/alongside Admin Panel implementation (Step 03D recommended):**
>   1. `900_synthetic_seed.sql` fails a clean DB rebuild (`23505` duplicate `auth.identities` for `...108` inserted earlier by `010_seller_accounts.sql`).
>   2. Editing PAN/Enrolment ID, GSTIN, or address during `changes_requested` does not reset `enrolment_verification`, `gstin_verification`, or `location_verification` (allows bypassing D9 with a blank Enrolment ID).
>   3. Contract v2 `ApplicationFieldSchema` omits `storeCategories`, `landmark`, and `weeklyHours` (breaks parsing if a reviewer attaches `fieldIssues` to them).
>   4. PAN mask exposes 5 characters (`pan_last5`, `•••••1234F`) instead of the approved 4 (`pan_last4`, `••••••234F`).
>   5. GST ↔ Non-GST switching / adapter hygiene: orphaned PAN row can remain on GST submit; switching GST → Non-GST leaves stale `legal_name`; Screen 6 omits `enrolmentId`; `onboarding.ts` `pending` state is not cleared on failure/sign-out; PostgREST `PGRST303` (expired JWT) is not mapped to `unauthenticated`.
>   6. Seven-screen UI blocks D12 re-application after `rejected`/`withdrawn` via `<LockedCard>` (which still links to `/apply/status`), Screen 7 lacks Withdraw and Start New Application controls and shows stale draft wording, and Step 04 approval must never copy login `contact_phone`/`contact_email` onto `public.stores` (`anon SELECT`).
> - **Tracked for before production launch:** multi-version PAN HMAC duplicate lookup across rotated keys (+ GSTIN embedded-PAN cross-check and resubmit flag cleanup), `forbid_event_change()` + `TRUNCATE` + `ON DELETE CASCADE` hardening for decided applications, explicit Notification 34/2023 non-GST seller declaration, 5 missing FK indexes + `hours_issues` `STABLE`, widening `scan-bundle.mjs` OTP regex (`5001\d\d`), retiring `/apply` once fixture tests move to `/onboarding/*`, and removing local synthetic-Z/`TEST` guards.
>
> **Step 03D Seller Onboarding Fixes (28 November 2026, `docs/backend-learning/03D_SELLER_ONBOARDING_FIXES.md`): defects 1–6 above are FIXED locally, with evidence.**
> - **Fixed:**
>   - clean rebuild;
>   - database-enforced verification resets;
>   - a blank Enrolment ID cannot be verified;
>   - PAN-free reviewer messages;
>   - feedback fields `storeCategories`, `landmark`, `weeklyHours`, `pan`, `enrolmentId`;
>   - four-character PAN mask;
>   - atomic GST/non-GST cleanup with per-application PAN snapshots;
>   - legal name cleared on switching to non-GST;
>   - non-GST eligibility declaration (provisional `LOCAL-NONGST-0`);
>   - Enrolment ID on Screen 6;
>   - half-saved details cleared after a failed save, on sign-out and on account switch;
>   - `PGRST303` mapped to sign in again;
>   - rejected or withdrawn sellers start a new application;
>   - Withdraw (with confirmation) and Start New Application on Screen 7;
>   - flags recalculated on resubmission.
> - **Results:**
>   - 112/112 onboarding integration, 42/42 sign-in, 73/73 registration;
>   - 144/144 contracts, 652/652 portal unit tests, plus typecheck, lint, build and bundle scan;
>   - 9/9 local browser journeys;
>   - 484 passed and 2 intentionally skipped fixture browser tests;
>   - advisors: 0 errors, 0 warnings;
>   - clean initialization, reset and re-run all passed on an isolated throwaway project.
> - **Step 04 rules:**
>   - never copy `contact_phone` or `contact_email` onto `public.stores`;
>   - the Admin RPC must check the revision and lock the row;
>   - verify the submitted snapshot only.
> - **Still tracked, not resolved:**
>   - multi-version HMAC duplicate detection and the GSTIN embedded-PAN cross-check;
>   - audit-history hardening (`forbid_event_change`, `TRUNCATE`, `service_role` grants, cascades);
>   - PAN and snapshot retention (D14);
>   - CA and legal wording for the declaration (D16, OD-10);
>   - four seller foreign-key indexes;
>   - retiring `/apply`;
>   - removing local synthetic guards.
>
> **Deferred:** bank details, store photos, KYC documents, the admin approval panel (Proposal 030), PAN retention (waiting for legal) and production.
>
> **Still open:** every authentication launch blocker (02C §8), the real seller agreement and fees (OD-10), and CA confirmation of the GST and PAN rules (03A D16).

### Step 04A — Admin Panel planning, 29 November 2026

**Status.** Step 03D is approved for local development. Step 04A is an architecture audit and plan. Owner approval is pending for Step 04B. See [04A Admin Panel Plan](backend-learning/04A_ADMIN_PANEL_PLAN.md).

- **Reuse.** Proposal 030 is a design, and the active Admin Panel directory is empty. Reuse the workspace stack and shared contracts, the existing seller submission and feedback paths, and the current store, membership, hours and tax profile tables.
- **Proposed design.** A separate admin app and browser origin in the MYOON workspace. Named employees sign in using work-email invitations and TOTP. The server checks live roles and session state on each operation. A Verification Officer checks the submitted revision and a different Approval Manager decides. Super Admin manages employee access and audit oversight. Role bundles remain pending OD-08 and OD-15-08.
- **Approval outcome.** Create exactly one pending store, owner membership, submitted hours and private tax draft together with the decision record and audit. Keep store activation separate. Seller login phone and verified email stay out of public fields.

| Gate | Readiness requirements |
| --- | --- |
| Before backend-connected local Admin Panel testing | Immutable submission revisions, synthetic GST and non-GST checks, multi-version PAN HMAC and GSTIN/PAN matching, live MFA and revocation, guarded employee APIs, revision/lock/retry protection, append-only audit and decided-record deletion protections, message redaction and customer order refusals. Use a disposable local workdir with synthetic data and prove rollback and seller/customer regressions. |
| Before real production approvals | Authorized evidence channels and signed-off GST/non-GST, tax defaults, agreement and fees, PAN and historical snapshot retention, staff recovery and monitoring, production key rotation/backfill coverage, closure of legacy admin and customer data authorization holes, staged deployment and evidence of pending-store isolation. Pending business approval still requires later activation, including non-GST same-state ordering and reporting when applicable. |

**Open launch work carries forward.** All eight Step 02C authentication blockers and pending independent LAN confirmation retain their prior status. Keep OD-10, D16, D14, the photo, payout and KYC dependencies, the four seller FK indexes, D15 and hosted synthetic-guard separation tracked. The Orders bundle, PostgREST 16.x owner gate (OD-15-02), Proposals 023 and 024, other Phase 15 defects and separate Orders, COD, Cron, FCM and Cashfree activation decisions remain open. [Step 02C](backend-learning/02C_LOCAL_NETWORK_SECURITY.md) · [Step 03D](backend-learning/03D_SELLER_ONBOARDING_FIXES.md) · [Phase 15 audit](MYOON_PHASE15_BACKEND_AUDIT_MASTER_REPORT.md)

### Step 04B.1 — Admin authentication and security foundation (local), 29 November 2026

> **LOCAL DEVELOPMENT ONLY. Not deployed, and not production-ready. Complete locally and awaiting owner approval before Step 04B.2.** See [04B.1 Admin Auth & Security Implementation](backend-learning/04B1_ADMIN_AUTH_SECURITY_IMPLEMENTATION.md).

- **What works locally:**
  - Separate Admin Panel app (`admin_panel/`, dedicated origin `http://localhost:5175`, zero browser web storage/cookies, fail-closed release build, and bundle scan).
  - Invite-only `@myoon-admin.test` employee accounts with password + mandatory real local TOTP MFA (`aal2`), bound factor verification, 5-minute step-up freshness on sensitive mutations, and server-enforced 15-minute idle / 8-hour absolute session expiry.
  - Three distinct roles (`super_admin`, `verification_officer`, `approval_manager`) with server-side capability enforcement, concurrent revision checks, self-edit denial, last-Super-Admin protection, and immediate Auth + admin session revocation.
  - Expired employee and bootstrap invitation replacement (cancelling expired invitations, deleting never-activated candidates or clearing GoTrue tokens so old links/passwords cannot be reused, handling partial Auth/DB failures, and blocking customer/seller collisions).
  - Controlled sole-Super-Admin operator recovery via local Mailpit (`bootstrap-admin.mjs --recover`), database trigger protection against unapproved password updates on active/revoked/expired-pending accounts, immutable append-only `admin_private.audit_log`, and Legacy Orders isolation (`is_active = false` for all employee rows).
- **What Step 04B.1 does not do yet:** No seller application review queue, verification checks, correction requests, seller approvals, pending-store provisioning, or store activation (deferred to Steps 04B.2–04B.4 and later activation gates).
- **Fresh verification evidence (29 November 2026):**
  - **16/16** `admin-auth-integration.mjs` (on clean initialized throwaway stack, including 8 Edge browser screenshots with 0 WCAG 2.1 A/AA axe violations);
  - **10/10** `admin-auth-owner-recovery.mjs` + `admin-seller-session-isolation.mjs` (sole Super Admin Mailpit recovery, expired-invite replacement, concurrency, customer/seller collision, and simultaneous Seller `5174` / Admin `5175` browser session isolation);
  - SQL permissions & audit immutability (`admin-auth-permissions.sql`) and frozen Legacy Orders isolation (`admin-legacy-orders-isolation.sql`) passed;
  - **9/9** Edge Function & operator CLI unit tests, **148/148** shared contract tests (4 new), **9/9** Admin Panel unit tests + typecheck + lint + build + bundle scan + configured-build fail-closed check;
  - Seller regressions: **42/42** sign-in, **73/73** registration, **112/112** onboarding, **652/652** Seller Portal unit tests (`--maxWorkers=1`) + typecheck + lint + build + 79-file/26-rule scan, and **9/9** local Seller browser journeys (respecting the 60-second SMS OTP resend cooldown);
  - Local `supabase db advisors` (**0 errors, 0 warnings**; 49 info-only notes including 5 new intentional private/RLS-forced admin tables) and `db lint` (**0 issues** in `admin_private` and `public`); clean DB init/`db reset`/idempotent seed re-run (`8/8/3/3/0`) and pre-change backup restore (`17/5/12/3`) verified without modifying the main local DB.
- **Launch blockers remain open:** All Step 02C §8 authentication blockers, OD-08/OD-15-08, OD-10, D14, D16, least-privilege DB owner split for Auth writes, OD-15-02 PostgREST gate, hosted deployment/recovery runbooks, and all 40 pending policy decisions remain open.

## 1. Sign-in, registration and session

> **Progress update, 28 November 2026 (Steps 01B and 02B).** **LOCAL DEVELOPMENT ONLY.** Not deployed, and **not production-ready**.
>
> **What exists locally:**
> - Returning sign-in by mobile OTP (01B).
> - Account creation: mobile OTP sign-up, then a verified business email, then completion (02B).
>
> **How it runs:** a local Supabase stack (`local-dev/seller-auth`), with fixed test codes instead of SMS and Mailpit instead of email.
>
> **Database objects (all local seeds):**
> - Tables `store_staff` and `seller_accounts`.
> - The email-code challenges, protected by HMAC with a key in Vault.
> - RPCs `seller_context()` (with `account`), `seller_registration_start/_complete` and `seller_business_email_verify`.
> - The Edge Function `seller-email-code`.
>
> **Tests:** 42 + 73 integration checks and 6 browser tests passed against the real local stack (see `docs/backend-learning/01B_*` and `02B_*`).
>
> **Decisions that replace parts of this section:**
> - The business email is a verified **contact field, not an Auth login** (D1).
> - A session exists after the phone code, but has no seller power until authorization (D5, replacing "session issued only after … phone and email" below).
>
> **Before any hosted activation:**
> - A registered business and DLT (SMS).
> - Resend (email).
> - CAPTCHA and abuse controls (D7).
> - A cleanup of unconfirmed users.
> - A reviewed migration path for the local seeds.
> - A decision on the phone-session assurance limitation (02B §9).
>
> **Step 02C (28 Nov 2026):** the local network exposure (02B §12) was corrected with Windows Firewall rule `MYOON-LocalSupabase-BlockInbound` (TCP 54320–54329, inbound block).
> - Localhost access was re-verified: 01B 42/42, 02B 73/73, and 6 browser tests.
> - Owner spot check (28 Nov 2026): a phone on the same Wi-Fi could not load the local service. That is one observation, not comprehensive isolation testing.
>
> **Authentication launch blockers, still OPEN** (`docs/backend-learning/02C_LOCAL_NETWORK_SECURITY.md` §8):
> - real SMS delivery and expiry;
> - Resend;
> - raw API account enumeration;
> - CAPTCHA and abuse protection;
> - phone-versus-email session assurance;
> - account recovery and login-identity changes;
> - unconfirmed-account cleanup;
> - hosted deployment and security verification.

| Item | Status |
|---|---|
| **Frontend** | `/sign-in`, `/register` (mobile OTP, then email code, then account completion), session guard (`RequireSession`), sign-out. Fixture personas appear only in fixture builds. |
| **Repository interface** | `SessionRepository` (`getSession`, `signOut`); `RegistrationRepository` (`requestOtp`, `verifyOtp`, `requestEmailCode`, `verifyEmailCode`, `complete`). |
| **Contract** | Session and seller-context schemas in `@myoon/contracts`. |
| **Fixture operations** | Persona sign-in. Synthetic OTP and email codes. These are compiled out of release builds and the bundle scan checks for them. |
| **Unconfigured operations** | Every call. The release sign-in page states that no seller backend is connected. |
| **Required APIs/RPCs** | Supabase Auth phone OTP and email verification. Account-completion endpoint: *not yet named*. |
| **Database** | Auth users, plus a seller profile linked to the auth user. |
| **Authorization** | Session issued only after verified possession of the phone and email. No role claims are trusted from the client. |
| **Validation** | Indian mobile format, email format, code length and expiry. All enforced on the server. |
| **Idempotency** | OTP requests rate-limited per number and per IP. Completion safe to retry. |
| **Concurrency** | One active registration flow per phone. A later OTP request invalidates the earlier one. |
| **Audit** | Sign-in and registration events, without code values. |
| **Privacy** | Codes are never logged. Phone and email are masked in logs. |
| **Open decisions** | OTP provider and sender ID. Account-recovery path. |
| **Integration tests** | Expired and reused codes refused. Rate limits applied. A session cannot be obtained without both verifications. |

## 2. Seller context and store switching

| Item | Status |
|---|---|
| **Frontend** | `/select-store`, the store switcher, `StoreScope` guard. Query keys include `userId` and `storeId`, so data never crosses accounts or stores (45 switch and isolation browser tests). |
| **Repository interface** | `SellerContextRepository.getContext`. |
| **Contract** | `SellerContextSchema`, `SellerMembershipSchema`, `roleHasCapabilityHint` (hint only). |
| **Fixture operations** | Active memberships only; a revoked member disappears immediately. |
| **Unconfigured operations** | `getContext` rejects, so every store route fails closed. |
| **Required APIs/RPCs** | `seller_context` (Proposal 025, proposed). |
| **Database** | `stores`, `store_staff` (role, `is_active`, `joined_at`). |
| **Authorization** | Returns only the caller's active memberships. Store status comes from the live record, never a cache. |
| **Validation** | Store IDs parsed with `StoreIdSchema` at the trust boundary. |
| **Idempotency** | Read only. |
| **Concurrency** | Role or status changes must be visible on the next call. The frontend refetches on store switch. |
| **Audit** | Not required for reads. |
| **Privacy** | No other members' contact details in the context payload. |
| **Open decisions** | None. |
| **Integration tests** | Inactive or foreign membership returns nothing. A suspended store reports `suspended`. |

## 3. Seller onboarding (application, store profile, location, business and tax, bank)

| Item | Status |
|---|---|
| **Frontend** | `/apply` (unchanged in Phase 13) and the seven onboarding screens up to `/onboarding/status`. |
| **Repository interface** | `SellerApplicationRepository` (`get`, `save`, `submit`, `withdraw`); `StoreProfileRepository`; `StoreLocationRepository`; `TaxIdentityRepository` (`get`, `save`, `clear`); `BankDetailsRepository` (`get`, `save`). |
| **Contract** | Seller application, tax identity (GSTIN/PAN checksum) and bank schemas. |
| **Fixture operations** | Synthetic PAN, GSTIN and bank test values. Development panels are compiled out of release builds. |
| **Unconfigured operations** | Every call. Bank details cannot be saved and the page says so. |
| **Required APIs/RPCs** | `seller_application_get`, `seller_application_save`, `seller_application_submit`, `seller_application_withdraw` (Proposal 025). Admin decision `admin_seller_applications_decide` (Proposal 030). Tax and bank verification provider calls: *not yet named*. |
| **Database** | Seller applications with status history. Approval creates the store (`pending`), the owner `store_staff` row and an unverified tax profile in one transaction (S0 §5). |
| **Authorization** | Applicant edits only their own draft. Only an admin decides. |
| **Validation** | GSTIN/PAN format and checksum, IFSC format, address length (≤ 240). All on the server. |
| **Idempotency** | Save and submit carry request IDs. The same payload returns the first answer. |
| **Concurrency** | Saves use revision checks. Submitting freezes the draft. |
| **Audit** | Submission, withdrawal and admin decisions with reasons. |
| **Privacy** | PAN and account numbers stored encrypted and returned masked. Full values are never logged. |
| **Open decisions** | KYC and bank-verification provider. Document upload pipeline (Proposal 028). |
| **Integration tests** | Cross-applicant read refused. Decision is atomic. Masked values only. |

## 4. Overview (dashboard and sales report)

| Item | Status |
|---|---|
| **Frontend** | `/s/:storeId`: KPI strip, order pipeline, sales chart (with a hidden data table), recent orders, low stock. |
| **Repository interface** | `SellerDashboardRepository.getSummary`; `SalesReportRepository.getReport`. |
| **Contract** | `SellerDashboardSummarySchema`. Revenue is omitted (null) for roles without `dashboard.view_revenue`. |
| **Fixture operations** | Derived from the same order records the Orders screens change. |
| **Unconfigured operations** | Both reject. The sales report says sales history isn't available in this build. |
| **Required APIs/RPCs** | `seller_dashboard_summary` (Proposal 029). Sales report: *not yet named*. |
| **Database** | Reads orders, offers and stock. No writes. |
| **Authorization** | Membership required. Revenue only with `dashboard.view_revenue`. Staff receive operational counts only. |
| **Validation** | Date range bounded and in IST. |
| **Idempotency** | Read only. |
| **Concurrency** | Consistent snapshot per call. |
| **Audit** | Not required. |
| **Privacy** | No customer contact details. Recent orders show references only. |
| **Open decisions** | None. |
| **Integration tests** | Staff summary has a null revenue. A foreign store returns not-found. Live store status is used (the fixture summary reads the seeded status; noted as Low in the Phase 13 report). |

## 5. Orders

| Item | Status |
|---|---|
| **Frontend** | Queue (tabs, filters, keyset paging, phone Filters disclosure), detail, confirm, pack, ready for dispatch, cancel with reason, review cancellation requests, acknowledge handover. |
| **Repository interface** | `SellerOrderRepository` (`list`, `get`, `advance`, `cancel`, `reviewCancellation`, `acknowledgeHandover`). |
| **Contract** | `seller-orders` domain and RPC schemas. Seller labels (`Ready for dispatch`) live in `order-labels.ts` without changing contract values. |
| **Fixture operations** | Full lifecycle with stock return on cancel. |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | `seller_orders_list`, `seller_order_details` (Proposal 029). `order_seller_advance_status`, `order_confirm`, `order_pack`, `order_ready_for_delivery` (014), `order_cancel_by_seller`, `order_cancellation_review` (013), `order_acknowledge_handover`, `order_dispatch_create_wave` (018): all written locally and on hold. `order_details` (012) is not used, because it returns recipient contact data. |
| **Database** | Orders, items, status events, cancellation requests, dispatch waves. |
| **Authorization** | `orders.view_and_advance` (staff included). `orders.cancel_and_review` is for owners and managers. Suspended stores finish in-progress orders but cannot cancel. Draft and pending stores have no order access. |
| **Validation** | Only legal transitions. Cancellation reason required. |
| **Idempotency** | Each transition carries a request ID. Repeating it returns the first result. |
| **Concurrency** | Status compare-and-set, so a stale advance is refused with the current state. |
| **Audit** | Every status event records the actor and time. |
| **Privacy** | No customer phone or address in seller payloads. |
| **Open decisions** | PostgREST 16.x before Proposals 011–023 go to hosted, unless the owner approves a revised gate (OD-15-02). Return and refund paths are deferred (section 13). |
| **Integration tests** | Illegal transition refused. A concurrent advance gets a conflict. Staff cancel refused. Foreign store not-found. |

## 6. Products

| Item | Status |
|---|---|
| **Frontend** | List (cards below 1280px, phone Filters disclosure), detail and gallery, editor, submit for review, change requests on MYOON catalog items, unlist and re-list. |
| **Repository interface** | `SellerProductRepository` (`list`, `get`, `listCategories`, `createDraft`, `updateDraft`, `submit`, `createChangeRequest`, `cancelChangeRequest`). |
| **Contract** | `product-management` schemas. |
| **Fixture operations** | Moderation states, change requests, browser-local photo previews (not uploaded). |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | `seller_products_list`, `seller_product_get`, `seller_product_create_draft`, `seller_product_update_draft`, `seller_variant_upsert`, `seller_variant_remove`, `seller_product_submit`, `seller_product_change_request_create`, `seller_product_change_request_cancel` (Proposal 027). `seller_media_register_upload` (028). `seller_categories_list` (catalog entry; reads `public.categories`, whose read path is open). |
| **Database** | Product ownership (store-owned versus MYOON catalog), variants, moderation history, change requests, media objects. |
| **Authorization** | `catalog.manage` for owners and managers. Staff refused. Suspended stores read only. MYOON catalog products are not editable by stores. |
| **Validation** | Name, category, price and SKU rules, plus HSN where required. All on the server. |
| **Idempotency** | Draft and submit carry request IDs, so the same payload cannot apply twice. |
| **Concurrency** | Draft revision checks. Editing pauses during review. |
| **Audit** | Submit, moderation decisions and change requests. |
| **Privacy** | No personal data. Media need malware scanning and access control (Proposal 028). |
| **Open decisions** | Structured attribute fields (shown to sellers as "not available yet"). |
| **Integration tests** | Staff write refused. Catalog-owned edit refused. Revision conflict. Moderation transitions. |

## 7. Inventory and pricing

| Item | Status |
|---|---|
| **Frontend** | Variant list with groups, set and adjust stock with reason, adjustment history, price change with MYOON review notice, listing switch, phone Filters disclosure. |
| **Repository interface** | `SellerInventoryRepository` (`list`, `setStock`, `adjustStock`, `setPrice`, `setActive`, `getAdjustmentHistory`). |
| **Contract** | `inventory` schemas. |
| **Fixture operations** | Ledger entries, price review hold, listing rules. |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | `seller_inventory_list`, `seller_inventory_history_list`, `seller_stock_set`, `seller_stock_adjust`, `seller_offer_set_price`, `seller_offer_set_active` (Proposal 027). |
| **Database** | Offers, stock levels and an append-only adjustment ledger. |
| **Authorization** | `stock.adjust` for owners, managers and staff. `offers.price_and_activation` for owners and managers only. Suspended stores read only. |
| **Validation** | Non-negative stock, reason required for adjustments, price and MRP rules. |
| **Idempotency** | Every write carries a request ID with a payload fingerprint. A reused ID with different content is refused. |
| **Concurrency** | Expected-quantity check on set. Adjustments are atomic deltas. |
| **Audit** | The ledger is the audit trail: actor, reason, before and after. |
| **Privacy** | No personal data. |
| **Open decisions** | Price-review thresholds. |
| **Integration tests** | Staff price change refused. Duplicate request returns the first result. Concurrent adjustments sum correctly. |

## 8. Store settings (profile, location, hours, closures, availability, business and tax)

| Item | Status |
|---|---|
| **Frontend** | Profile, location and contact, weekly hours (overnight and split shifts), closures, delivery availability, business and tax (owners and managers). |
| **Repository interface** | `SellerStoreRepository` (`getStore`, `updateProfile`, `replaceHours`, `setException`, `deleteException`). |
| **Contract** | Store profile, hours and exception schemas; `evaluateStoreOpenState` (IST). |
| **Fixture operations** | Profile and schedule revisions. Phase 13: staff no longer receive the tax summary. |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | `seller_store_get`, `seller_store_profile_update`, `seller_store_hours_replace`, `seller_store_hour_exception_set`, `seller_store_hour_exception_delete` (Proposal 026). |
| **Database** | Store profile with revision; weekly hours and exceptions with schedule revision; tax profile summary (masked). |
| **Authorization** | `store.edit_profile_hours` for owners and managers. Staff read only, with no tax summary. Suspended stores read only. Platform-managed fields (verification, approval) are refused. |
| **Validation** | Hours overlaps (including Sunday to Monday), equal open and close times, address length, contact formats. |
| **Idempotency** | Writes are revision-guarded, so a retry with a stale revision is refused. |
| **Concurrency** | Compare-and-set revisions for the profile and the schedule; `REVISION_MISMATCH` returns the latest data. |
| **Audit** | Profile and schedule changes with the actor. |
| **Privacy** | GSTIN masked in every response. PAN is never returned. |
| **Open decisions** | Delivery and tax change proposals need MYOON approval (`store.propose_delivery_tax`); the approval workflow is not designed. |
| **Integration tests** | Staff write refused. Staff response has no tax profile. Revision conflict. Restricted keys refused. |

## 9. Team

| Item | Status |
|---|---|
| **Frontend** | Members, invitations (filters), roles reference, recent activity, invite, change role, revoke, accept invitation. Retries load the latest team revision (now carried in `data-team-revision`, not in visible copy). |
| **Repository interface** | `SellerTeamRepository` (`getTeam`, `inviteMember`, `revokeInvitation`, `acceptInvitation`, `setMemberRole`, `removeMember`). |
| **Contract** | Team schemas, including `syntheticOneTimeToken` for the fixture-only invite path. |
| **Fixture operations** | Hashed one-time tokens. No email is sent. |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | `seller_staff_list`, `seller_staff_invite`, `seller_staff_invite_revoke`, `seller_staff_accept_invite`, `seller_staff_set_role`, `seller_staff_remove` (Proposal 025). Invitation email delivery: *not yet named*. |
| **Database** | `store_staff`, invitations (token hash, expiry, status), team revision, audit log. |
| **Authorization** | `team.manage` for owners only. Managers have `team.view`. Ownership cannot be delegated. Suspended stores are view only. Acceptance needs a matching signed-in email. Generic errors avoid disclosing which stores exist. |
| **Validation** | Role ∈ {staff, manager}; invitee email format; 7-day expiry. |
| **Idempotency** | Invite and role changes carry request IDs. |
| **Concurrency** | Team revision compare-and-set; a conflict returns the latest revision. |
| **Audit** | Invite sent, revoked and accepted; role changed; access revoked (shown in Recent activity). |
| **Privacy** | Tokens stored hashed and never shown in lists. Fragment tokens are scrubbed from the URL. |
| **Open decisions** | Ownership transfer (unavailable in this release). |
| **Integration tests** | Manager invite refused. Token reuse refused. Email mismatch refused. Revision conflict. |

## 10. Payments and settlements

| Item | Status |
|---|---|
| **Frontend** | Owner-only overview, transactions (phone Filters disclosure), breakdown dialog, settlements, settlement detail, masked payout account. Unknown deductions are shown as "Pending MYOON policy". |
| **Repository interface** | `SellerPaymentsRepository` (`getOverview`, `listTransactions`, `listSettlements`, `getSettlementDetail`). |
| **Contract** | Frontend-local payment types (no shared contract yet). |
| **Fixture operations** | Derived from fixture orders. No money moves. |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | *Not yet named*. S0 §6.2 defers seller payout views. Local Proposals 021 and 022 contain an unapproved 0.10 commission constant and a premature-settlement path (021:926) that must not be used. |
| **Database** | Ledger of collections, deductions, refunds and settlements; payout accounts (masked). |
| **Authorization** | Owners only. A suspended store keeps read-only history. Draft and pending stores have no access. |
| **Validation** | All amounts in paise (integers). Policy-dependent lines stay unknown until decided. |
| **Idempotency** | Settlement batches and payouts must be idempotent per batch ID (server-side). |
| **Concurrency** | Settlement batches are immutable once issued. |
| **Audit** | Every financial event, with source and actor. |
| **Privacy** | Account numbers masked. No customer payment instrument data. |
| **Open decisions** | **13 financial policies, all pending** (see the policy list below). |
| **Integration tests** | Manager and staff refused. Cross-store refused. Arithmetic reconciles to the ledger. |

## 11. Analytics

| Item | Status |
|---|---|
| **Frontend** | KPIs, trend chart with a data table and point inspection, order outcomes, cancellations, product and variant performance, IST date filters. |
| **Repository interface** | `AnalyticsRepository.getReport`. |
| **Contract** | Frontend-local analytics types. |
| **Fixture operations** | Computed from fixture records, with comparison limits and gaps. |
| **Unconfigured operations** | `getReport` rejects. |
| **Required APIs/RPCs** | *Not yet named*. |
| **Database** | Read models over orders and items. |
| **Authorization** | Active owners and managers of approved or suspended stores (`canViewAnalytics`). |
| **Validation** | Date range bounded and in IST. |
| **Idempotency** | Read only. |
| **Concurrency** | Consistent snapshot per report. |
| **Audit** | Not required. |
| **Privacy** | Aggregates only. |
| **Open decisions** | None beyond payments policy for any revenue-net figures. |
| **Integration tests** | Staff refused. Draft store refused. Empty ranges. |

## 12. Help and support

| Item | Status |
|---|---|
| **Frontend** | Help centre and FAQs, ticket list and filters, new ticket by category, ticket detail and reply, read-only resolved and closed tickets. |
| **Repository interface** | `SupportRepository` (`list`, `get`, `create`, `reply`). |
| **Contract** | Frontend-local support types and validation. |
| **Fixture operations** | Simulated tickets; nothing reaches MYOON support. |
| **Unconfigured operations** | Every call. |
| **Required APIs/RPCs** | *Not yet named*. |
| **Database** | Tickets, messages, category and audience, requester. |
| **Authorization** | Owners; managers of approved stores. Payments and Team categories are owner-only on approved stores. Account and ownership tickets are requester-only. Restricted-store (suspended or pending) lifecycle assistance is for eligible owners. Staff get static help only. |
| **Validation** | Category-specific fields, exact store references, length limits, escaped text. |
| **Idempotency** | Create and reply carry request IDs. Identical retries return the first answer. |
| **Concurrency** | Scope re-checked mid-operation (`SUPPORT_SCOPE_CHANGED`). |
| **Audit** | Ticket creation, replies, status changes. |
| **Privacy** | Requester identity is used for checks and excluded from seller payloads. No attachments yet. |
| **Open decisions** | **12 support policies, all pending** (see the policy list below). |
| **Integration tests** | Requester-only visibility. Finance category refused for managers. Suspended finance refused. Scope change mid-request. |

## 13. Returns and refunds (deferred)

| Item | Status |
|---|---|
| **Frontend** | None, by owner decision. Phase 8 is deferred, not cancelled. No routes, repositories, fixtures or SQL exist. |
| **Required APIs/RPCs** | A future proposal (suggested 031). |
| **Open decisions** | **15 returns policies, all pending** (see the policy list below). |

---

## Pending owner policy decisions (40, all still pending)

None of these has been decided or invented in code. Each source document holds the full research and options.

**Returns and refunds: 15** ([Phase 8 §5](MYOON_SELLER_PHASE8_RETURNS_REFUNDS.md))
1. Return window by product category
2. Return eligibility and exclusions
3. Exchange policy
4. Size and fit return handling
5. Return shipping charges
6. Seller versus MYOON responsibility
7. Seller acceptance and rejection authority
8. Quality inspection criteria
9. Refund initiation and completion rules
10. COD refund methods
11. Partial refunds
12. Seller settlement adjustments
13. Returned stock restoration
14. Dispute escalation
15. Fraud and abuse prevention

**Payments and settlements: 13** ([Phase 9 §6](MYOON_SELLER_PHASE9_PAYMENTS_SETTLEMENTS.md))
1. Platform commission model and rate
2. Seller settlement frequency
3. Settlement eligibility
4. Payment-processing charges
5. Delivery-fee allocation
6. COD reconciliation
7. Cancellation-related refund adjustments
8. Seller liability
9. Tax and statutory deductions (GST, TCS, TDS)
10. Minimum settlement amount
11. Payment-provider selection
12. Failed settlement handling
13. Financial dispute resolution

**Help and support: 12** ([Phase 11](MYOON_SELLER_PHASE11_HELP_SUPPORT.md))
1. Official support email and telephone
2. Support operating hours
3. Seller support access
4. Complaint categories
5. Ticket priority and escalation
6. Response and resolution targets
7. Reopening and closure
8. Exceptional product-complaint resolution
9. Financial dispute resolution
10. Evidence attachment requirements
11. Support data retention
12. Customer grievance and escalation process
