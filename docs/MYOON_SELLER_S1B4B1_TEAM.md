# MYOON Seller Portal — Stage S1B-4B-1: Team Management Report

> **Phase 7 UI & Final Polish Update (2026-11-24 / 2026-11-25):** Team Management UI, role/permissions matrix, management dialogs, invitation terminology polish (`Invitations`, `Expires / resolved`), approved-store scope clarification, and open security-policy decision are documented in [MYOON_SELLER_PHASE7_TEAM_MANAGEMENT.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_PHASE7_TEAM_MANAGEMENT.md). Underlying Proposal 025 contracts, security/concurrency controls, and fixture isolation guarantees below remain preserved.

**Date:** 2026-11-13  
**Scope:** S1B-4A Playwright baseline reconciliation + Stage S1B-4B-1 Team Management frontend (`/s/:storeId/team` and synthetic `/accept-invite`) backed by shared `@myoon/contracts` schemas and synthetic in-memory fixtures.  
**Constraints respected:** Frontend fixtures only; zero hosted Supabase changes, zero SQL edits or deployments, zero modifications to `customer_app`, `C:\Users\Tharun\customer_app`, or Git history; all synthetic emails use `.invalid`.

---

## 1. S1B-4A Playwright Test Count Reconciliation

During Stage S1B-4A close-out, the pre-remediation non-screenshot Playwright baseline cited in `MYOON_SELLER_S1B4A_INDEPENDENT_REVIEW.md` (**153** tests across 7 non-screenshot spec files × 3 viewports: `mobile-360`, `tablet-768`, `desktop-1280`) was reconciled against the post-remediation run (**171** tests):

- **Zero regression tests were removed or skipped.** All 153 baseline tests remained active and passing.
- `e2e/store.spec.ts` expanded from **12** tests (4 × 3 viewports) to **21** tests (7 × 3 viewports), adding deterministic Asia/Kolkata live status, `18:00–02:00` overnight schedules, split shifts, Sunday-to-Monday transitions, special holiday closures, manager permissions, and dashboard sync coverage (+9 tests → **162** non-screenshot tests).
- Including `e2e/screenshots-store.spec.ts` (**9** tests = 3 × 3 viewports) brought the S1B-4A verification run to **171** tests (compared with 186 when running all pre-remediation screenshot specs alongside the 153 non-screenshot baseline).

### Exact Playwright Spec Breakdown (S1B-4B-1 Final Verification — `180 passed`)

| Spec File | Type | Tests per Viewport | Viewports | Total | Change vs S1B-4A Post-Remediation |
|---|---|---:|---:|---:|---|
| `e2e/a11y.spec.ts` | Non-screenshot (Axe WCAG 2.1 AA) | 9 | 3 | **27** | +3 (`S1B-4B-1 team management` across 3 viewports) |
| `e2e/inventory-review-fixes.spec.ts` | Non-screenshot | 9 | 3 | **27** | Unchanged |
| `e2e/inventory.spec.ts` | Non-screenshot | 7 | 3 | **21** | Unchanged |
| `e2e/navigation.spec.ts` | Non-screenshot | 7 | 3 | **21** | Unchanged |
| `e2e/orders.spec.ts` | Non-screenshot | 10 | 3 | **30** | Unchanged |
| `e2e/products.spec.ts` | Non-screenshot | 6 | 3 | **18** | Unchanged |
| `e2e/store.spec.ts` | Non-screenshot | 7 | 3 | **21** | Unchanged |
| `e2e/team.spec.ts` | Non-screenshot | 3 | 3 | **9** | New in S1B-4B-1 (+9) |
| **Non-screenshot subtotal** | | **58** | **3** | **174** | **162 → 174 (+12)** |
| `e2e/screenshots-team.spec.ts` | S1B-4B-1 screenshots | 2 | 3 | **6** | Replaces `screenshots-store.spec.ts` in stage run |
| **Stage S1B-4B-1 Total** | | **60** | **3** | **180** | **180 passed, 0 failed, 0 skipped** |

---

## 2. Design Summary

Created prior to implementation in [MYOON_SELLER_S1B4B1_TEAM_DESIGN.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_S1B4B1_TEAM_DESIGN.md), mapping:
- Local Proposal 011 `public.store_staff` definitions (`customer_app/supabase/proposals/011_orders_foundation.sql`) and S0 Architecture Research (`Proposal 025`, Threat T11).
- Role vs store-state authorization split (`team.view` vs `team.manage`).
- Security invariants, hashed single-use expiring tokens, CAS concurrency, and idempotency requirements.

