# MYOON Seller Portal — Phase 13B: Returning Seller Authentication UI

**Date:** 2026-11-26  
**Workspace:** `C:\Users\Tharun\MYOON` (`seller_portal`)  
**Status:** **Implemented, visually verified & regression-clean — STOPPED awaiting final visual approval before freezing MYOON Seller Portal frontend V2.**

---

## 1. Objective, Approved Authentication Decision & Design Intent

Bring `/sign-in` into full visual cohesion with the approved `/register` seller account-creation screen without modifying `/register` or the 7 onboarding screens, without inventing unapproved backend OTP endpoints or timers, and without leaking synthetic fixture accounts into the seller-facing authentication card or production builds.

- **Approved Authentication Decision (Final Sign-In Refinement):** **Registered mobile number + OTP** is approved as MYOON's returning-seller sign-in design, matching seller registration. The email address verified during onboarding remains for business communication, account notifications, invoices, settlement statements, and store updates. Passwords, Google sign-in, and email-code returning login are excluded from the seller portal frontend design.
- Visually matches `/register` (`RegisterPage.tsx` + `register.css`): `Icy Glaze (#E9EDF8)` canvas, `MYOON | Seller` header with sole `"New to MYOON? Create an account"` link, Chocolate Brown (`#462A20`) headline + Blueberry Purple (`#433B88`) `MYOON` + Turquoise (`#00A8A8`) dot accent, three quiet feature cards (`Order management`, `Inventory control`, `Store performance`), and centered white authentication card (`#FFFFFF`).
- Replaces the legacy dark-purple split-screen `.signin` layout (`pages.css` lines 1–148) and moves all 8 fixture personas into a collapsed `Open fixture preview` disclosure panel (`SignInDevPanel.tsx`) outside `<main>` and outside the authentication card.

---

## 2. Deliverable 1 — Verified Recovery Backups

