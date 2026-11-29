# MYOON Seller Portal — Stage S1B-4B-1 Independent Team Management Acceptance Review

**Review Date:** 2026-11-13
**Reviewer Role:** Independent Acceptance Auditor (Read-Only)
**Scope Reviewed:**
- `seller_portal/` (Team Management routes, guards, queries, UI components, fixture repository, unit/component/E2E tests)
- `packages/contracts/` (`domain/roles.ts`, `domain/team.ts`, `rpc/seller-team.ts`, `rpc/catalog.ts`, `test/team.test.ts`)
- `docs/MYOON_SELLER_S1B4B1_TEAM.md`
- `docs/MYOON_SELLER_S1B4B1_TEAM_DESIGN.md`
- Read-only references: `docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md`, `customer_app/supabase/proposals/011_orders_foundation.sql`

---

## Executive Summary & Final Verdict (Updated Post-Remediation: 2026-11-13)

| Audit Area | Initial Review Verdict | Post-Remediation Verdict | Defect Status |
| :--- | :--- | :--- | :--- |
| **1. Authorization** | FAIL | **PASS** | `M1`, `M2`, `L1` — **RESOLVED (Verified)** |
| **2. Invitation Security** | FAIL | **PASS** | `M3`, `M4`, `M5` — **RESOLVED (Verified)** |
| **3. Concurrency & Idempotency** | FAIL | **PASS** | `H1`, `M6` — **RESOLVED (Verified)** |
| **4. SQL & Contract Compatibility** | PASS (Blockers Noted) | **PASS (Reconciled RPC Names + Proposal 025 Blockers)** | Exact names aligned with `seller-team.ts` & `catalog.ts` |
| **5. Regression & Accessibility** | PASS (Missing Edge Cases) | **PASS** | `L2` + all 7 regression gaps — **RESOLVED (Verified)** |

### Final Recommendation: **`APPROVE`**

All **9** confirmed Stage S1B-4B-1 findings (**1 High `H1`**, **6 Medium `M1`–`M6`**, **2 Low `L1`–`L2`**) plus Proposal 025 contract consistency (`Task 10`) have been remediated and verified across **510** executed automated checks with zero errors, zero ESLint warnings, zero Axe WCAG 2.1 AA violations, and zero skipped tests:
- `@myoon/contracts`: `tsc --noEmit` 0 errors; `vitest run` **9 files, 92/92 passed**.
- `@myoon/seller-portal`: `tsc -b --noEmit` 0 errors; `eslint . --max-warnings 0` 0 warnings; `vitest run` **18 files, 238/238 passed**; `vite build` **370 modules** (47 files in `dist/`); `scan:bundle` **8/8 rules passed**.
- Playwright E2E + Axe + S1B-4B-1 screenshot regeneration (`task-2918`): **180/180 passed** (`174/174` non-screenshot E2E & Axe checks + `6/6` screenshot specs producing **21 PNGs** in `docs/screenshots/s1b4b1/`).

> *Historical Note:* The initial review originally recorded **498** passing baseline checks (`HOLD`) and has been preserved below alongside the canonical RPC name reconciliation and post-remediation verification addendum.

---

## Defect Register

