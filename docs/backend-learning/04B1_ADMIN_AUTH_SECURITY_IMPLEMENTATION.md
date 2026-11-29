# Step 04B.1 — Admin Authentication and Security Foundation (Local)

**Date:** 29 November 2026  
**Scope:** LOCAL DEVELOPMENT ONLY. Admin authentication, roles, invitations, mandatory TOTP MFA, live session enforcement, controlled recovery, immutable audit logging, and Legacy Orders isolation.  
**Not included (deferred to later stages):** Seller application verification (Step 04B.2), seller approval and pending-store provisioning (Step 04B.3), remaining admin screens (Step 04B.4), store activation, product moderation, payouts, hosted deployment, or real credentials.

| Stage | Scope | Status |
| --- | --- | --- |
| **04B.1** | **Admin authentication and security foundation** | **Complete locally — ready for owner approval** |
| 04B.2 | Seller application verification | Awaiting owner approval |
| 04B.3 | Seller approval and pending-store provisioning | Future stage |
| 04B.4 | Remaining screens and final integration testing | Future stage |

---

## Plain-Language Overview (For Backend Learning)

- **What are we doing?**  
  We built a separate MYOON Admin Panel website (`http://localhost:5175`) where only invited MYOON employees can sign in using a dedicated work email (`@myoon-admin.test`), a password, and a 6-digit authenticator app code (TOTP MFA). Super Admins can invite employees, change roles, revoke access, start controlled account recovery, and inspect a tamper-proof audit log.
- **Why are we doing it?**  
  Before any employee can review or approve seller applications in Step 04B.2+, MYOON needs a rock-solid security foundation: proving *who* an employee is, enforcing *what* each role is allowed to do on the server (never trusting the browser), cutting off access immediately on offboarding, and keeping an uneditable record of every administrative action.
- **What problem does it prevent?**  
  It prevents customers or sellers from escalating into admin access, prevents a stolen password or old browser token from opening the Admin Panel without a live authenticator check, prevents expired invitations from permanently locking out new hires or letting old email links be reused, prevents MYOON from accidentally losing its last active Super Admin, and prevents the new employee roles from accidentally gaining access to legacy Orders admin endpoints.
- **What are we avoiding?**  
  We are keeping this strictly local (zero changes to hosted Supabase, zero deployments, zero real SMS/email/credentials), avoiding any changes to existing customer or seller features, avoiding weakening the 60-second seller SMS OTP resend cooldown, avoiding adding new npm dependencies, and avoiding jumping ahead into Step 04B.2 (seller review/approval/store creation).
- **How did we test it?**  
  We tested every rule end-to-end against real local Supabase Auth (GoTrue), PostgreSQL, Edge Functions, local Mailpit, and Microsoft Edge browsers with automated accessibility scans (`axe-core`), SQL privilege/trigger tests, a frozen Legacy Orders bundle check in a scratch database, clean database rebuild tests in an isolated throwaway project, and full Seller Portal regressions.

---

## 1. What the Previous AI Completed (Verified Against Workspace & Database)

Before resuming, we independently verified the previous agent's work against the live files, recovery backup, firewall rules, and database:

- **Pre-change recovery backup (`docs/recovery/step04b1-pre-admin-auth/`):** Verified `MANIFEST.sha256` (64/64 entries — 63 source copies plus custom-format PostgreSQL dump `local-db-pre-admin-auth.dump` — 0 SHA-256 mismatches) and independently restored the dump into an isolated scratch database (`scratch_restore_verify`, dropped afterward) with exact matching counts: **17** Auth users, **5** seller applications, **12** application events, and **3** store memberships.
- **Local network protection:** Confirmed Windows Firewall rule `MYOON-LocalSupabase-BlockInbound` (`Enabled = True`, `Inbound`, `Block`, TCP `54320–54329`) remains active.
- **Separate Admin Panel application (`admin_panel/`):** Built on the workspace's pinned React, TypeScript, Vite, React Router, TanStack Query, and Zod toolchain on dedicated origin `http://localhost:5175`, with zero `localStorage`/`sessionStorage`/cookie token persistence, tab-blur screen cover and revalidation, fail-closed release builds (`dist/` excludes local Auth config), and `scan-bundle.mjs`.
- **Database schema & guarded RPCs (`local-dev/seller-auth/supabase/seller/030_admin_auth.sql`):** Extended compatible `public.admin_users` (keeping legacy `is_active = false` via `admin_users_membership_check`), isolated `admin_private` tables (`sessions`, `invitations`, `recoveries`, `audit_log`) with forced/enabled RLS and no API grants, append-only audit triggers (`UPDATE`/`DELETE`/`TRUNCATE` blocked even for `service_role` and table owners), live `aal2` + bound TOTP factor + 5-minute step-up freshness checks, 15-minute idle and 8-hour absolute server-enforced session limits, concurrent revision locking (`lock_employees()`), self-modification denial, last-Super-Admin protection, and initial `reserve_owner_recovery` / `actor_role` audit stamping.
- **Narrow Edge Function & operator CLI:** Implemented `admin-employee` Edge Function (validating origin, JWT, live Super Admin capability, and fresh MFA before using service-role Auth invite delivery) and `scripts/bootstrap-admin.mjs` (local-only Docker/Mailpit/TOTP preflight for initial bootstrap and `--recover`).
- **Shared contracts (`packages/contracts/src/domain/admin.ts`):** Added Zod schemas for `adminRole`, `adminEmployeeStatus`, `adminCapability`, `adminContext`, `adminEmployee`, `adminEmployees`, `adminAuditEvent`, and `adminAuditLog`.

---

## 2. What Was Completed in This Resumed Session

1. **Created a verified mid-handover checkpoint (`docs/recovery/step04b1-mid-handover-checkpoint/`):** Saved 69 Step 04B.1 source files and a fresh PostgreSQL archive (`local-db-mid-04b1.dump`) with a verified 70-entry `MANIFEST.sha256` (0 mismatches) before making any edits.
2. **Investigated and fixed all expired-invitation and password-reset edge cases using TDD (Red → Green):**
   - Added failing SQL and live-Mailpit regression tests first, confirmed they failed on the unedited database, then implemented minimal surgical fixes in `030_admin_auth.sql` and `admin_panel/src/EmployeePages.tsx`.
3. **Completed sole-Super-Admin Mailpit recovery verification (`admin-auth-owner-recovery.mjs`):** Exercised unauthorized recovery refusals, real Mailpit `--recover` delivery, immediate killing of a live pre-recovery `aal2` session and old password, mandatory new TOTP enrollment/verification, audit trail verification (`owner_recovery_started` + `employee_recovered` with `actorRole = 'super_admin'`), protection against unapproved direct `/auth/v1/recover` password changes on active employees, and `MFA_FRESH_REQUIRED` denial after token refresh.
4. **Expanded automated test coverage without adding any dependencies:**
   - Shared admin contract unit tests (`packages/contracts/test/admin.test.ts`).
   - Admin Panel API, error, and label unit tests (`admin_panel/src/api.test.ts`).
   - Dual-origin browser session isolation test (`local-dev/seller-auth/tests/admin-seller-session-isolation.mjs`) opening Seller Portal (`localhost:5174`) and Admin Panel (`localhost:5175`) simultaneously in the same browser context.
5. **Ran the complete Step 04B.1 verification matrix:** Every admin, database, Legacy Orders, clean-init, build/bundle-scan, accessibility, and seller regression check passed with fresh evidence, respecting the 60-second seller SMS OTP cooldown.

---

## 3. Defects Discovered and Fixed