---

## 3. Team Management Implementation Summary

### Routes & Code Splitting
- `/s/:storeId/team`: lazily loaded `TeamPage` (`seller_portal/src/features/team/presentation/TeamPage.tsx`, registered in `seller_portal/src/app/lazy-routes.tsx` & `routes.tsx`).
- `/accept-invite`: lazily loaded synthetic `AcceptInvitePage` (`seller_portal/src/features/team/presentation/AcceptInvitePage.tsx`) supporting URL fragment parameters (`/accept-invite#storeId=...&token=...`), immediate URL scrubbing via `window.history.replaceState`, in-memory pre-login intent stashing across `/sign-in` redirects (`pending-invite-intent.ts`, zero `localStorage`/`sessionStorage` token storage), and automatic token cleanup on sign-out, account change, reload, rejection, or acceptance (`M5`).
- `seller_portal/src/app/layout/nav-items.ts`: `Team` nav link gated on `team.view` (hidden from `staff`, visible to `owner` and `manager`).
- `seller_portal/src/app/layout/FixtureBanner.tsx`: added `'team'` to `DATA_QUERY_ROOTS` so fixture scenario switching (`Normal data`, `Empty store`, `Network error`, `Slow network`) drives team states reliably.

### UI Features (`/s/:storeId/team`)
- **Per-user/store isolation (`M2`):** `TeamPage` keys `TeamStoreView` by `${session.userId}:${membership.storeId}`, preventing cross-store UI state or one-time token banner leakage when switching stores via `StoreSwitcher`. All modals and preview banners are gated on `canManage`.
- **Current team section:** Displays active members (`displayName`, synthetic `.invalid` email, `You` indicator, role badge for `Owner` / `Manager` / `Staff`, joined timestamp) in a semantic `DataTable` on desktop collapsing to responsive mobile cards, with `Change role` and `Revoke access` controls gated to store owners on non-suspended stores and protected `Owner` rows non-editable.
- **Invitations section (`M4`, `L2`):** Status filter tabs (`All`, `Pending`, `Accepted`, `Expired`, `Revoked`), expiry/resolution timestamps, inviter attribution (`Invitation sent • By ...`) with zero partial bearer token previews (`tokenPreviewHint` removed), and `Revoke invite` on active pending invitations. Revocation preserves the active status filter tab, and zero total invitations renders `"No invitations yet"` distinctly from `"No invitations match this filter"`.
- **Modals & Concurrency (`H1`, `InviteMemberModal`, `RoleChangeModal`, `RevokeMemberModal`):**
  - Focus-managed accessible dialogs (`useDialogFocus`) stay mounted across `REVISION_MISMATCH` background refetches (modal `key` props omit `snapshot.teamRevision`), preserving user-entered form inputs and visible conflict alerts with updated `v<teamRevision>` retry controls.
  - `RoleChangeModal` and `RevokeMemberModal` resolve target members against live `snapshot.members` and disable submission with an explanation if the target member was already removed or promoted externally.
  - Successful invitation creation surfaces a dismissible one-time synthetic preview banner with raw `myoon_inv_...` preview token and synthetic `#storeId=...&token=...` accept link; once dismissed, the raw token cannot be retrieved from list responses.
- **Recent team activity (Audit log):** Displays recorded fixture events (`team.invite_created`, `team.invite_revoked`, `team.invite_accepted`, `team.role_changed`, `team.member_removed`) with actor display name and timestamp.
- **UI States & Layout:** Covers owner full management, manager read-only info notice, suspended store read-only danger alert, `staff` permission-denied state (`"Your role cannot open team management"`), foreign store opaque `not_found`, empty invitations (`"No invitations yet"`), empty store (`"No team members or invitations yet"`), loading, error retry, and zero horizontal overflow across `360px`, `768px`, and `1280px`.

---

## 4. Shared Contracts & SQL Alignment