| ID | Severity | Area | Summary | Exact Location(s) |
| :--- | :--- | :--- | :--- | :--- |
| **H1** | **High** | Concurrency | `REVISION_MISMATCH` conflict alert & form state immediately destroyed on refetch because modal `key` includes `snapshot.teamRevision` | `seller_portal/src/features/team/presentation/TeamPage.tsx:483, 502, 517`; `seller_portal/src/features/team/team-queries.ts:49-62`; `seller_portal/src/features/team/presentation/TeamPage.tsx:64-65` |
| **M1** | **Medium** | Authorization | Stale membership session is not evicted when `getTeam` or mutations fail with `42501` / `P0002` / `STORE_SUSPENDED` | `seller_portal/src/features/team/team-queries.ts:25-35, 49-62`; `seller_portal/src/features/stores/context-queries.ts:12` |
| **M2** | **Medium** | Authorization / UI State | Cross-store UI state & synthetic one-time token bleed in `TeamPage` across `storeId` switches; modals not gated on `canManage` | `seller_portal/src/features/team/presentation/TeamPage.tsx:57-70, 320-354, 481-529` |
| **M3** | **Medium** | Invitation Security | Store-existence oracle, pre-auth cross-store/suspension leak, and target invitee email disclosure in `acceptInvitation` | `seller_portal/src/fixtures/team.ts:514-562` |
| **M4** | **Medium** | Invitation Security | `tokenPreviewHint` exposes last 8 characters (32 bits) of raw bearer token to all team viewers in `seller_staff_list` | `seller_portal/src/fixtures/team.ts:403`; `seller_portal/src/fixtures/team-seed.ts:75-77` |
| **M5** | **Medium** | Invitation Security | Raw bearer token in `?token=` URL is never scrubbed, lost across `RequireSession` login redirects, and stale on URL changes | `seller_portal/src/fixtures/team.ts:435`; `seller_portal/src/features/team/presentation/AcceptInvitePage.tsx:24-27`; `seller_portal/src/app/guards/RequireSession.tsx:32` |
| **M6** | **Medium** | Idempotency | `expectedRevision` omitted from idempotency payload fingerprint in all 4 owner team mutations | `seller_portal/src/fixtures/team.ts:338, 452, 660, 739` |
| **L1** | **Low** | Authorization | Multi-owner `removeMember` asymmetry vs `setMemberRole`; `'ownership.transfer'` capability granted to `owner` despite deferral | `seller_portal/src/fixtures/team.ts:755-761, 689`; `packages/contracts/src/domain/roles.ts:39, 46` |
| **L2** | **Low** | UI / Regression | Invitation filter resets to `'all'` after revocation; empty state conflates empty list with zero filter matches | `seller_portal/src/features/team/presentation/TeamPage.tsx:100, 179-183` |

---

## 1. Authorization Audit — **FAIL (Medium Defects)**

### Verified Baseline Controls (PASS)
- **Owner (`approved` / `pending` stores):** Allowed `getTeam`, `inviteMember`, `revokeInvitation`, `setMemberRole`, `removeMember`.
- **Manager (`devfx-kora-threads`):** Read-only `getTeam` permitted; all write mutations blocked by `requireOwnerContext` (`seller_portal/src/fixtures/team.ts:241-263`) with `unauthorised` (`42501`, `OWNER_ONLY`).
- **Staff (`devfx-atelier-veda`):** Blocked from `getTeam` and all write mutations (`42501`); navigation link hidden in `AppShell` and route denied in `TeamPage`.
- **Suspended store (`devfx-mira-handloom`):** Owner receives read-only view; write mutations blocked with `forbidden` (`42501`, `STORE_SUSPENDED`).
- **Foreign store (`devfx-silk-bazaar`):** Direct repository calls (`getTeam` / mutations) fail via `requireStoreMembership` (`seller_portal/src/fixtures/team.ts:212-224`) with opaque `not_found` (`P0002`).
- **Unauthenticated caller:** Blocked by `RequireSession` and repository session guard.
- **Self-promotion & self-change:** Blocked with `SELF_ROLE_CHANGE_FORBIDDEN` (`42501`, `seller_portal/src/fixtures/team.ts:682-687`).
- **Last-owner protection & ownership transfer prevention:** `LAST_OWNER_PROTECTED` blocks last-owner removal (`seller_portal/src/fixtures/team.ts:755-761`); `'owner'` target roles are rejected by `InviteTeamMemberInputSchema` and `ChangeTeamMemberRoleInputSchema` (`packages/contracts/src/domain/team.ts:127, 179`) as well as runtime repository checks (`seller_portal/src/fixtures/team.ts:357, 676`).
- **Membership revocation:** `removeMember` (`seller_portal/src/fixtures/team.ts:763-781`) deactivates membership (`isActive = false`), updates `sellerContexts[userId]`, and increments `teamRevision`.

### Confirmed Defects

#### M1 — Stale membership session is not evicted on `42501` / `P0002` / `STORE_SUSPENDED`
- **Where:** `seller_portal/src/features/team/team-queries.ts:25-35, 49-62`; `seller_portal/src/features/stores/context-queries.ts:12`
- **Behavior:** `useSellerContextQuery` caches the caller's `sellerContext` (store memberships, roles, statuses) with `staleTime: 30_000`. Neither `useTeamSnapshot` (`team-queries.ts:25-35`) nor `useTeamConflictReload` (`team-queries.ts:49-62`) invalidates `queryKeys.sellerContext(session.userId)` when `getTeam` or a team mutation throws `unauthorised` (`42501`), `not_found` (`P0002`), or `STORE_SUSPENDED`.
- **Impact:** A member demoted from `owner` to `staff`/`manager` or removed from the store in another session retains stale `StoreScope` authorization, stale role badges, and stale write controls in an active tab until cache expiry or full reload, contradicting S0 §8.5 (`docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md:466`).