| # | Defect found | Root cause | Fix applied | How it was verified |
| --- | --- | --- | --- | --- |
| 1 | **Expired regular employee invitations permanently blocked replacement** | `admin_private.reserve_invite` called `invitation_is_pending()`, which returned `false` when `expires_at <= now()`, raising `INVITE_CONFLICT` (`409 email_unavailable`) forever for that work email. | Added `admin_private.retire_expired_invite()` and updated `reserve_invite` so an expired, unconsumed, non-revoked invitation (matching `invite_candidate` provenance) is cleanly cancelled, its never-activated `auth.users` candidate and `pending` row are removed, `employee_invite_expired` is audited, and a fresh replacement invitation with a new `operation_id` and `delivery_nonce` is issued. | SQL permissions test + live Mailpit tests for both unclicked and partially-accepted (password-set-before-TOTP) expired invitations (`admin-auth-owner-recovery.mjs` & `admin-auth-integration.mjs`). |
| 2 | **Expired initial bootstrap invitation permanently blocked same-email replacement** | `admin_private.reserve_bootstrap` only retired expired invitations for a *different* email (`i.email <> v_email`) and rejected re-inviting the *same* intended Super Admin email after expiry. | Updated `reserve_bootstrap` to allow open unconsumed same-email bootstrap reservations to flow through `retire_expired_invite(..., p_same_email => true)` and receive a brand-new invitation while still blocking replay of the old `operation_id` or any consumed/retired email. | SQL permissions test (`admin-auth-permissions.sql`) confirming old `operation_id` fails and replacement succeeds cleanly. |
| 3 | **Replaced different-email bootstrap left GoTrue confirmation tokens un-cleared** | When switching to a different initial bootstrap email after expiry, `reserve_bootstrap` marked `admin_users` `'revoked'` and invalidated `auth.sessions`, but left `confirmation_token`, `encrypted_password`, `one_time_tokens`, and `mfa_factors` on the old `auth.users` row (and did not cover unbound partial failures). | `retire_expired_invite(..., p_same_email => false)` now clears `confirmation_token`, `encrypted_password`, recovery/reauth tokens, `auth.one_time_tokens`, `auth.mfa_factors`, and `auth.sessions` on the old dedicated user (bound or unbound). | SQL permissions test (`admin-auth-permissions.sql`) asserting `confirmation_token = ''`, `employee_status = 'revoked'`, and 0 surviving sessions. |
| 4 | **Unapproved direct password resets could overwrite active/revoked/expired-pending employee passwords** | `admin_private.record_recovery_password()` returned `null` whenever `employee_status <> 'recovery_pending'`, so a public `/auth/v1/recover` email link could overwrite an active employee's password (even though bound TOTP still blocked login) or let an expired pending invite save a password. | Hardened `record_recovery_password()` to enforce `42501 ACCESS_DENIED` on any non-empty `encrypted_password` update for `public.admin_users` employee accounts unless either (a) `employee_status = 'pending'` with an unexpired, uncancelled, unconsumed invitation, or (b) `employee_status = 'recovery_pending'` with an active authorized recovery session. | SQL permissions test (`admin-auth-permissions.sql`) + real GoTrue `POST /auth/v1/recover` → `verifyOtp` → `updateUser` refusal check (`admin-auth-owner-recovery.mjs`). |
| 5 | **Super Admin count check mismatch in `reserve_owner_recovery`** | `reserve_owner_recovery` checked `e.employee_status = 'active'` without `and admin_private.is_dedicated_identity(e.user_id, e.employee_email, true)`, unlike `require_another_super_admin`. | Added `and admin_private.is_dedicated_identity(e.user_id, e.employee_email, true)` so peer recovery and sole-Super-Admin operator recovery are exact complements. | SQL permissions test (`admin-auth-permissions.sql`) verifying 2 active dedicated Super Admins block owner recovery while a single valid Super Admin succeeds. |
| 6 | **Audit Log UI labels did not match actual SQL event names** | `admin_panel/src/EmployeePages.tsx` `auditAction()` mapped outdated names (`employee_bootstrapped`, `employee_invited`, `employee_recovery_completed`) instead of the actual event names written by `030_admin_auth.sql`. | Updated `auditAction()` with clear labels for all 13 event actions (`bootstrap_reserved`, `bootstrap_invite_expired`, `employee_invite_reserved`, `employee_invite_expired`, `employee_invite_bound`, `employee_activated`, `employee_role_changed`, `employee_revoked`, `employee_recovery_started`, `owner_recovery_started`, `employee_recovered`, `session_started`, `session_ended`). | Visually verified in refreshed `docs/backend-learning/img/04b1/07-audit-history.png` and during dual-origin browser test (`Sole Super Admin recovery started` / `Expired employee invite replaced`). |

