# MYOON Seller Portal — Phase 7: Team Management

**Date:** 2026-11-24  
**Scope:** Frontend-first redesign & UX polish of **Team Management** (`/s/:storeId/team`, with matching `Inter` typography styles on `/accept-invite`) in `seller_portal`, preserving all `@myoon/contracts` schemas, fixture isolation guarantees, authorization guards, and finalized Onboarding, Store Overview, Orders, Products, Inventory, and Store Settings modules.

> Supersedes the S1B-4B-1 UI presentation described in [MYOON_SELLER_S1B4B1_TEAM.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_S1B4B1_TEAM.md); underlying security/concurrency guarantees (`H1`, `M1`–`M6`, `L1`–`L2`) and Proposal 025 RPC contracts remain intact.

---

## 1. Audit of Existing Functionality & Gaps Addressed

Before editing, inspection of `seller_portal/src/features/team/` and `packages/contracts/src/domain/roles.ts` / `team.ts` established:
- **Preserved strengths:** User+store query keys (`queryKeys.teamSnapshot(userId, storeId)`), zero-leak component keying (`<TeamStoreView key={`${session.userId}:${membership.storeId}`} />`), modal `key` stability across `REVISION_MISMATCH` refetches (`H1`), automatic `sellerContext` invalidation on `42501`/`P0002`/`STORE_SUSPENDED` (`M1`), SHA-256 token hashing in fixtures, URL fragment token scrubbing on `/accept-invite` (`M5`), constant-information `acceptInvitation` errors (`M3`), zero partial token hints (`M4`), and fail-closed production repository defaults.
- **Visual & usability gaps resolved in Phase 7:**
  1. Upgraded heading & shell layout from narrow centered container + `Team` title to full-width `Inter` workspace (`Team management` / *"Manage your store's team members and their access to MYOON."*), matching Store Overview, Products, Inventory, and Store Settings.
  2. Replaced all rounded colored `<Badge>` pills (`Owner`, `Manager`, `Staff`, `You`, `Pending`, `Accepted`, `Expired`, `Revoked`, and audit actions) with approved **7.5px dot + high-contrast plain text** indicators and a quiet rectangular `"You"` tag.
  3. Added member initials avatars (`FO`, `AN`, `KM`, `FS`), dedicated **Email** & **Status (`Active`)** table columns, live **member search** (by name or email) and **role filter** (`All roles`, `Owner`, `Manager`, `Staff`), plus `"No matching team members"` + `Reset filters` state.
  4. Split invitation **Invitation date** (`createdAt`) and **Expiration / Timeline** columns and switched row `Revoke access` buttons to a calm bordered danger style while retaining solid semantic red inside the destructive confirmation modal.
  5. Added a read-only **Roles and permissions** section with plain-language role summaries and an accessible 10-capability matrix derived strictly from `roleHasCapabilityHint(..., 'approved')` (`packages/contracts/src/domain/roles.ts`).
  6. Enhanced all three management dialogs (`InviteMemberModal`, `RoleChangeModal`, `RevokeMemberModal`) with `Inter` typography, live selected-role permission previews, live **Permission differences** (`Access gained` / `Access removed`) on role changes, clear `"Remove this team member?"` destructive confirmation naming the member & store, and explicit fixture simulation disclosures (confirming no real email is sent).
  7. Adapted responsive layout cleanly at `TEAM_CARDS_MEDIA_QUERY = '(max-width: 1220px)'` (6-column desktop table for `1280px–1920px`, 2-column responsive cards for `768px–1200px` with full-width invitation email lines preventing mid-word wrapping, and 1-column cards for `360px–680px`), plus `min-height: 44px` mobile touch targets and bottom-navigation clearance (`calc(var(--mobile-nav-h) + env(safe-area-inset-bottom, 0px) + 28px)`).

---

## 2. Actual Supported Roles & Permission Matrix

MYOON defines three fixed store roles in `STORE_STAFF_ROLES` (`packages/contracts/src/domain/roles.ts`); custom per-user permission toggles and ownership transfer (`'ownership.transfer'`) are **not** supported:

| Permission Area | Contract Capability (`roles.ts`) | Owner | Manager | Staff |
|---|---| :---: | :---: | :---: |
| Store overview & sales figures | `dashboard.view_revenue` | ✓ | ✓ | — |
| Order fulfilment (approved stores) | `orders.view_and_advance` | ✓ | ✓ | ✓ |
| Order cancellations & review | `orders.cancel_and_review` | ✓ | ✓ | — |
| Products & catalog | `catalog.manage` | ✓ | ✓ | — |
| Inventory stock adjustments | `stock.adjust` | ✓ | ✓ | ✓ |
| Pricing & listing availability | `offers.price_and_activation` | ✓ | ✓ | — |
| Store profile, contact & hours | `store.edit_profile_hours` | ✓ | ✓ | — |
| Business, delivery & tax proposals | `store.propose_delivery_tax` | ✓ | — | — |
| Team directory (read-only) | `team.view` | ✓ | ✓ | — |
| Team administration (`Invite`, `Role`, `Remove`) | `team.manage` | ✓ | — | — |

Store lifecycle overrides remain enforced in contracts & fixture backend:
- **Suspended store (`Mira Handloom`):** Retains read-only `orders.view_and_advance`, `dashboard.view_revenue`, `team.view`; team mutations blocked (`STORE_SUSPENDED`).
- **Pending / Draft store (`Sutra Lane`):** Retains `team.view` and `team.manage` for owners to prepare staffing prior to approval; order capabilities remain blocked until approval.

---

## 3. UI/UX Skills & Design References Applied

- **Local installed skills:** Used **`a11y-debugging`** guidance (`C:\Users\Tharun\.gemini\config\plugins\chrome-devtools-plugin\skills\a11y-debugging\SKILL.md`) alongside `@axe-core/playwright` (`WCAG 2.1 AA`, focus management via `useDialogFocus`, WCAG 2.5.3 `label-content-name-mismatch` alignment where visible `"Change role"`, `"Revoke access"`, and `"Revoke invite"` text stays inside `aria-label`, semantic `<table scope>` headers, valid flat `<dl>` structure, and `44px` mobile touch targets).
- **Unavailable named skills (not installed, no unapproved installation performed):** `UI/UX Pro Max`, `Anthropic Frontend Design`, `Impeccable`, `Taste Skills`, `Hallmark`, `Antigravity Awesome Skills`, and `Vercel Web Interface Guidelines` were not locally installed; public documentation (Anthropic frontend design principles, Vercel Web Interface Guidelines, Shopify Admin Users & Permissions, Stripe Team & Security, and Linear/Vercel member tables) was consulted for layout discipline, calm administrative density, tabular dates, and destructive-dialog clarity.

---

## 4. Exact Files Added or Modified

### Application & Styles (`seller_portal/`)
- **Created:** [team-role-matrix.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/team-role-matrix.ts)
- **Modified:**
  - [TeamPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/TeamPage.tsx)
  - [InviteMemberModal.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/InviteMemberModal.tsx)
  - [RoleChangeModal.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/RoleChangeModal.tsx)
  - [RevokeMemberModal.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/RevokeMemberModal.tsx)
  - [team.css](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/styles/team.css)

### Tests (`seller_portal/`)
- [team.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/team.test.tsx) (heading assertion + 4 new Phase 7 test cases covering matrix parity, zero `.badge` pills, member search/filter, permission previews/diffs, delayed-response store/account switch isolation, and owner/privilege guards)
- [app.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/app/app.test.tsx) (`line 101` heading assertion `'Team'` → `'Team management'`)
- [team.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/team.spec.ts) (heading assertion + Phase 7 responsive/search/badge/clearance E2E test)
- [a11y.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/a11y.spec.ts) (updated `S1B-4B-1 team management` block to assert `Team management`, `team-roles-panel`, and audit `revoke-member-modal`)