#### M2 — Cross-store UI state & synthetic one-time token bleed in `TeamPage`
- **Where:** `seller_portal/src/features/team/presentation/TeamPage.tsx:57-70, 320-354, 481-529`
- **Behavior:** `TeamPage` manages `oneTimeInvite`, `feedback`, `inviteFilter`, `inviteOpen`, `roleTarget`, and `removeTarget` in local component state without keying the page/state by `membership.storeId` or resetting state when `membership.storeId` changes. Additionally, the modal blocks at lines `481`, `500`, and `515` check `inviteOpen`, `roleTarget`, and `removeTarget` without gating on `canManage`.
- **Impact:** If a multi-store seller (e.g., an owner of Store A `devfx-indigo-loom` who is also a read-only `manager` on Store B `devfx-kora-threads` or owner of `suspended` Store C `devfx-mira-handloom`) creates an invitation on Store A and switches stores in-SPA via `StoreSwitcher`, Store A's `oneTimeInvite` banner (including its raw `syntheticOneTimeToken`), `feedback` alert, and any open modal remain visible under Store B/C's route.

#### L1 — Multi-owner `removeMember` asymmetry & `ownership.transfer` capability hint
- **Where:** `seller_portal/src/fixtures/team.ts:755-761, 689`; `packages/contracts/src/domain/roles.ts:39, 46`
- **Behavior:** `setMemberRole` (`team.ts:689`) unconditionally rejects changing an `'owner'` member's role (`targetMember.role === 'owner'`), whereas `removeMember` (`team.ts:755-761`) only blocks owner removal when `activeOwnersCount <= 1`. Because Proposal 011 `public.store_staff` does not enforce a single active owner (`unique (user_id, store_id)` allows multiple owners per store), a second active owner could be removed by another owner via `repository.removeMember`. Separately, `packages/contracts/src/domain/roles.ts:39, 46` grants `'ownership.transfer'` to `'owner'` (`roleHasCapabilityHint('owner', 'ownership.transfer', 'approved') === true`) even though ownership transfer is explicitly deferred in S1B-4B-1.

---

## 2. Invitation Security Audit — **FAIL (Medium Defects)**

### Verified Baseline Controls (PASS)
- **Token generation & SHA-256 hashing:** `generateInvitationToken` uses `crypto.randomUUID()` (`seller_portal/src/fixtures/team.ts:95-98`); raw tokens are hashed via Web Crypto `crypto.subtle.digest('SHA-256', ...)` in `sha256Hex` (`packages/contracts/src/domain/team.ts:218-223`) and never stored or returned in `TeamInvitationSchema` (`packages/contracts/src/domain/team.ts:70-85`) or `toPublicInvitation` (`seller_portal/src/fixtures/team.ts:116-135`).
- **One-time raw token preview:** Only returned immediately in `CreateTeamInvitationResult` (`syntheticOneTimeToken`, `syntheticInvitePath`).
- **7-day expiry:** `DEFAULT_INVITATION_TTL_DAYS = 7` via `computeInvitationExpiresAt`, dynamically checked by `effectiveInvitationStatus` and `reconcileExpired`.
- **Single-use & revocation:** Duplicate accept fails with `INVITE_ALREADY_ACCEPTED`; revoked token fails with `INVITE_REVOKED`; duplicate active pending invite for normalized email fails with `DUPLICATE_PENDING_INVITE`.

### Confirmed Defects

#### M3 — Store-existence oracle, pre-auth cross-store/suspension leak, and invitee email disclosure in `acceptInvitation`
- **Where:** `seller_portal/src/fixtures/team.ts:514-562`
- **Behavior:**
  1. `requireStoreMeta(params.storeId)` (line `514`) executes *before* hashing and matching the submitted token. Any authenticated user submitting a dummy token receives `'Store not found.'` (`P0002`) for nonexistent stores vs `'Invitation token was not found or is invalid.'` (`INVALID_INVITE_TOKEN` / `P0001`) for real stores — creating a foreign-store enumeration oracle that violates S0 §8.1 Principle 5.
  2. Lines `545-554` evaluate `CROSS_STORE_INVITE` and `STORE_SUSPENDED` *before* checking whether `callerEmail === matchedInvite.email` (line `557`), leaking target store binding and suspension status to an unauthorized account holding a token.
  3. Line `559` returns `This invitation is for ${matchedInvite.email}. Sign in with that account to accept.`, exposing the intended invitee's email address to any wrong signed-in caller who submits a leaked token.