---

## 4. Actual Fresh Test Results (29 November 2026)

All checks below were executed fresh after the final edits on 29 November 2026:

| # | Test Suite / Check | Result | Notes |
| --- | --- | --- | --- |
| 1 | Admin integration suite (`admin-auth-integration.mjs`, real local Auth + Mailpit + Edge Function + Edge browser screenshots/axe on clean stack) | **16/16 passed** (0 failed, 0 skipped) | Covers anonymous refusal, initial bootstrap, password + TOTP MFA, legacy flag absence, customer/seller denial, single-use Mailpit tokens, expired invitation refusal + replacement, independent role capabilities, stale refreshed MFA denial, 15m idle / 8h absolute expiry, self-edit & second-bootstrap denial, concurrent role-change race, 8 browser screens + WCAG 2.1 A/AA axe checks, controlled recovery, audit immutability, revocation & sign-out. [Recorded JSON](../../local-dev/seller-auth/tests/admin-auth-results.json) |
| 2 | Sole Super Admin recovery, expired invitations, concurrency & dual-origin browser session isolation (`admin-auth-owner-recovery.mjs` + `admin-seller-session-isolation.mjs`) | **10/10 passed** (0 failed, 0 skipped) | Covers unauthorized `--recover` refusal, real Mailpit sole-Super-Admin recovery + new TOTP + audit, direct `/auth/v1/recover` password-reset refusal, live pre-recovery session & password revocation, `MFA_FRESH_REQUIRED`, unclicked & password-set expired employee invite replacement, unbound partial-failure retry (pending & expired), concurrent invite race, customer/seller collision, and simultaneous Seller (`5174`) + Admin (`5175`) tabs in one Edge browser context. |
| 3 | SQL permissions, ACLs, audit immutability & invite/recovery invariants (`admin-auth-permissions.sql`) | **Passed** (0 errors, rolled back cleanly) | Verified TDD Red → Green cycle. |
| 4 | Legacy Orders isolation (`admin-legacy-orders-isolation.sql` on scratch DB with frozen `orders_stage3_v1.sql` + `030_admin_auth.sql`) | **Passed** (0 errors; scratch DB dropped) | All three new roles (`super_admin`, `verification_officer`, `approval_manager`) denied `orders_private.is_admin()`, `admin_list_dispatch_escalations`, and `admin_list_notification_failures`; legacy control retained access. |
| 5 | Edge Function & operator CLI unit tests (`handler.test.mjs`, `bootstrap-admin.test.mjs`) | **9/9 passed** (0 failed, 0 skipped) | Origin/input restrictions, pre-service authorization, conflict mapping, nonce binding, retry reconciliation, and fail-closed `DOCKER_HOST` guard. |
| 6 | Shared contracts (`npm run verify --workspace @myoon/contracts`) | **148/148 passed** (14 files, 4 new admin contract tests; typecheck passed) | Zero regressions across all seller/admin schemas. |
| 7 | Admin Panel verify (`npm run verify --workspace @myoon/admin-panel` + configured build guard) | **Passed**: typecheck, lint (0 warnings), **9/9** unit tests (`guard.test.ts` 3 + `api.test.ts` 6), production Vite build, bundle scan (3 text assets) | Configured build (`vite build --mode local-supabase`) failed closed with exit code 1 as intended. |
| 8 | Seller authentication integration (`auth-integration.mjs`) | **42/42 passed** (0 failed, 0 skipped) | Includes customer email/password and phone sign-up compatibility. |
| 9 | Seller registration integration (`registration-integration.mjs`) | **73/73 passed** (0 failed, 0 skipped) | Includes Mailpit business-email HMAC challenge and rate limits. |
| 10 | Seller onboarding integration (`onboarding-integration.mjs`) | **112/112 passed** (0 failed, 0 skipped) | Includes GST/non-GST paths, PAN encryption, snapshots, and 03D guards. |
| 11 | Seller Portal verification (`typecheck`, `lint`, `vitest run --maxWorkers=1 --testTimeout=15000`, `build`, `scan:bundle`) | **Passed**: typecheck, lint (0 warnings), **652/652** unit tests (61 files), release build, bundle scan (79 files / 26 rules) | *Note:* Under default multi-worker Vitest parallelism alongside active host desktop apps, 40–60 jsdom tests hit 1000ms `findByRole` CPU timeouts; running with `--maxWorkers=1` (zero code changes to `seller_portal`) passed all 652/652 cleanly. |
| 12 | Seller Portal real-browser local E2E (`test:e2e:local`, Edge + axe on every screen) | **9/9 passed** (3 onboarding + 3 registration + 3 sign-in; 0 skipped) | *Note:* `local-signin.spec.ts` hit the production-intended 60-second SMS OTP resend cooldown on `+91 90000 00101` immediately after the last registration test used that same number; after waiting 65 seconds without weakening the cooldown, `local-signin.spec.ts` passed 3/3 in 11.0s. |
| 13 | Database security advisors & SQL lint (`supabase db advisors`, `db advisors --level info`, `db lint`) | **0 errors, 0 warnings** (`db advisors`); **0 issues** in `admin_private` and `public` (`db lint`) | `--level info` reported 49 info-only notes: 18 intentional private/RLS-forced `rls_enabled_no_policy` tables (13 prior + 5 new admin tables), 14 carried-over `unindexed_foreign_keys`, and 17 `unused_index`. |
| 14 | Clean database initialization, `db reset`, idempotent seed re-run & recovery restore | **Passed** | Isolated throwaway project (`myoon-04b1-clean-init`, deleted after) initialized cleanly, reset cleanly, and re-ran all ordered seeds (`001`–`910`) cleanly with exact counts (**8** users, **8** identities, **3** seller accounts, **3** store memberships, **0** employees). Main local DB restarted intact with identical pre/post counts (`30` users, `5` apps, `12` events, `3` staff, `9` admins, `82` audit rows). Pre-change dump restored cleanly into scratch DB (`17` users, `5` apps, `12` events, `3` memberships). |