### `@myoon/contracts` Additions
- `packages/contracts/src/domain/roles.ts`:
  - Added `'team.view'` to `SELLER_CAPABILITIES`.
  - Granted `'team.view'` to `owner` and `manager` (excluded `staff`).
  - Removed `'ownership.transfer'` from `ROLE_CAPABILITIES.owner` (`L1`, deferred alongside `seller_ownership_transfer`).
  - Replaced `'team.manage'` with `'team.view'` inside `SUSPENDED_STORE_CAPABILITIES` so suspended stores remain strictly read-only for team operations.
- `packages/contracts/src/domain/team.ts`:
  - Schemas: `TeamMemberIdSchema`, `InvitationIdSchema`, `TeamAuditEntryIdSchema`, `TeamRevisionSchema`, `InviteableTeamRoleSchema` (`'manager' | 'staff'`), `TeamInvitationStatusSchema` (`'pending' | 'accepted' | 'expired' | 'revoked'`), `TeamInviteEmailSchema`, `TeamInviteTokenSchema`, `TeamMemberSchema`, `TeamInvitationSchema` (excludes raw `token`, `tokenHash`, and `tokenPreviewHint` (`M4`)), `TeamAuditEntrySchema`, `SellerTeamSnapshotSchema`, `CreateTeamInvitationResultSchema`, `AcceptTeamInvitationResultSchema`, `TeamMemberUpdateResultSchema`, `TeamInvitationRevokeResultSchema`.
  - Helpers & constants: `DEFAULT_INVITATION_TTL_DAYS = 7`, `normalizeTeamEmail`, `sha256Hex`.
- `packages/contracts/src/rpc/seller-team.ts` & `packages/contracts/src/rpc/catalog.ts`:
  - Defined `SellerTeamRpc` and registered all 6 Proposal 025 RPCs at `stage: 'proposed_s0'`:
    1. `seller_staff_list`
    2. `seller_staff_invite`
    3. `seller_staff_invite_revoke`
    4. `seller_staff_accept_invite`
    5. `seller_staff_set_role`
    6. `seller_staff_remove`
  - Explicitly notes `seller_ownership_transfer` as deferred.

### SQL Reality vs Fixture Boundary
- `public.store_staff` in `customer_app/supabase/proposals/011_orders_foundation.sql` is a local proposal only (not deployed to production SQL).
- `seller_private.store_staff_invitations`, `seller_private.team_audit_log`, member email projection without exposing `auth.users`, and the 6 `seller_staff_*` RPCs are **proposed S0/Proposal 025 contracts only** and are simulated exclusively via `SellerTeamRepository` / `createFixtureTeamBackend` (`seller_portal/src/fixtures/team.ts` + `team-seed.ts`).

---

## 5. Security & Authorization Guarantees Verified

Independently enforced in `createFixtureTeamBackend` (`seller_portal/src/fixtures/team.ts`) and synchronized across `seller_portal/src/fixtures/store.ts` (`getMembershipsForUser`) and React Query caches (`queryKeys.team(userId, storeId)`, `queryKeys.teamSnapshot(userId, storeId)`, `queryKeys.sellerContext(userId)`):

1. **Role & store authorization matrix:**
   - **Owner** (approved or pending store): full read + invite + role change (`manager <-> staff`) + revoke access/invite.
   - **Manager**: `seller_staff_list` read access only; all mutating RPCs fail with `unauthorised` (`42501` / `OWNER_ONLY`).
   - **Staff**: denied both `seller_staff_list` and mutations (`unauthorised`); nav item hidden and direct route shows `"Your role cannot open team management"`.
   - **Suspended store** (`devfx-mira-handloom`): read-only (`STORE_SUSPENDED` on mutations).
   - **Foreign store / unaffiliated user**: opaque `not_found` (does not leak store existence).
   - **Unauthenticated caller**: `unauthenticated`.
2. **Privilege & ownership protections (`L1`):**
   - **No self-promotion or self-modification** (`SELF_ROLE_CHANGE_FORBIDDEN` / `42501`).
   - **Last-owner & active-owner protection** (`LAST_OWNER_PROTECTED`): active owner records (including co-owners in multi-owner stores) cannot be demoted via `seller_staff_set_role` or removed via `seller_staff_remove`.
   - **No unauthorized ownership transfer** (`OWNERSHIP_TRANSFER_UNSUPPORTED`): `'owner'` cannot be invited via `InviteableTeamRoleSchema` or assigned via `seller_staff_set_role`, and `'ownership.transfer'` is disabled in `ROLE_CAPABILITIES.owner`.