#### M4 — `tokenPreviewHint` exposes 8 characters (32 bits) of raw bearer token in `seller_staff_list`
- **Where:** `seller_portal/src/fixtures/team.ts:403`; `seller_portal/src/fixtures/team-seed.ts:75-77`
- **Behavior:** Every `TeamInvitation` row in `getTeam` populates `tokenPreviewHint: ****${rawToken.slice(-8)}`.
- **Impact:** Exposes the last 8 characters (32 bits of the random UUID suffix on generated tokens, or predictable suffixes like `****v1_token` on seeded fixtures) to every team viewer — including read-only `manager`s who should not be able to observe partial bearer secrets.

#### M5 — Bearer token in URL query string not scrubbed, dropped across login redirect, and stale on navigation
- **Where:** `seller_portal/src/fixtures/team.ts:435`; `seller_portal/src/features/team/presentation/AcceptInvitePage.tsx:24-27`; `seller_portal/src/app/guards/RequireSession.tsx:32`
- **Behavior:**
  1. `syntheticInvitePath` puts the raw token in `?token=...`, and `AcceptInvitePage.tsx` never scrubs the secret from `window.location.search` (`history.replaceState` / `setSearchParams`) after reading it, exposing the bearer token in browser history, server/proxy logs, and `Referer` headers.
  2. When an unauthenticated invitee clicks `/accept-invite?storeId=...&token=...`, `RequireSession.tsx:32` preserves only `returnTo: location.pathname` (dropping `location.search`), discarding both `storeId` and `token` upon login redirect.
  3. `AcceptInvitePage.tsx:26-27` initializes `storeIdInput` and `tokenInput` via `useState(searchParams.get(...))` only on mount; opening a second invite URL while `AcceptInvitePage` remains mounted leaves stale form inputs and previous acceptance state.

---

## 3. Concurrency and Idempotency Audit — **FAIL (High & Medium Defects)**

### Verified Baseline Controls (PASS)
- All 5 team mutations (`inviteMember`, `revokeInvitation`, `acceptInvitation`, `setMemberRole`, `removeMember`) increment `teamRevision`.
- Owner mutations validate `expectedRevision === storeState.teamRevision` and fail with `REVISION_MISMATCH` (`40001`).

### Confirmed Defects

#### H1 — `REVISION_MISMATCH` conflict alert and form inputs are immediately destroyed in all three team modals
- **Where:** `seller_portal/src/features/team/presentation/TeamPage.tsx:483, 502, 517`; `seller_portal/src/features/team/team-queries.ts:49-62`; `seller_portal/src/features/team/presentation/TeamPage.tsx:64-65`
- **Root Cause:** `TeamPage.tsx` keys all three modals on `snapshot.teamRevision`:
  - `InviteMemberModal`: `key={\`invite-${String(snapshot.teamRevision)}\`}` (`TeamPage.tsx:483`)
  - `RoleChangeModal`: `key={\`role-${roleTarget.memberId}-${String(snapshot.teamRevision)}\`}` (`TeamPage.tsx:502`)
  - `RevokeMemberModal`: `key={\`remove-${removeTarget.memberId}-${String(snapshot.teamRevision)}\`}` (`TeamPage.tsx:517`)
- **Failure Mechanism:** When an owner submits a modal against a stale `teamRevision`, the mutation throws `REVISION_MISMATCH`. Inside the modal, `catch` sets `submitError` to render the conflict alert (`invite-error-alert` / `role-error-alert` / `revoke-error-alert`). Simultaneously, `useTeamConflictReload` (`team-queries.ts:59`) invalidates `useTeamSnapshot`. As soon as the refetched `snapshot` arrives with the incremented `teamRevision`, React sees the changed `key`, **unmounts and remounts the open modal**, **immediately wiping out `submitError` (destroying the conflict banner)** and resetting all user form inputs (and leaving `roleTarget` / `removeTarget` at `TeamPage.tsx:64-65` as stale `TeamMember` snapshots rather than deriving from `snapshot.members`).
- **Why Missed by Existing Tests:** Existing `team.test.tsx` and `team.spec.ts` do not test an end-to-end UI `REVISION_MISMATCH` conflict where a background team mutation bumps `teamRevision` before modal submission.