---

## 5. Modified and Newly Created Files

### Pre-existing files modified (unchanged customer/seller app features)
- `package.json` & `package-lock.json` — registered `admin_panel` workspace (no extra dependencies added during this resumed session).
- `packages/contracts/src/index.ts` — exported `./domain/admin`.
- `local-dev/seller-auth/supabase/config.toml` — enabled local TOTP, added exact `http://localhost:5175/accept-invite` and `/recover-account` redirect URLs and local email templates, registered `[functions.admin-employee]` with `verify_jwt = true`.
- `local-dev/seller-auth/scripts/guard.mjs` — enforced local-only rules for `admin-employee` and exact redirect allow-list.
- `docs/MYOON_SELLER_BACKEND_READINESS_REGISTER.md` — recorded Step 04B.1 local status while keeping all launch blockers open.
- `local-dev/seller-auth/tests/results.json`, `registration-results.json`, `onboarding-results.json` — updated by fresh seller regression runs.

### Newly created Step 04B.1 files
- **Admin Panel app (`admin_panel/`):** `package.json`, `index.html`, `vite.config.ts`, `eslint.config.js`, `tsconfig.app.json`, `tsconfig.node.json`, `.env.example`, `.env.local-supabase.local`, `.gitignore`, `public/myoon-mark.png`, `scripts/scan-bundle.mjs`, `src/main.tsx`, `src/App.tsx`, `src/AuthScreens.tsx`, `src/EmployeePages.tsx`, `src/api.ts`, `src/api.test.ts`, `src/errors.ts`, `src/forms.ts`, `src/guard.ts`, `src/guard.test.ts`, `src/labels.ts`, `src/styles.css`, `src/vite-env.d.ts`.
- **Shared contracts:** `packages/contracts/src/domain/admin.ts`, `packages/contracts/test/admin.test.ts`.
- **Local Supabase backend & operator tooling (`local-dev/seller-auth/`):**
  - `supabase/seller/030_admin_auth.sql`
  - `supabase/functions/admin-employee/index.ts`, `handler.ts`, `auth.ts`, `handler.test.mjs`
  - `supabase/templates/admin-invite.html`, `admin-recovery.html`
  - `scripts/bootstrap-admin.mjs`, `bootstrap-admin.test.mjs`