3. **Invitation token security & constant-information lifecycle (`M3`, `M4`, `M5`):**
   - Backend hashes issued tokens via `sha256Hex` and stores only `tokenHash` internally; list responses never include raw tokens, `tokenHash`, or partial `tokenPreviewHint` suffixes (`M4`).
   - Duplicate active pending invites per `(storeId, normalizedEmail)` are rejected (`DUPLICATE_PENDING_INVITE`); existing active members are rejected (`ALREADY_MEMBER`).
   - Invitations expire after `DEFAULT_INVITATION_TTL_DAYS = 7`; expired invites dynamically evaluate as `'expired'` once `now >= expiresAt` and cannot be accepted (`INVITE_EXPIRED`) or revoked.
   - `seller_staff_accept_invite` authenticates first, validates ID/token syntax without querying store metadata, hashes the submitted token before any store-status or suspension checks, verifies normalized caller email *before* cross-store or suspension checks, and returns identical generic errors (`"Invitation token was not found or is invalid."` / `"This invitation cannot be accepted with the currently signed-in account."`) so neither store existence nor target invitee email is disclosed (`M3`).
   - Synthetic invitation links use URL fragments (`/accept-invite#storeId=...&token=...`), scrubbed immediately on mount and never leaked through `returnTo` login redirects (`M5`).
4. **Concurrency, idempotency & stale session eviction (`M1`, `M6`):**
   - Mutating endpoints include `expectedRevision` in canonical idempotency payload fingerprints (`rev:${expectedRevision}`), serialize/deduplicate concurrent in-flight requests sharing the same `(storeId, actorUserId, op, requestId)`, reject mismatched replays with `IDEMPOTENCY_KEY_REUSED` (`23505`), and reject stale revisions with `REVISION_MISMATCH` (`40001`).
   - `useTeamSnapshot` and `useTeamConflictReload` automatically invalidate `queryKeys.sellerContext(userId)` whenever team reads or mutations fail with `unauthorised` (`42501`), `not_found` (`P0002`), or `STORE_SUSPENDED` (`M1`).
   - All fixture emails strictly use `.invalid`; cache keys scope by `(userId, storeId)`.

---

## 6. Verification Results & Bundle Metrics

All checks below were executed cleanly **after the final remediation code edit** (`npm run verify:seller` + Playwright E2E/Axe/`screenshots-team` suite):

### Typecheck, Lint, Unit/Component Tests & Bundle Scan (`npm run verify:seller`)
- `@myoon/contracts`:
  - `tsc --noEmit -p tsconfig.json`: **0 errors**
  - `vitest run`: **9 test files passed, 92/92 tests passed** (`roles.test.ts` 6, `team.test.ts` 6, `seller-store.test.ts` 9, `inventory.test.ts` 19, `seller-orders.test.ts` 14, `product-management.test.ts` 20, `money.test.ts` 4, `errors.test.ts` 7, `schemas.test.ts` 7)
- `@myoon/seller-portal`:
  - `tsc -b --noEmit`: **0 errors**
  - `eslint . --max-warnings 0`: **0 errors, 0 warnings**
  - `vitest run`: **18 test files passed, 238/238 tests passed** (including `src/fixtures/team.test.ts` 8, `src/features/team/team.test.tsx` 10, `src/app/app.test.tsx` 21, and all prior S1A–S1B-4A suites)
  - `vite build`: built **370 modules** cleanly in **339ms**; route-split chunks verified:
    - `dist/assets/TeamPage-BRhP5_KN.js`: **19.01 kB** (gzip **5.34 kB**)
    - `dist/assets/AcceptInvitePage-DHQJEiXs.js`: **3.21 kB** (gzip **1.45 kB**)
    - `dist/assets/team-queries-Cx9nA90_.js`: **2.92 kB** (gzip **1.17 kB**)
    - `dist/assets/team-DJrLJXWq.js`: **3.50 kB** (gzip **1.88 kB**)
    - `dist/assets/team-queries-9VO77YPg.css`: **3.76 kB** (gzip **1.03 kB**)
    - Core shell `dist/assets/index-CF3gTS74.js`: **339.80 kB** (gzip **103.10 kB**)
  - `npm run scan:bundle`: **Scanned 47 files in `dist/` against 8 rules — passed** (no secrets, keys, Supabase URLs, phone numbers, or real emails).