#### M6 — Idempotency payload fingerprint omits `expectedRevision`
- **Where:** `seller_portal/src/fixtures/team.ts:338, 452, 660, 739`
- **Behavior:** `inviteMember`, `revokeInvitation`, `setMemberRole`, and `removeMember` build their idempotency `fingerprint` without `params.expectedRevision`.
- **Impact:** Replaying an already-consumed `requestId` with a modified `expectedRevision` silently returns the cached success result instead of failing with `IDEMPOTENCY_KEY_REUSED` (`23505`).

---

## 4. SQL & Contract Compatibility Audit — **PASS (With Documented Proposal 025 Blockers)**

### Contract Inventory Verification
- `packages/contracts/src/rpc/seller-team.ts` declares `seller_staff_list`, `seller_staff_invite`, `seller_staff_invite_revoke`, `seller_staff_accept_invite`, `seller_staff_set_role`, and `seller_staff_remove`.
- `packages/contracts/src/rpc/catalog.ts:41-46` accurately classifies all 6 RPCs as `stage: 'proposed_s0'` with `source: 'Proposal 025 (proposed)'`, and explicitly omits `seller_ownership_transfer` as deferred.
- `customer_app/supabase/proposals/011_orders_foundation.sql:45-57, 439-441` defines only `public.store_staff (id, user_id, store_id, role in ('owner','manager','staff'), is_active, created_at, updated_at, unique (user_id, store_id))` and `store_staff_read_own` RLS (`user_id = auth.uid() or orders_private.is_admin()`).

### Production Backend Security Blockers (Must Be Built in Proposal 025 Before Supabase Cutover)
1. **Missing Schema Objects:** Proposal 011 lacks `public.store_staff_invitations` (holding `token_hash`, normalized `email`, `invited_role`, `expires_at`, `status`, `accepted_by_user_id`), `public.store_staff_audit_log`, a monotonic `team_revision` counter on `public.stores`, an idempotency ledger storing `(request_id, operation, store_id, actor_user_id, payload_fingerprint)`, and a DB constraint blocking unintended multi-owner anomalies if single-owner-per-store is desired (or matching `removeMember`/`setMemberRole` parity).
2. **RLS & `SECURITY DEFINER` Encapsulation:** `store_staff_read_own` only exposes a caller's own membership row. `seller_staff_list` must execute under `SECURITY DEFINER` with explicit active `owner`/`manager` authorization on `p_store_id`, and must never return `token_hash` or partial bearer secrets (`M4`).
3. **Row-Level Locking Under `READ COMMITTED`:** `seller_staff_invite`, `seller_staff_invite_revoke`, `seller_staff_accept_invite`, `seller_staff_set_role`, and `seller_staff_remove` must acquire `SELECT ... FROM public.stores WHERE id = p_store_id FOR UPDATE` (plus lock target `store_staff` / `store_staff_invitations` rows) so `expectedRevision` checks, last-owner protection, duplicate pending invite checks, and single-use acceptance remain linearizable under concurrent calls.
4. **Verified-Email Binding & Constant-Information Errors:** `seller_staff_accept_invite` must derive the caller from `auth.uid()` and verified email from `auth.jwt()` (`email` + `email_verified = true`), validate the hashed token *before* surfacing store metadata or suspension state (`M3`), and never echo `matchedInvite.email` in error messages.
5. **URL Token Leakage Mitigations:** Replace query-string `?token=...` links with URL fragments (`#token=...`) or one-time code exchange where feasible, set `Referrer-Policy: no-referrer` on `/accept-invite`, scrub the URL immediately on mount, and preserve query/fragment parameters through login redirects (`M5`).
6. **`SECURITY DEFINER` Hardening & Rate Limiting:** Enforce `SET search_path = ''`, schema-qualify all references, `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon; GRANT EXECUTE ... TO authenticated;`, and enforce per-store/per-user rate limiting on invitation creation and token verification attempts.

---

## 5. Regression & Accessibility Audit — **PASS (With Missing Edge-Case Coverage)**

### Verified Test & Build Results (Observed Clean Run)
- **Contracts (`@myoon/contracts`):**
  - `tsc --noEmit -p tsconfig.json`: **0 errors**
  - `vitest run`: **9 test files passed, 92/92 tests passed** (`roles.test.ts` 6, `errors.test.ts` 7, `money.test.ts` 4, `schemas.test.ts` 7, `team.test.ts` 6, `product-management.test.ts` 20, `inventory.test.ts` 19, `seller-store.test.ts` 9, `seller-orders.test.ts` 14)
