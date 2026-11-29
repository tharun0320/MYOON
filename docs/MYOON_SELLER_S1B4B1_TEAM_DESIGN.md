# MYOON Seller Portal — Stage S1B-4B-1: Team Management Design Summary

## 1. Purpose & Ground Truth References
Stage S1B-4B-1 replaces the `/s/:storeId/team` placeholder with the **Team Management** frontend backed by typed `@myoon/contracts` schemas and synthetic in-memory fixtures. All data, invitations, roles, and audit events remain synthetic; no SQL files or hosted Supabase objects are modified.

References examined:
- **S0 Architecture Research** (`docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md` §§6.3, 7.2 Proposal 025, 8.1–8.4, Threat T11).
- **Local Proposal 011** (`customer_app/supabase/proposals/011_orders_foundation.sql` lines 45–57, 366–374, 439–441): defines `public.store_staff (id, user_id, store_id, role in ('owner','manager','staff'), is_active, created_at, updated_at, unique (user_id, store_id))` and restrictive RLS `store_staff_read_own` (`user_id = auth.uid()` or admin only).
- **Existing Seller Portal Contracts (`S1A`–`S1B-4A`)**: `packages/contracts/src/domain/roles.ts`, `seller_portal/src/features/stores/active-store.ts`, `seller_portal/src/shared/lib/query-keys.ts`.

---

## 2. Schema Mapping: Existing Proposal 011 vs Proposed Proposal 025
| Object / Field | Current SQL Status | Purpose in S1B-4B-1 |
|---|---|---|
| `public.store_staff` (`id`, `user_id`, `store_id`, `role`, `is_active`, `created_at`, `updated_at`) | Local proposal only (`011_orders_foundation.sql`, on hold — not deployed) | Core team membership model |
| Single active owner index `store_staff (store_id) where role = 'owner' and is_active` | **Proposed only (Proposal 025)** | Server-level last-owner / ownership guard |
| `seller_private.store_staff_invitations` (`id`, `store_id`, `email`, `role in ('manager','staff')`, `status`, `token_hash`, `invited_by`, `created_at`, `expires_at`, `accepted_at`, `revoked_at`, `revoked_by`) | **Proposed only (Proposal 025)** | Email-scoped single-use expiring invite store |
| Member identity projection (`displayName`, synthetic `.invalid` email) & `teamRevision` CAS token | **Proposed only (Proposal 025)** | Safe team display without `auth.users` leak + concurrency check |
| `seller_private.team_audit_log` (`team.invite_created`, `team.invite_revoked`, `team.invite_accepted`, `team.role_changed`, `team.member_removed`) | **Proposed only (Proposal 025)** | Sensitive action trail tied to `auth.uid()` actor |

---

## 3. Proposed Proposal 025 RPC Surface (`stage: 'proposed_s0'`)
All mutations require `p_request_id` (`RequestId`) for idempotency (payload fingerprint checked on replay) and `p_expected_revision` where mutating existing store team state:
1. `seller_staff_list(p_store_id)` — returns active store members (no raw secrets/tokens), store invitations (never exposing `tokenHash` or raw token), team concurrency `teamRevision`, and recent team audit entries.
2. `seller_staff_invite(p_store_id, p_email, p_role, p_expected_revision, p_request_id)` — owner-only on non-suspended stores; permits `'manager' | 'staff'` only (`'owner'` rejected); returns the created invitation plus a **one-time synthetic preview token/link** in the create response only (backend persists `token_hash` via SHA-256 only).
3. `seller_staff_invite_revoke(p_store_id, p_invitation_id, p_expected_revision, p_request_id)` — owner-only on non-suspended stores; transitions `'pending'` -> `'revoked'`.
4. `seller_staff_accept_invite(p_store_id, p_token, p_request_id)` — authenticates caller, hashes `p_token` to match `token_hash`, validates matching `store_id`, matching caller email, single-use `'pending'` status, and non-expired `expires_at` (`now < expires_at`).
5. `seller_staff_set_role(p_store_id, p_member_id, p_new_role, p_expected_revision, p_request_id)` — owner-only on non-suspended stores; allows changing `'manager' <-> 'staff'`.
6. `seller_staff_remove(p_store_id, p_member_id, p_expected_revision, p_request_id)` — owner-only on non-suspended stores; deactivates permitted team members (`'manager' | 'staff'`).