### Playwright E2E, Accessibility & Visual Screenshots (`task-2918`)
- Command: `npx --workspace @myoon/seller-portal playwright test e2e/a11y.spec.ts e2e/inventory-review-fixes.spec.ts e2e/inventory.spec.ts e2e/navigation.spec.ts e2e/orders.spec.ts e2e/products.spec.ts e2e/store.spec.ts e2e/team.spec.ts e2e/screenshots-team.spec.ts --reporter=list`
- Result: **180 passed (0 failed, 0 skipped)** across `[mobile-360]`, `[tablet-768]`, and `[desktop-1280]` in **3.9m**.

---

## 7. Screenshot Inventory & Accessibility Summary

### Screenshot Artifacts (`docs/screenshots/s1b4b1/`)
Generated by `e2e/screenshots-team.spec.ts` (**21 PNGs** = 7 states × `desktop-1280`, `tablet-768`, `mobile-360`):
- `*-01-team-owner.png`: Owner team view (team list, all 4 invitation states, audit log)
- `*-02-team-invite-modal.png`: Invite team member modal (`Staff` / `Manager` options)
- `*-03-team-invite-preview.png`: One-time synthetic invite token preview banner & updated invitations
- `*-04-team-role-modal.png`: Change role modal with deferred ownership-transfer explanation
- `*-05-team-manager-readonly.png`: Manager read-only banner & non-mutating layout
- `*-06-team-suspended.png`: Suspended store read-only danger alert
- `*-07-team-staff-denied.png`: Staff denied route (`"Your role cannot open team management"`) with `Team` nav hidden

Visual inspection of regenerated desktop and mobile screenshots confirmed responsive table-to-card adaptation, crisp wrapping of invitation filter pills, focus-managed modal dialogs, and zero horizontal overflow (`scrollWidth <= innerWidth` asserted in `e2e/team.spec.ts`).

### Accessibility (Axe WCAG 2.1 AA)
- Covered by `e2e/a11y.spec.ts` (**27 checks**, 9 scenarios × 3 viewports), including the new `S1B-4B-1 team management: list, invite modal, role change modal, and read-only views` scan across all 3 viewports.
- An initial WCAG 2.5.3 `label-content-name-mismatch` violation on the `Revoke invite` button (`aria-label` previously said `"Revoke invitation for ..."`) was remediated to `"Revoke invite for ..."` in [TeamPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/TeamPage.tsx), resulting in **0 Axe violations across all 27 runs**.

---

## 8. Remaining Gaps & Deferred Items Before Supabase Integration

1. **Proposal 011 & Proposal 025 SQL not yet deployed:** `public.store_staff` lives only in local Proposal 011 (`customer_app/supabase/proposals/011_orders_foundation.sql`); `seller_private.store_staff_invitations`, `seller_private.team_audit_log`, unique active-owner partial index, and all 6 `seller_staff_*` RPCs require SQL migration, RLS policies, and `SECURITY DEFINER` transaction guarantees before live integration.
2. **Ownership transfer intentionally deferred:** `seller_ownership_transfer` and `owner` promotion/invitation remain disabled (`OWNERSHIP_TRANSFER_UNSUPPORTED`) pending a dedicated high-assurance owner verification/transfer design.
3. **Out-of-band invitation delivery & production URL/token hardening (`Task 6`):**
   - Fixture mode renders a one-time preview token/fragment link (`/accept-invite#storeId=...&token=...`) in-app and scrubs it in memory without browser storage.
   - Production hosting must enforce `Referrer-Policy: no-referrer` on `/accept-invite` (and global portal origin), authenticate invitees via verified-email claims (`auth.jwt() ->> 'email'` + `email_verified = true`), deliver invite links exclusively out-of-band (email / deep-link pipeline), and prefer a server-side one-time code exchange where bearer invite tokens are never left in client-accessible URLs.
4. **Auth email verification & rate limiting:** Production `seller_staff_accept_invite` must verify caller `auth.uid()` + verified email claim server-side against `token_hash`, query `token_hash` before disclosing store status/suspension, and enforce rate limits / lockout against token brute-forcing.
5. **Audit log pagination:** Fixture `Recent team activity` renders recent store team audit entries inline; long-lived production stores will want keyset/cursor pagination once backend storage grows.