- **Pre-Phase-13B Baseline Backup:** [docs/recovery/phase13b-pre-auth-ui/README.md](file:///C:/Users/Tharun/MYOON/docs/recovery/phase13b-pre-auth-ui/README.md) (`482` files, `14,906,388` bytes, ZIP SHA-256 `e804845a0da074f536f1bae5da7ccc7dc9c68ba8768e9ba5dc60a2d37253ceb1`, `482 / 482` restore hash verification match).
- **Pre-Final-Refinement Backup:** [docs/recovery/phase13b-final-signin-refinement/README.md](file:///C:/Users/Tharun/MYOON/docs/recovery/phase13b-final-signin-refinement/README.md) (`15` affected files + before PNGs, `1,259,998` bytes, ZIP SHA-256 `5f9f421c4364ee0deaaae235104769d98b0a83ebb37a519df28b035df3bb8b67`, `15 / 15` restore hash verification match).
- **Prior Recovery Archives:** All prior Phase 1–13 archives (`phase12-pre-impeccable-v1`, `phase12b-v2-approved-pilot`, `phase12c-pre-v2-promotion`, `phase13-pre-stabilization`, etc.) remain preserved untouched.

---

## 3. Deliverable 2 — Authentication Contract & Method Audit (§5)

### 3.1 Codebase Findings

| Surface | Verified Implementation | Key Finding for Returning Seller Sign-In |
|---|---|---|
| **`@myoon/contracts`** | No auth/session/OTP schemas or RPCs exist (`packages/contracts/src/` covers domain entities, store/team/order/product/inventory/application contracts, and error mapping). | Returning seller sign-in contracts have not yet been added to `@myoon/contracts`. |
| **`SessionRepository`** ([session-repository.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/domain/session-repository.ts)) | Exposes only `getSession(): Promise<SellerSession \| null>` and `signOut(): Promise<void>`. `SellerSession` holds `userId`, `displayLabel`, `kind: 'fixture' \| 'supabase'`. | Production mode ([not-configured-repositories.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/not-configured-repositories.ts)) always returns `null` and fails closed cleanly. |
| **`RegistrationRepository`** ([registration-repository.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/domain/registration-repository.ts)) | **PROPOSED** onboarding Screen 1 port (`requestOtp`, `verifyOtp` returning `'new_account' \| 'existing_account'`, `requestEmailCode`, `verifyEmailCode`, `complete`). | Explicit docstring: *"NO BACKEND IMPLEMENTS THIS. The sign-in method is still an open owner decision."* In `fixtures/registration.ts`, only numbers ending in `'00'` or `'01'` act as existing sellers; all other numbers initiate new registration. |
| **Team Invitations (Phase 7)** | `SellerTeamRepository.inviteMember` invites Managers & Staff by **email address** (`inviteeEmail`) and links acceptance on `/accept-invite`. | **Important architectural gap**: Onboarding Screen 1 captures mobile + email for store owners, whereas invited Managers/Staff currently receive invitations by email without guaranteed phone binding prior to first sign-in. |
| **Session & Route Guards** | `RequireSession.tsx`, `RootRedirect.tsx`, `StoreScope.tsx`, `session-queries.ts` (`sanitizeReturnTo`, `queryClient.clear()`), `pending-invite-intent.ts` (fragment token scrubbing). | Open-redirect safe (`sanitizeReturnTo` rejects non-root paths, `//`, `/sign-in` loops, and `?token=` / `#token=` secrets); session changes clear all TanStack Query caches. |

### 3.2 Authentication Method Comparison (`Mobile OTP` vs `Email OTP` vs `Password`)

| Criteria | Mobile Number + OTP *(Recommended Future Default)* | Email + OTP *(Current Disabled Form Placeholder)* | Password-Based Authentication |
|---|---|---|---|
| **Consistency with `/register`** | High — matches Onboarding Screen 1 Indian mobile `+91` entry and 6-digit OTP slot pattern. | Moderate — Onboarding Screen 1 already verifies an email address after mobile OTP, making email a secondary factor. | Low — not used in onboarding; introduces forgot-password & complexity flows. |
| **Indian SMB Seller Ergonomics** | Fast at store counters/phones; zero password fatigue. | Good fallback when a desk PC lacks phone access or for Managers/Staff invited by email. | Friction from forgotten passwords; higher credential-stuffing/phishing risk if unguarded. |
| **Invited Staff & Multi-User Gap** | **Needs owner decision**: invited Managers/Staff (invited via email in Phase 7) either link their mobile number during invite acceptance or also support Email OTP fallback. | Works directly with existing Phase 7 `inviteeEmail` records. | Requires password setup on first invite acceptance. |
| **Cost & Abuse Profile** | Per-SMS delivery cost + SMS pumping/toll-fraud risk; demands IP/phone/ASN rate limiting. | Near-zero marginal cost; lower SMS fraud risk; subject to email deliverability/spam delays. | Needs hashing (`Argon2id`/`bcrypt`), leaked-password checks, account lockout, and reset workflows. |
| **Contract Readiness Today** | **No returning-seller sign-in contract approved yet** (`RegistrationRepository` is Screen 1 registration only). | No live `signInWithEmailOtp` repository port or RPC approved yet. | Out of scope — no password or reset screens exist or should be invented without approval. |

> **Decision & Contract Scope Outcome:** **Registered mobile number + OTP** is approved as the returning-seller authentication design. Because live returning-seller OTP requires an approved backend `SignInRepository` contract (separate from `RegistrationRepository`, and ensuring unknown phone numbers on `/sign-in` never auto-create accounts), the frontend presents the mobile-number `+91` sign-in layout cleanly disabled (`Sign-in is unavailable in this preview. No verification code will be sent.`) while specifying the complete future 6-step flow and backend requirements below.

---

## 4. Deliverable 3 — Returning Seller Sign-In Screen (`/sign-in`)

Implemented in [SignInPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/SignInPage.tsx), [SignInDevPanel.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/SignInDevPanel.tsx), [RegisterIcons.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/RegisterIcons.tsx), and [signin.css](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/styles/signin.css):

- **Header:** Left `BrandMark` (`MYOON | Seller`); right sole registration link `"New to MYOON? Create an account"` linking to `/register` (`.reg-header__lead` collapses under `640px` matching `/register` with full 44px tap target).
- **Left Hero:**
  - Headline: **`Welcome back to MYOON.`** (`#462A20` primary text, `#433B88` `MYOON`, `#00A8A8` dot `.`).
  - Supporting copy: `"Manage your store, track orders and grow your business—all in one place."`
  - Feature cards: `Order management` (`clipboardCheck`), `Inventory control` (`package`), `Store performance` (`storePerformance` two-tone 24px `1.7`-stroke icon).
- **Right Authentication Card (`.reg__card.signin-card`):**
  - Storefront icon badge, `h1` `"Sign in to your store"`, `"Welcome back, seller."`, **no** 7-step progress indicator, and **no** duplicate card registration link.
  - Restrained preview status box (`.signin-notice`, Blueberry wash `#ECEAF7`, Lavender `#DCD9F0` border, Blueberry `info` icon, Chocolate Brown `#462A20` text): `"Sign-in is unavailable in this preview. No verification code will be sent."`
  - Session check recovery alert (`.reg-alert`) with `"Try again"` button when `session.getSession()` fails.
  - Disabled fieldset matching `/register` geometry: `"Mobile number"` label, `+91` country prefix, `<input id="signin-mobile" type="tel" inputMode="numeric" pattern="[0-9 ]*" autoComplete="tel-national" placeholder="Enter your mobile number" maxLength={11} />`, and `"Send code"` primary button (`RegisterIcon name="arrowRight"`).
  - Concise card footer: `"Use the mobile number registered with MYOON."`, plus production fail-closed disclosure (`"This build has no seller backend connected."` when `fixtureControls === null`).
- **Separated Fixture Controls (`SignInDevPanel`):**
  - Collapsed `<details>` panel outside `<main>` (`<aside className="reg-dev signin-dev" aria-label="Fixture preview accounts">`) titled **`Open fixture preview`**.
  - Supports `Escape` collapse returning focus to `<summary>`, accessible `tabIndex={0}` scrollable container on desktop (`>=1024px`), static full-flow stacking below `1024px`, all `8` persona buttons preserved, and static dead-code exclusion from release `dist/` guarded by `vite.config.ts` and `scripts/scan-bundle.mjs` rule 31.

---

## 5. Deliverable 4 — Proposed Mobile OTP Contract & Screen 2 (`Verify your mobile number`) Specification (§5, §6, §8)

*This section is a frontend-only design and interface proposal awaiting explicit owner sign-off; no new contract or SMS flow has been activated.*

### 5.1 Approved Future 6-Step Journey & Proposed `SignInRepository`

Future live authentication flow once connected to the backend:
1. Seller enters their registered `+91` 10-digit mobile number on `/sign-in`.
2. Requests OTP (`requestOtp`) — server returns identical challenge shape regardless of registration status (zero pre-OTP enumeration).
3. Enters 6-digit OTP on Screen 2 (`Verify your mobile number`).
4. Backend verifies challenge & account identity without auto-creating a new seller account if unknown (`no_seller_account` -> direct user cleanly to `/register`).
5. Portal resolves `seller_context` (account application status, active memberships, store roles, and store statuses).
6. Routes automatically to the authorized destination (`/s/:storeId`, `/select-store`, `/apply/status`, `/apply`, or `returnTo`).

```ts
export interface SignInOtpChallenge {
  readonly challengeId: string;
  /** Masked phone provided strictly by the server (e.g. "+91 ••••• •0012"). */
  readonly maskedDestination: string;
  /** Cooldown seconds supplied by the backend; never hardcoded client-side. */
  readonly resendAfterSeconds: number;
  /** Challenge validity seconds supplied by the backend; never hardcoded client-side. */
  readonly expiresInSeconds: number;
  readonly delivery: 'sent' | 'simulated';
}

export type SignInVerificationOutcome =
  | { readonly outcome: 'signed_in' }
  | { readonly outcome: 'no_seller_account' };

export interface SignInRepository {
  requestOtp(input: { mobile: string }): Promise<SignInOtpChallenge>;
  verifyOtp(input: { challengeId: string; code: string }): Promise<SignInVerificationOutcome>;
}
```

### 5.2 Screen 2 UI Layout & Behavioral Rules (§6)

1. **Shell & Card**: Identical `.reg` / `.reg__card` shell (`no` 7-step progress bar).
2. **Heading**: **`Verify your mobile number`**.
3. **Destination & Action**: Shows the masked destination number (`maskedDestination` from server, never reconstructing unmasked digits from logs/URLs) and inline `"Change mobile number"` button preserving entered digits when returning to Screen 1.
4. **Code Control**: Single hidden `<input type="text" inputMode="numeric" autoComplete="one-time-code" maxLength={6}>` overlaid on 6 visual boxes (`OtpInput` pattern from `RegisterPage.tsx`) supporting keyboard entry, paste, and OS SMS autofill.
5. **Actions & Feedback**:
   - Primary button: **`Verify and sign in`** (disabled/busy with spinner while request is in flight; `inFlight` double-submit guard).
   - Server-driven `"Resend code in MM:SS"` / `"Resend code"` link driven strictly by `challenge.resendAfterSeconds` (zero invented durations, cooldowns, or max-attempt limits).
   - Fixture preview mode will display: `"Simulated verification preview. No SMS was sent."`
   - Errors map server error codes cleanly: `OTP_INCORRECT`, `OTP_EXPIRED`, `RATE_LIMITED` / `OTP_RESEND_TOO_SOON`, `unreachable`, `not_configured`.

### 5.3 Authentication States Matrix (§8)

| State | Screen 1 Current Implementation | Proposed Screen 2 / Mobile OTP Implementation *(Upon Approval)* |
|---|---|---|
| **Empty input** | Disabled form (no interactive submit). | Inline field alert `"Enter your 10-digit mobile number."` + focus moved to input (`aria-invalid="true"`). |
| **Invalid mobile number / email** | Disabled form. | Rejects non-`/^[6-9][0-9]{9}$/` numbers inline with `role="alert"` and `aria-describedby`. |
| **Request in progress** | `LoadingState` while `sessionQuery.isPending`; buttons disabled when `startFixture.isPending`. | Spinner + button `disabled` + `aria-busy="true"` + synchronous ref lock against duplicate submits. |
| **Incorrect verification code** | Covered in `RegisterPage` today (`OTP_INCORRECT`). | Inline field alert `"That code is not correct. Check it and try again."` + clears digits & re-focuses OTP input. |
| **Expired verification code** | Covered in `RegisterPage` today (`OTP_EXPIRED`). | Alert `"This code has expired. Request a new one."` + unlocks `"Resend code"`. |
| **Network failure** | `sessionQuery.isError` renders `.reg-alert` with `"Try again"`; fixture persona errors surface in `SignInDevPanel`. | `.reg-alert` `"MYOON could not be reached. Check your connection and try again."` preserving form state. |
| **Authentication unavailable** | `"This build has no seller backend connected."` (`createNotConfiguredRepositories()`). | Rejects with `not_configured` and keeps caller safely on `/sign-in`. |
| **Session expired** | `RequireSession` renders `AuthRequiredState` linking to `/sign-in?returnTo=...` (scrubbed). | Same guard behavior preserved. |
| **Unauthorized / No store / Wrong invite account** | `StoreScope` renders `"This store is not available to your account"`; `AcceptInvitePage` shows generic refusal. | Returns generic post-OTP message (`no_seller_account`) without pre-OTP account enumeration. |
| **Rate-limited request** | N/A until backend connected. | Surfaces server-provided wait banner (`RATE_LIMITED`) honoring backend cooldown without exposing account existence. |
| **Password reset screens** | Explicitly omitted. | Omitted — passwords are not an approved MYOON seller authentication method. |

---

## 6. Deliverable 5 — Account-State Routing Review (§7)

Verified across [RootRedirect.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/RootRedirect.tsx), [context-queries.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/stores/context-queries.ts), [StoreScope.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/guards/StoreScope.tsx), [RequireSession.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/guards/RequireSession.tsx), [signin.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/signin.test.tsx), and [e2e/signin.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/signin.spec.ts):

| Account / Store State | Verified Post-Sign-In Destination & Guard Behavior |
|---|---|
| **Approved seller with 1 store** (`approved-owner`) | Redirects to `/s/:storeId` (single active membership `devfx-kalam-craft-house`). |
| **Seller with multiple stores** (`owner-multi`) | Redirects to `/select-store` listing active memberships (`Indigo Loom Studio`, `Kora Threads`, `Sutra Lane`, `Mira Handloom`). |
| **Authorized Store Manager** (`owner-multi` -> `devfx-kora-threads`) | Full workspace at `/s/devfx-kora-threads`; Analytics allowed, Team read-only, Payments strictly denied (`Model B` Owner-only). |
| **Authorized Counter Staff** (`staff-single` -> `devfx-indigo-loom`) | Redirects straight to `/s/devfx-indigo-loom`; revenue figures omitted (`null`), Team/Payments/Analytics denied, Store Settings read-only without tax profile. |
| **Applicant awaiting approval** (`applicant`, plus `applicant-changes`, `applicant-rejected`) | Redirects to `/apply/status` showing read-only application review state / reviewer feedback / rejection reason. |
| **Applicant with saved draft** (`applicant-draft`) | `resolveLanding` sees non-null `application` and routes to `/apply/status` (`Draft` badge + `"Continue application"` link to `/apply`). |
| **Account without an application** (`newcomer`) | Redirects to `/apply` (Store application wizard). |
| **Suspended store** (`owner-multi` -> `devfx-mira-handloom`) | Opens with suspended banner; finishes in-progress orders, read-only Products/Inventory/Store/Team/Payments/Analytics/lifecycle Help, blocks destructive writes & cancellations. |
| **Expired / invalid session or foreign URL** | `RequireSession` renders `AuthRequiredState` -> `/sign-in?returnTo=...`; `sanitizeReturnTo` strips `//`, external hosts, `/sign-in` loops, and `?token=` params; foreign store IDs return `"This store is not available to your account"`. |

---

## 7. Deliverables 6 & 7 — Visual, Responsive & Side-by-Side Comparison Summary

Full screenshot gallery: [docs/screenshots/seller-authentication-final/README.md](file:///C:/Users/Tharun/MYOON/docs/screenshots/seller-authentication-final/README.md)

| Metric / Check | `/register` Baseline | `/sign-in` Redesigned | Result |
|---|---|---|---|
| **Page Background (`1440×900`)** | `rgb(233, 237, 248)` (`#E9EDF8` Icy Glaze) | `rgb(233, 237, 248)` (`#E9EDF8` Icy Glaze) | Identical |
| **Header & Card Alignment (`1440×900`, `1280×800`)** | Measured parity (`headerHeight` delta <= `2px`, `cardX` / `cardWidth` delta <= `2px`) | Exact match (`e2e/signin.spec.ts`) | Verified in Edge |
| **Horizontal Overflow across All 10 Viewports (`1920`–`360`)** | `0px` | `0px` (`1920`, `1440`, `1366`, `1280`, `1200`, `1100`, `1024`, `768`, `390`, `360`) | `0px` at every viewport |
| **`320px` Reflow & `200%` Root Font Size** | Covered | `320×720` overflow `0px`; `1440` @ `200%` overflow `0px` | Verified in Edge |
| **Phone First-Screen Accessibility (`390×844` / `360×800`)** | Card & CTA visible immediately | Card starts at `y = 249.7px`, button bottom `663.8px` (`390×844`) / `683.3px` (`360×800`) | Zero scroll to primary CTA |
| **Release Build (`dist/`) Cleanliness** | No fixture banner/dev codes | `hasFixtureBanner: false`, `hasFixtureDev: false`, `"This build has no seller backend connected."` visible | Verified |

---

## 8. Deliverable 8 — Exact Changed Files & Preserved Boundaries

### Added (`seller_portal` & `docs`)

- [signin.css](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/styles/signin.css)
- [SignInDevPanel.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/SignInDevPanel.tsx)
- [signin.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/signin.test.tsx)
- [signin.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/signin.spec.ts)
- [docs/recovery/phase13b-pre-auth-ui/](file:///C:/Users/Tharun/MYOON/docs/recovery/phase13b-pre-auth-ui/README.md) (`482`-file verified recovery archive)
- [docs/recovery/phase13b-final-signin-refinement/](file:///C:/Users/Tharun/MYOON/docs/recovery/phase13b-final-signin-refinement/README.md) (`15`-file verified pre-refinement archive)
- [docs/screenshots/seller-authentication-final/](file:///C:/Users/Tharun/MYOON/docs/screenshots/seller-authentication-final/README.md) (`20` PNGs incl. before-and-after & `/register` comparisons)
- [docs/MYOON_PHASE13B_SELLER_AUTHENTICATION_UI.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_PHASE13B_SELLER_AUTHENTICATION_UI.md)
- [docs/MYOON-Phase13B-Seller-Authentication-Verification.pdf](file:///C:/Users/Tharun/MYOON/docs/MYOON-Phase13B-Seller-Authentication-Verification.pdf)

### Modified (`seller_portal`)

- **UI & Styles**: [SignInPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/SignInPage.tsx), [RegisterIcons.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/RegisterIcons.tsx), [pages.css](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/styles/pages.css), [scan-bundle.mjs](file:///C:/Users/Tharun/MYOON/seller_portal/scripts/scan-bundle.mjs)
- **Updated Tests (`Open fixture preview` disclosure + refined mobile/header-link assertions; 0 weakened assertions)**: [app.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/app.test.tsx), [register.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/auth/presentation/register.test.tsx), [team.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/team.test.tsx), [helpers.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/helpers.ts), [a11y.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/a11y.spec.ts), [analytics.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/analytics.spec.ts), [inventory-review-fixes.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/inventory-review-fixes.spec.ts), [navigation.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/navigation.spec.ts), [onboarding.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/onboarding.spec.ts), [orders.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/orders.spec.ts), [register.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/register.spec.ts), [screenshots-onboarding.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/screenshots-onboarding.spec.ts), [screenshots-support.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/screenshots-support.spec.ts), [screenshots.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/screenshots.spec.ts), [store-settings-phase6.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/store-settings-phase6.spec.ts), [support.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/support.spec.ts), [team.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/team.spec.ts)

### Untouched Boundaries Verified (`0` Edits)

`packages/contracts/`, `RegisterPage.tsx`, `register.css`, all approved Seller Portal dashboard/onboarding modules, SQL/Supabase, `customer_app/`, `admin_panel/`, `MYOON_RESEARCH/`, dependencies (`package.json`), and previous screenshot/recovery archives.

---

## 9. Deliverable 9 — Complete Verification Results

| Check | Command | Final Verified Result |
|---|---|---|
| **Shared Contracts** | `npm run verify --workspace @myoon/contracts` | **Passed: `111 / 111`** (`10` test files, `0` TS errors) |
| **TypeScript & ESLint** | `npm run typecheck && npm run lint` | **Passed: `0` errors, `0` warnings** |
| **Portal Unit & Integration Suite** | `npm run test --workspace @myoon/seller-portal` | **Passed: `602 / 602`** (`56` test files; `596` baseline + `6` new in `signin.test.tsx`) |
| **Production Build & Secret/Fixture Scan** | `npm run build && npm run scan:bundle` | **Passed: `80` files in `dist/` scanned against `21` rules (`0` violations)** |
| **Fixture Preview Build** | `npm run build:fixtures` | **Passed (`488` modules transformed)** |
| **Store Settings Race Check (`10x`)** | `1..10 \| npx vitest run src/features/store/store.test.tsx` | **Passed: `10 / 10` isolated runs (`16 / 16` tests each)** |
| **Full Playwright E2E Suite (after final edit)** | `npx playwright test --workers=2` (`retries: 0`) | **Passed: `481` passed, `2` intentional skips, `0` failed** (`483` tests across `mobile-360`, `tablet-768`, `desktop-1280`; `0` Axe WCAG 2.1 AA violations on `/sign-in` collapsed & expanded) |

---

## 10. Deliverables 10 & 11 — Backend Authentication Requirements & Remaining Engineering Contracts

*(Core sign-in method decision is now resolved: **Registered mobile number + OTP**; email remains for business communications, invoices, notifications, and settlement statements.)*

### Contract & Integration Items Still Required for Backend Execution

1. **`SignInRepository` & `@myoon/contracts` promotion**: Promote request/verify OTP schemas (`SignInOtpChallenge`, `SignInVerificationOutcome`) once backend RPCs are authored.
2. **Invited Managers & Counter Staff mobile binding**: Phase 7 `SellerTeamRepository.inviteMember` invites staff by `inviteeEmail`. Before live OTP sign-in launches, `/accept-invite` needs a backend-supported mobile-verification step (binding the invited team member's `+91` mobile number to their membership) so Managers and Staff sign in seamlessly via Mobile OTP without weakening email invitation matching.
3. **Unregistered mobile number handling**: Post-OTP `no_seller_account` response on `/sign-in` must show clear guidance + link to `/register` and **must never** silently create a seller account.
4. **Sensitive financial step-up verification**: Require recent OTP re-verification / step-up auth (`max_age`) in future backend APIs before high-risk actions (payout bank account changes, ownership transfer, or high-value settlement exports).
5. **SMS / DLT provider & numeric policy constants**: Backend configuration for SMS provider, DLT sender ID, OTP TTL, resend cooldown seconds, and per-phone / per-IP attempt limits (never hardcoded client-side).
6. **Account recovery**: Verified lost-phone / mobile-number-change workflow requiring Admin approval (`MYOON Ops`) and mandatory audit logging.

### Backend Authentication & Security Requirements (§12)

- **Supabase Auth + `auth.users` separation**: Authenticate via Supabase Auth (`phone` / `email` OTP); resolve seller roles & store memberships exclusively from `store_staff` via `SECURITY DEFINER` RPCs (`seller_context`), never from client-editable `user_metadata`.
- **OTP abuse prevention**: IP, phone, and ASN rate limits; SMS pumping protection; single-use hashed OTP challenges stored server-side with constant-time comparison and invalidation of prior challenges on resend.
- **Anti-enumeration**: `requestOtp` must return an identical HTTP response shape and timing characteristics whether or not a phone number is registered; no client storage (`localStorage`/`sessionStorage`), URL params, or logs may ever contain OTP codes, bearer tokens, or raw phone numbers.
- **Session lifecycle**: HttpOnly secure session cookies or short-lived JWT + rotating refresh tokens, server revocation on sign-out/device reset, and mandatory audit logging with masked destinations (`•••• 0012`) upon every authentication event and failed attempt threshold.

---

**STOP GATE:** Phase 13B Returning Seller Authentication UI is complete and regression-verified. Waiting for final owner visual approval before officially freezing **MYOON Seller Portal frontend V2**.