- **Tests & evidence (`local-dev/seller-auth/tests/`):** `admin-auth-support.mjs`, `admin-auth-integration.mjs`, `admin-auth-owner-recovery.mjs`, `admin-auth-browser.mjs`, `admin-seller-session-isolation.mjs`, `admin-auth-permissions.sql`, `admin-legacy-orders-isolation.sql`, `admin-auth-results.json`.
- **Documentation & screenshots:** `docs/backend-learning/04B1_ADMIN_AUTH_SECURITY_IMPLEMENTATION.md`, `docs/backend-learning/img/04b1/01-sign-in.png` through `08-account-recovery.png`.
- **Recovery backups:** `docs/recovery/step04b1-pre-admin-auth/` (64/64 verified) and `docs/recovery/step04b1-mid-handover-checkpoint/` (70/70 verified).

---

## 6. Screenshots of the Working Admin Panel

All screenshots were freshly captured from the real local Admin Panel (`http://localhost:5175`) using synthetic `@myoon-admin.test` accounts, with zero WCAG 2.1 A/AA `axe-core` violations and masked authenticator QR/secret credentials:

| Access & MFA Screens | Workspace & Recovery Screens |
| --- | --- |
| [01-sign-in.png](img/04b1/01-sign-in.png) — Employee sign-in | [05-dashboard.png](img/04b1/05-dashboard.png) — Admin overview (future modules disabled) |
| [02-accept-invitation.png](img/04b1/02-accept-invitation.png) — Accept invitation (URL token scrubbed) | [06-employees.png](img/04b1/06-employees.png) — Employee directory & role actions |
| [03-mfa-setup.png](img/04b1/03-mfa-setup.png) — Set up authenticator (QR & setup key masked) | [07-audit-history.png](img/04b1/07-audit-history.png) — Read-only Audit log with human-readable labels |
| [04-mfa-verification.png](img/04b1/04-mfa-verification.png) — 6-digit TOTP verification | [08-account-recovery.png](img/04b1/08-account-recovery.png) — Controlled account recovery |

---

## 7. Security Verification Evidence