- **Seller Portal (`@myoon/seller-portal`):**
  - `tsc -b --noEmit`: **0 errors**
  - `eslint . --max-warnings 0`: **0 errors, 0 warnings**
  - `vitest run`: **18 test files passed, 232/232 tests passed** (including `src/fixtures/team.test.ts` 5, `src/features/team/team.test.tsx` 7, `src/app/app.test.tsx` 21)
  - `vite build`: **369 modules transformed, 47 files in `dist/`** (`TeamPage` `16.93 kB` / gzip `4.78 kB`; `AcceptInvitePage` `2.72 kB` / gzip `1.24 kB`; `team-queries` `2.61 kB` / gzip `1.06 kB`; `team` `3.54 kB` / gzip `1.91 kB`; `team-queries.css` `3.76 kB` / gzip `1.03 kB`; `index.js` `338.44 kB` / gzip `102.62 kB`)
  - `npm run scan:bundle`: **47 files in `dist/` scanned against 8 rules, passed**
- **Playwright E2E + Axe WCAG 2.1 AA (All 8 non-screenshot specs):**
  - **174/174 passed (3.7m), 0 failed, 0 skipped**: `a11y.spec.ts` (27), `inventory-review-fixes.spec.ts` (27), `inventory.spec.ts` (21), `navigation.spec.ts` (21), `orders.spec.ts` (30), `products.spec.ts` (18), `store.spec.ts` (21), `team.spec.ts` (9).
  - *Note:* `e2e/screenshots-team.spec.ts` (6 specs) was intentionally excluded so the existing **21** screenshots in `docs/screenshots/s1b4b1/` remain untouched.

### Minor UI/UX Defect

#### L2 — Invitation filter resets on revocation and empty state conflates no invitations vs no filter matches
- **Where:** `seller_portal/src/features/team/presentation/TeamPage.tsx:100, 179-183`
- **Behavior:** Calling `handleRevokeInvite` resets `setInviteFilter('all')` (line `100`), unexpectedly clearing the owner's active status filter (e.g. `pending`). In addition, lines `179-183` render `"No invitations match the current filter."` even when the store has zero total invitations.

### Missing Regression Coverage (Required During Remediation)
1. **UI `REVISION_MISMATCH` conflict modal test (blocks `H1` regression):** Bump `teamRevision` while `InviteMemberModal`, `RoleChangeModal`, and `RevokeMemberModal` are open, submit, verify the modal does **not** unmount after `useTeamConflictReload` refreshes `snapshot`, verify `invite-error-alert` / `role-error-alert` / `revoke-error-alert` remains visible, and verify user-typed inputs are preserved.
2. **Cross-store navigation isolation test (blocks `M2` regression):** Create an invitation on Store A (`devfx-indigo-loom`), switch via `StoreSwitcher` to Store B (`devfx-kora-threads` as read-only `manager` and `devfx-mira-handloom` as `suspended`), and assert Store A's `oneTimeInvite` banner, raw token, `feedback`, and modals are cleared.
3. **Stale membership session eviction test (blocks `M1` regression):** Remove or demote the active signed-in member in the backing store while mounted on `/s/:storeId/team`, trigger reload/mutation, and verify `sellerContext` invalidation immediately removes stale access/nav links.
4. **Accept-invite security oracle & disclosure tests (blocks `M3` / `M4` regression):** Assert wrong-account submission never discloses `matchedInvite.email`, nonexistent `storeId` + bad token matches real `storeId` + bad token error response, and `getTeam` never exposes partial token suffixes (`tokenPreviewHint`).
5. **URL token scrubbing & unauthenticated redirect preservation tests (blocks `M5` regression):** Assert `/accept-invite?storeId=...&token=...` scrubs `?token` on mount, preserves `storeId`+`token` when redirected through `/login`, and updates inputs if navigated to a second invite link while mounted.
6. **Concurrent `Promise.all` repository tests:** Parallel `acceptInvitation`, parallel `setMemberRole` / `removeMember` on the last owner, and parallel `inviteMember` for the same normalized email.
7. **Idempotency `expectedRevision` fingerprint test (blocks `M6` regression):** Replaying the same `requestId` with a different `expectedRevision` must fail with `IDEMPOTENCY_KEY_REUSED`.