> **Explicitly deferred:** Production ownership transfer (`seller_ownership_transfer` / `ownership.transfer`) is **not** implemented or invented in S1B-4B-1. `'ownership.transfer'` is disabled on `ROLE_CAPABILITIES.owner`, and requests attempting to invite `'owner'` or promote any member to `'owner'` are rejected.

---

## 4. Authorization Matrix & Security Invariants

### Role & Store Status Matrix
Split team capabilities cleanly in `packages/contracts/src/domain/roles.ts`:
- `team.view`: granted to `owner` and `manager` on `approved`, `pending`, `draft`, and `suspended` stores. Denied to `staff`.
- `team.manage`: granted to `owner` on `approved`, `pending`, and `draft` stores **only**. Denied to `manager`, `staff`, and all roles on `suspended` stores (which become read-only).
- `ownership.transfer`: disabled across all seller roles including `owner` (`roleHasCapabilityHint('owner', 'ownership.transfer', 'approved') === false`) until dedicated production transfer verification is designed.

| Caller Role / Store State | Nav Visibility (`Team`) | Route Access (`/s/:storeId/team`) | Read Team (`seller_staff_list`) | Mutations (Invite, Role, Revoke) |
|---|---|---|---|---|
| **Owner** (Active / Pending store) | Visible | Full Team Management | Allowed | Allowed |
| **Owner** (`suspended` store) | Visible | Read-only banner & list | Allowed | Rejected (`42501` / `business_rule`) |
| **Manager** (Active / Suspended store) | Visible | Read-only notice & list | Allowed | Rejected (`42501 unauthorised`) |
| **Staff** (Any store) | Hidden | `PermissionDeniedState` (`"Your role cannot open team management"`) | Rejected (`42501 unauthorised`) | Rejected (`42501 unauthorised`) |
| **Foreign / Unaffiliated User** | N/A | Opaque `not_found` (`"This store is not available to your account"`) | Rejected (`P0002 not_found`) | Rejected (`P0002 not_found`) |
| **Unauthenticated** | Redirect `/sign-in` | Redirect `/sign-in` | Rejected (`unauthenticated`) | Rejected (`unauthenticated`) |

### Security Invariants Enforced Independently in Fixture Repository
1. **No self-promotion or self-modification:** Any attempt by a caller to change their own role or promote themselves (including `owner` self-demotion) is rejected (`business_rule`, or `42501 unauthorised` for non-owners).
2. **Active-owner & last-owner protection:** Active `owner` records (including co-owners in multi-owner stores) cannot be demoted via `seller_staff_set_role` or removed via `seller_staff_remove` (`LAST_OWNER_PROTECTED`).
3. **No unauthorized ownership transfer:** Inviting with role `'owner'` or setting a member's role to `'owner'` is rejected (`OWNERSHIP_TRANSFER_UNSUPPORTED`).
4. **Invitation token security:**
   - Fixture generates an opaque synthetic token (`myoon_inv_...`) on creation, computes SHA-256 `tokenHash`, and stores **only `tokenHash`** inside backend invitation records.
   - `getTeam` (`seller_staff_list`) never returns raw tokens, `tokenHash`, or partial bearer token suffixes (`tokenPreviewHint` removed).
   - Synthetic invite URLs deliver `#storeId=...&token=...` via URL fragment, scrubbed immediately on mount (`pending-invite-intent.ts`) and kept in memory only across `/sign-in` redirects (zero browser storage persistence).
   - Default TTL is 7 days; expired pending invitations dynamically evaluate as `'expired'` once `now >= expiresAt` and cannot be accepted or revoked.
   - Single-use & constant-information binding checks: `seller_staff_accept_invite` authenticates first, matches `tokenHash` before store-status/suspension checks, verifies `caller.email` *before* cross-store/suspension errors, and emits generic error messages without leaking target email or store existence.
5. **Duplicate pending invite prevention:** At most one active non-expired `'pending'` invitation per `(storeId, normalizedEmail)` (`conflict` `DUPLICATE_PENDING_INVITE`). Revoked or expired invites allow re-inviting cleanly.
6. **Idempotency & Concurrency:** Canonical payload fingerprints include `expectedRevision`; concurrent in-flight requests sharing `(storeId, actorUserId, op, requestId)` are serialized/deduplicated, while mismatched replays fail with `IDEMPOTENCY_KEY_REUSED` (`23505`). Stale `expectedRevision` returns `conflict` (`REVISION_MISMATCH`) while keeping active modal inputs and conflict alerts mounted across background refetches.
7. **Synthetic Data Compliance (`scan-bundle.mjs`):** All emails strictly use `.invalid` (e.g. `asha.manager@fixture.invalid`), zero Indian mobile numbers, zero real tokens/keys.