- **Invite-only dedicated employee identity:** Public customer signup and seller phone OTP accounts cannot self-promote or be promoted via invitation collision (`409 email_unavailable`). Every employee account must originate from an authorized invitation with a server-only `delivery_nonce`, email-only identity, and no phone/seller/store links.
- **Mandatory real local TOTP MFA & fresh step-up:** `aal1` sessions cannot call `admin_session_start` or any protected RPC. Sensitive mutations (`invite`, `set_role`, `revoke`, `recover`) verify Auth-recorded `mfa_amr_claims` TOTP age <= 5 minutes; refreshing a JWT does **not** reset MFA freshness (`MFA_FRESH_REQUIRED`).
- **Live session checks & expiry:** Every protected call checks live `auth.sessions`, bound `employee_factor_id`, `employee_auth_after`, active `employee_status`, and server-enforced 15-minute idle / 8-hour absolute expiry. Ended/expired session IDs cannot restart.
- **Revocation, role changes & last-Super-Admin protection:** Role changes and revocations serialize under `pg_advisory_xact_lock`, require an expected revision, forbid self-edits, protect the last active Super Admin, and immediately delete live Auth and admin sessions.
- **Controlled sole-Super-Admin recovery:** Restricted to local `postgres` via `bootstrap-admin.mjs --recover` when no other active dedicated Super Admin exists; immediately kills prior sessions, passwords, and MFA factors; forces new password + new TOTP; audits `owner_recovery_started` and `employee_recovered`; unapproved direct `/auth/v1/recover` password changes on active/revoked/expired-pending accounts are blocked at the database trigger layer.
- **Immutable audit log:** `admin_private.audit_log` is outside the Data API (`REVOKE ALL` from `anon`, `authenticated`, `service_role`) with triggers blocking `UPDATE`, `DELETE`, and `TRUNCATE` even for privileged roles; retained UUIDs survive Auth user cleanup.
- **Legacy Orders isolation:** `admin_users_membership_check` forces `is_active = false` for all employee rows; all three new roles are denied `orders_private.is_admin()` and Orders dispatch/notification admin RPCs.
- **Browser & bundle isolation:** Admin Panel runs on `http://localhost:5175` with `persistSession: false`, `credentials: 'omit'`, zero `localStorage`/`sessionStorage`/cookies, simultaneous dual-origin isolation from Seller Portal (`localhost:5174`), fail-closed production build, and clean bundle scan (zero privileged keys or local endpoints).

---

## 8. Remaining Limitations & Open Production Launch Blockers

All previously tracked launch blockers remain **OPEN** (none are resolved by local Step 04B.1):

1. **Least-privilege Auth write split (production hardening):** Locally, privileged `SECURITY DEFINER` helpers in `030_admin_auth.sql` run as the `postgres` owner to inspect/invalidate `auth.*` rows. Production requires a reviewed least-privilege owner/service boundary.
2. **Real employee email delivery & operational recovery runbook:** Local testing uses Mailpit and `@myoon-admin.test` synthetic addresses. Production requires company-controlled email delivery, verified identity-check procedures for sole-Super-Admin recovery, and monitoring/alerting.
3. **Open authentication launch blockers (Step 02C §8):** Real SMS delivery/DLT, Resend email delivery, raw API account enumeration, CAPTCHA/abuse protection, phone-vs-email session assurance, seller account recovery, unconfirmed-account cleanup, hosted deployment verification, and multi-device LAN confirmation.
4. **Carried-over governance & product gates:** Role bundle sign-off (`OD-08`, `OD-15-08`), real seller agreement and fees (`OD-10`), CA tax/GST confirmation (`D16`), legal PAN/snapshot retention (`D14`), photos (`D6`), payouts (`D7`/`OD-05`), KYC provider (`D10`/`OD-07`), retiring `/apply` (`D15`), four seller FK indexes, PostgREST 16.x owner gate (`OD-15-02`), Orders/COD/Cron/FCM/Cashfree activation gates, and all 40 pending policy decisions.
5. **Deferred Admin Panel modules:** Seller application verification (**Step 04B.2**), approval & pending-store provisioning (**Step 04B.3**), remaining screens & final integration (**Step 04B.4**), and store activation.

---

## 9. Readiness for Owner Approval

**Yes — Step 04B.1 is complete locally, fully verified, and ready for owner approval before starting Step 04B.2.**

### Local operator commands (for reference)
```powershell
# Start Admin Panel dev server (requires local seller-auth stack running)
npm run dev:local --workspace @myoon/admin-panel

# Bootstrap the first synthetic Super Admin on an empty employee directory
node local-dev/seller-auth/scripts/bootstrap-admin.mjs owner@myoon-admin.test

# Controlled recovery for the sole active synthetic Super Admin (after out-of-band identity check)
node local-dev/seller-auth/scripts/bootstrap-admin.mjs --recover owner@myoon-admin.test "Verified synthetic owner identity"
```