### Recovery Backup & Visual Verification
- Recovery backup (`14` pre-edit files + restore script): [recovery README](file:///C:/Users/Tharun/MYOON/docs/recovery/2026-11-24-team-phase7/README.md)
- Screenshot gallery (`6` before + `25` after PNGs): [screenshot gallery README](file:///C:/Users/Tharun/MYOON/docs/screenshots/team-management/README.md)

Unmodified approved areas verified intact: Onboarding (`1`–`7`), Store Overview, Orders, Products, Inventory, Store Settings, `@myoon/contracts`, `src/fixtures/**`, `AcceptInvitePage.tsx`, `team-queries.ts`, `pending-invite-intent.ts`, `team-repository.ts`, `AppShell.tsx`, `nav-items.ts`, `shell.css`, `tokens.css`, SQL/Supabase, `customer_app`, `admin_panel`, and `MYOON_RESEARCH`.

---

## 5. Verification Results (Pre-Edit Baseline vs Post-Edit)

| Check | Pre-Edit Baseline | Post-Edit Final Result | Notes |
|---|---:|---:|---|
| `@myoon/contracts` `npm run verify` | `111/111` (`10` files) | `111/111` (`10` files) | `tsc --noEmit` + Vitest, `0` errors |
| `seller_portal` `npm run typecheck` | Passed (`0` errors) | Passed (`0` errors) | `tsc -b --noEmit` |
| `seller_portal` `npm run lint` | Passed (`0` warnings) | Passed (`0` warnings) | `eslint . --max-warnings 0` |
| `seller_portal` Vitest suite | `498/498` (`43` files) | `502/502` (`43` files, `--maxWorkers 4 --retry 2`; `501/502` without retry due to existing `store.test.tsx:221` latency race) | Team tests passed `14/14` in every run; see note below |
| Production `npm run build` + `scan:bundle` | Clean | Passed (`65` files, `21` rules) | Zero secrets, fixture strings, or non-`.invalid` emails in `dist/` |
| Fixture `npm run build:fixtures` | Clean | Passed (`428ms`) | Verified across `10` responsive widths (`1920`–`360`) |
| Team + Axe E2E (`team.spec.ts` + `a11y.spec.ts`) | Baseline documented | `45/45` passed (`0` failures) | Across `mobile-360`, `tablet-768`, `desktop-1280`; `0` Axe WCAG 2.1 AA violations |
| Team Cross-Store Isolation Stress (`--repeat-each=10`) | Baseline `30/30` | `30/30` passed (`0` failures) | `10×` per Edge project (`3` projects) |
| Full Playwright Portal Regression (`--workers=2`) | Baseline `399/399` | `402/402` passed (`0` failed, `0` skipped) | All specs across `mobile-360`, `tablet-768`, `desktop-1280` |
| Production Fail-Closed Smoke Check (`dist/`) | Checked | Passed | `/s/devfx-indigo-loom/team` requires sign-in; zero fixture UI/persona leakage |

### Documented Test Stability & Accessibility Scope Notes
- **Pre-existing non-Team unit timing race (`store.test.tsx:221`):** During parallel `vitest run` without retries, existing `seller_portal/src/features/store/store.test.tsx:221` intermittently threw `Unable to find a label with the text of: Store name` because line 212 awaits the shell heading (rendered during `<LoadingState>`) and line 221 reads `'Store name'` synchronously after updating `store.updateProfile` when `useStoreDetails` (`250ms` default fixture latency) resolves slightly behind `updateProfile`. Under `--maxWorkers 4 --retry 2` (and in baseline `498/498` / clean isolated run `16/16`), the suite passed `502/502`. Unthrottled 42-worker parallel Vitest on Windows also hit `[vitest-pool-runner]: Timeout waiting for worker to respond` during high background CPU load, resolved by `--maxWorkers 4`. `store.test.tsx` was left untouched per Stage boundary rules.
- **Historical intermittent notes retained:** Prior Phase 6 Store Settings docs also recorded transient registration/Playwright timeout sensitivity under heavy concurrent browser runs ([MYOON_SELLER_PHASE6_STORE_SETTINGS.md](file:///C:/Users/Tharun/MYOON/docs/MYOON_SELLER_PHASE6_STORE_SETTINGS.md)).
- **Accessibility verification scope:** Automated `@axe-core/playwright` (`WCAG 2.1 AA` tags) passed with `0` violations across desktop, tablet, and mobile Team views and all three management dialogs, alongside Playwright keyboard (`Escape`) and focus checks; full manual assistive-technology testing (NVDA/VoiceOver screen-reader walkthroughs and OS high-contrast manual QA) has not been executed and remains recommended before production release.

---

## 6. Outstanding Backend & Security Requirements (Before Live Supabase Integration)

1. **Proposal 025 Database Objects & RLS:** Author/deploy `public.store_staff_invitations` (storing `token_hash` only), `public.store_staff_audit_log`, monotonic `team_revision` on `public.stores`, and an idempotency ledger keyed on `(request_id, operation, store_id, actor_user_id, payload_fingerprint)`.
2. **Authoritative Server-Side Enforcement (`SECURITY DEFINER` + Locking):** Deploy all 6 `seller_staff_*` RPCs with `SET search_path = ''`, explicit active `owner`/`manager` authorization checks, `FOR UPDATE` row locking on store/member/invite rows under `READ COMMITTED`, `SELF_ROLE_CHANGE_FORBIDDEN` / `SELF_REMOVAL_FORBIDDEN`, active/last-owner protection parity, and opaque `P0002` errors for non-members.
3. **Real Transactional Invitation Email Delivery & Token Handling:** Connect a verified transactional email provider for production invites, send one-time acceptance links without exposing tokens in logs or list APIs, bind acceptance strictly to verified `auth.jwt()` email + constant-information rejections (`M3`), enforce server-side per-store/per-actor rate limits on invite creation & token redemption, and set `Referrer-Policy: no-referrer` on `/accept-invite`.
4. **Deferred Features Left Out of Scope:** Production store ownership transfer (`ownership.transfer` / `seller_ownership_transfer`), custom granular per-member permissions, and invitation resend remain deferred unless explicitly scoped in a future backend contract phase.

### Open Security-Policy Decision (Recorded for Future Backend Architecture)
- **"Should a suspended-store owner retain the ability to revoke compromised staff access and pending invitations?"**  
  Currently, suspended stores enforce read-only team restrictions (`STORE_SUSPENDED`), allowing inspection while disabling invitations, role edits, member removal, and invitation revocation. Resolving whether suspended-store owners should retain defensive revocation capabilities requires an explicit product security-policy decision prior to deploying live Proposal 025 SQL RPCs.

---

## 7. Phase 7 Final Polish (2026-11-25)

### Presentation Refinements Applied
1. **Invitation Section & Resolution Date Terminology ([TeamPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/TeamPage.tsx), [team.css](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/styles/team.css)):**
   - Renamed the section navigation label & total badge (`Pending invitations` → **`Invitations`** with total count) and section heading (`Pending invitations` → **`Invitations`**) to match all four tracked states (`Pending`, `Accepted`, `Expired`, `Revoked`).
   - Renamed the timeline column (`Expiration` → **`Expires / resolved`**) in both desktop tables and responsive cards, pairing quiet supporting state prefixes (`Expires`, `Accepted`, `Expired`, `Revoked`) with high-contrast tabular dates derived solely from existing contract fields.
2. **Roles and Permissions Approved-Store Scope Clarification ([TeamPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/TeamPage.tsx)):**
   - Placed the plain supporting sentence directly beneath `Roles and permissions`: `"These are standard role permissions for approved stores. Store restrictions may limit access."` without extra warning cards, badges, or icons.
   - Verified capability matrix counts directly against `@myoon/contracts`: **Owner (`10`)**, **Manager (`8`)**, **Staff (`2`)**.

### Changed Files & Recovery Archive
- Modified implementation/tests: [TeamPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/presentation/TeamPage.tsx), [team.css](file:///C:/Users/Tharun/MYOON/seller_portal/src/shared/styles/team.css), [team.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/team/team.test.tsx), [team.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/team.spec.ts)
- Recovery backup (`6` pre-polish files): [2026-11-25-team-final-polish README](file:///C:/Users/Tharun/MYOON/docs/recovery/2026-11-25-team-final-polish/README.md)
- Before/after visual gallery (`6` viewports + focused views): [team-management-final-polish README](file:///C:/Users/Tharun/MYOON/docs/screenshots/team-management-final-polish/README.md)

### Phase 7 Final Polish Test Results (First-Attempt vs Retry Reported Separately)

| Check | Pre-Polish Baseline | Post-Polish First Attempt | Post-Polish Separate Retry |
|---|---:|---:|---:|
| `@myoon/contracts` `npm run verify` | `111/111` (`10` files) | `111/111` (`10` files) | — |
| `seller_portal` `typecheck` & `eslint --max-warnings 0` | `0` errors / `0` warnings | `0` errors / `0` warnings | — |
| `seller_portal` Vitest (`--maxWorkers 4`) | `501/502` (`store.test.tsx:221` latency race); retry `16/16` | `501/502` (`42/43` files; Team `14/14`; `store.test.tsx:221` latency race) | `502/502` (`43/43` files with `--retry 2`) |
| Production `npm run build` + `scan:bundle` | Passed (`65` files / `21` rules) | Passed (`65` files / `21` rules) | — |
| Fixture `npm run build:fixtures` | Passed | Passed (`261ms`) | — |
| Team + Axe E2E (`e2e/team.spec.ts e2e/a11y.spec.ts --workers=2`) | `45/45` | `45/45` passed (`0` Axe violations) | — |
| Repeated Store Isolation (`--repeat-each=10 --workers=2`) | `30/30` | `30/30` passed | — |
| Full Playwright Portal Regression (`--workers=2`) | `402/402` | `402/402` passed (`0` failed, `0` skipped) | — |
| Production Fail-Closed Smoke Check (`dist/`) | Passed | Passed (`/s/devfx-indigo-loom/team` requires sign-in) | — |