---

## 5. UI Architecture & Responsive Plan (`/s/:storeId/team`)
- **Route & Chunking:** Lazy-loaded `TeamPage` at `/s/:storeId/team` in `seller_portal/src/app/lazy-routes.tsx` & `routes.tsx`; `nav-items.ts` sets `requires: 'team.view'`.
- **Page Structure:**
  1. `PageHeader` with store context and primary action (`Invite team member`, visible only when `can('team.manage')`).
  2. Status / Role Alert Strips:
     - Suspended store alert (read-only notice for owner/manager).
     - Manager read-only info alert (`Manager view — you can view current team members and invitation status, while invitations and role changes require the store owner`).
     - Permission denied gate (`<PermissionDeniedState what="team management" storePath={basePath} />`) if `!can('team.view')` (preserves S1A `staff` copy `'Your role cannot open team management'`).
  3. **Current Team Panel:** Desktop semantic `DataTable` collapsing seamlessly to stacked mobile cards (`<640px`, container query + dedicated team CSS tokens), showing Member (display name + synthetic `.invalid` email + `You` badge), Role badge (`Owner` / `Manager` / `Staff`), Joined timestamp, and Permitted Actions (`Change role` `Manager <-> Staff` or `Revoke access`, strictly omitted/disabled on `Owner` and read-only views). Includes inline/confirm step before removing access.
  4. **Invitations Panel:** Status filter tabs (`All`, `Pending`, `Accepted`, `Expired`, `Revoked`), desktop/mobile list of invitations with email, invited role, status badge, expiry timestamp, inviter, and `Revoke invite` button for active `'pending'` invitations (when `can('team.manage')`).
  5. **One-time Invite Link Preview Banner + `InviteMemberModal`:** Focus-managed accessible modal (`useDialogFocus`) with email input, role radio/select (`Staff` or `Manager` — explicitly noting Owner role cannot be invited), conflict/validation banners, and upon success an accessible preview box displaying the synthetic one-time fixture invite token/URL + warning that it is shown once and never mailed. Also includes a clean **Verify / Accept Invite (Fixture Preview)** modal/drawer trigger or testable action when signed in as an invited account so single-use/expiry/wrong-store/wrong-account flows are testable end-to-end without leaving fixtures.
  6. **Recent Team Activity (Audit Log) Panel:** Displays immutable fixture audit entries (`team.invite_created`, `team.invite_revoked`, `team.invite_accepted`, `team.role_changed`, `team.member_removed`) with actor name, timestamp, and summary.
  7. **Cache Isolation:** Query keys in `queryKeys.team(userId, storeId)` scope strictly by `session.userId` and `storeId`. Mutations invalidate `queryKeys.team(userId, storeId)` and `queryKeys.sellerContext(userId)` (so store switcher / active memberships stay synchronized).

---

## 6. Verification Plan
- **Contracts (`@myoon/contracts`):** Expand `roles.test.ts` + add `team.test.ts` testing Zod schemas, email normalization, token hashing, `team.view` vs `team.manage`, suspended read-only behavior, and RPC catalog registration.
- **Fixtures (`team.test.ts`):** Test all authorization permutations (`owner`, `manager`, `staff`, `suspended`, `pending`, `foreign`, `unauthenticated`), self-promotion guard, last-owner protection, ownership-transfer refusal, duplicate pending invite conflict, token hashing, single-use, expiration, cross-store & email-mismatch acceptance rejection, idempotency replay & payload mismatch, CAS revision conflicts, and audit logging.
- **Components (`team.test.tsx` & `app.test.tsx`):** Test owner CRUD flows, manager read-only UI, staff denied state, empty/loading/error fixture scenarios, mobile/desktop responsive states.
- **E2E, Accessibility & Screenshots (`e2e/team.spec.ts`, `e2e/a11y.spec.ts`, `e2e/navigation.spec.ts`, `e2e/screenshots-team.spec.ts`):** Full Playwright verification across Desktop (`1280px`), Tablet (`768px`), and Phone (`360px`), Axe WCAG 2.1 AA scans, bundle scan (`scan:bundle`), and screenshots in `docs/screenshots/s1b4b1/`.
