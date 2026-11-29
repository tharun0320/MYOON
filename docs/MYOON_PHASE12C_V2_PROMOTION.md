# MYOON Seller Portal — Phase 12C: Approved V2 Promotion

**Date:** 2026-11-26.
**Status:** the promotion is **complete and verified**. `C:\Users\Tharun\MYOON` is again the primary development workspace and now runs the approved Direction A ("Refined Enterprise") Seller Portal. **Phase 13 (Final Frontend Stabilization) has not started**; it waits for owner approval.

## Summary

- **Backups first.** Before any file was copied, two backups were made and test-restored with every file matched: a fresh V1 baseline (1,861 files) and a complete V2 candidate (1,153 files). The earlier V1 (2,174 files) and V2 pilot (636 files) archives are untouched and re-verified.
- **Controlled copy.** A promotion manifest compared every seller-website file in both workspaces:
  - **33 copied:** 31 replaced and 2 added.
  - **12 excluded:** V2-only design tools and config.
  - **344 identical:** left alone.
  - **0 conflicts.**

  Each copied file was checked against its expected SHA-256. `seller_portal/src` in MYOON is now byte-identical to the approved V2.
- **Verification inside MYOON, first attempt:**
  - Contracts 111/111.
  - Playwright **472 passed, 2 intentional skips, 0 failed**, including 36 shared axe tests, all 201 tests in the 11 axe-using specs, and 45/45 isolation tests.
  - TypeScript, ESLint, the production build, the fixture build and the bundle scan all pass.
  - Unit 591/592. The one failure is the documented Store Settings 250 ms race; the full-suite rerun gave **592/592**.
- **Visual check.** The promoted app was captured from MYOON's own production fixture build and compared with the approved V2 build, back to back:

| Screens | Pixel-identical | Differences |
|---|---|---|
| 50 (10 modules × 5 viewports) | 49 | One transient 0.04% capture artifact; re-captured twice: 0.001%, then 0% |
| 20 onboarding screens | 20 | None |
| 6 dialog and ticket screens | 5 | Only the fixture ticket's load-time timestamp |

- **Unchanged:** no contracts, SQL, Supabase, backend, dependencies, other apps or Git state changed. MYOON_UI_V2 and all recovery archives are kept.

## 1. Verified fresh V1 backup

`docs/recovery/phase12c-pre-v2-promotion/v1-final-pre-promotion/`, **"MYOON V1 — Final Pre-Promotion Baseline"**:

| Item | Value |
|---|---|
| Snapshot | `source/` |
| ZIP | `MYOON_V1_Final_Pre-Promotion_Baseline.zip`, SHA-256 `04a46bb4…3d96e` |
| Integrity files | `MANIFEST.sha256`, `INVENTORY.csv` |
| Files | 1,861 |

**What it covers:** root manifests and lockfile, `.claude/launch.json`, `packages/contracts/`, all of `seller_portal/` (source, tests, public assets, fonts, configuration, `.env.example`), and `docs/`.

**What it leaves out, and why:**
- `docs/recovery/`, so archives aren't nested. The earlier archives stay in place.
- The two Phase 12 screenshot galleries, which are in the V2 snapshot.
- `node_modules`, build output, and `.env*` other than `.env.example`. No credentials exist.

**Pre-check:** before the backup, every non-doc file in MYOON was compared against the Phase 12 V1 manifest. The only difference was the preview entries I had added to `.claude/launch.json`, and there were no new files. Nothing unexpected was found, so nothing had to be stopped or reported as a conflict.

**Restore test:** the ZIP was extracted with `tar.exe` into an isolated folder. 1,861 / 1,861 files matched, with none missing or extra.

## 2. Verified complete V2 backup

`docs/recovery/phase12c-pre-v2-promotion/v2-approved-candidate/`, **"MYOON V2 — Approved Candidate"**:

| Item | Value |
|---|---|
| ZIP | `MYOON_V2_Approved_Candidate.zip`, SHA-256 `701f6788…28eb1` |
| Files | 1,153 |

**What it covers:**
- root manifests and lockfile, and contracts;
- all of `seller_portal/`, with PRODUCT.md, DESIGN.md, the Impeccable config and the design-workspace scripts;
- the installed Impeccable skill and the CLI pin;
- `phase12/` (detector output, verification logs, notes);
- both Phase 12 reports and both Phase 12 screenshot galleries.

**Restore test:** 1,153 / 1,153 files matched.

**Earlier archives re-verified:**
- `phase12-pre-impeccable-v1`: ZIP OK, 2,174-file manifest.
- `phase12b-v2-approved-pilot`: ZIP OK, 636-file manifest.

## 3. Promotion file manifest

The full machine-readable manifest is `docs/recovery/phase12c-pre-v2-promotion/promotion-manifest.json`. For every file it records the action, the reason, the source SHA-256, the destination SHA-256 before, and the expected SHA-256 after. The copy result, with 0 post-copy mismatches, is in `promotion-result.json`. Both scripts are alongside them.

`apply-promotion.mjs` re-hashes every destination file before copying and refuses to run if anything drifted since the manifest was built. Nothing had.

| Action | Count | Files |
|---|---|---|
| **Replace** (approved application changes) | 30 | See section 4 |
| **Replace** (approved test-copy change) | 1 | `seller_portal/e2e/orders.spec.ts`: three "Ready for dispatch" wording assertions |
| **Add** (required design documentation) | 2 | `seller_portal/PRODUCT.md`, `seller_portal/DESIGN.md` |
| **Exclude** (stays in MYOON_UI_V2) | 12 | `seller_portal/.impeccable/config.json` (Impeccable tool configuration) and 11 design-workspace scripts in `seller_portal/scripts/`: capture, measurement, rendered-detector, keyboard-check, token and PDF tools. None is part of the app, the build or the test suite |
| **Unchanged** | 344 | Everything else in `seller_portal/`, `packages/contracts/`, the root manifests and lockfile, `.env.example`, Vite, ESLint, TypeScript and Playwright configuration, and `scripts/scan-bundle.mjs` |
| **Conflict** | **0** | |

**Configuration and environment:**
- `package.json`, `seller_portal/package.json`, `package-lock.json` and `.env.example` are byte-identical in both workspaces. MYOON has no `.env` files.
- No dependency, credential, build output, cache, dev-server configuration, Impeccable install or hook was copied.
- Live mode and hooks stay disabled; there is no Impeccable installation in MYOON at all.

## 4. Exact changed files in MYOON

**30 replaced under `seller_portal/src`:**
- **Guards and layout:** `app/guards/RequireSession.tsx`, `app/guards/StoreScope.tsx`, `app/layout/CenteredLayout.tsx`
- **Analytics:** `features/analytics/presentation/AnalyticsPage.tsx`, `analytics.css`
- **Sign-in:** `features/auth/presentation/SignInPage.tsx`
- **Overview:** `features/dashboard/presentation/DashboardPage.tsx`
- **Inventory:** `features/inventory/presentation/InventoryListPage.tsx`, `InventoryListPage.test.tsx` (copy assertions)
- **Orders:** `features/orders/presentation/OrderDetailPage.tsx`, `OrderListPage.tsx`, `order-labels.ts`
- **Payments:** `features/payments/presentation/PaymentsPage.tsx`, `SettlementDetailPage.tsx`
- **Products:** `features/products/presentation/ProductDetailPage.tsx`, `ProductListPage.tsx`, `product-labels.ts`, `features/products/products.test.tsx` (copy assertion)
- **Support:** `features/support/presentation/HelpCenter.tsx`, `support.css`
- **Shared styles:** `shared/styles/components.css`, `dashboard.css`, `inventory.css`, `orders.css`, `payments.css`, `products.css`, `shell.css`, `store.css`, `team.css`
- **Shared UI:** `shared/ui/States.tsx`

**Plus:** `seller_portal/e2e/orders.spec.ts` (replaced), and `seller_portal/PRODUCT.md` and `seller_portal/DESIGN.md` (added).

**Tooling outside the app:** `.claude/launch.json`. The Phase 12 preview entry was renamed from `phase12-v1-preview` to **`myoon-seller-portal-preview`** because it now serves the promoted MYOON build.

These are exactly the files on the Phase 12B changed-files register. The full source diff is `MYOON_UI_V2/phase12/v1-to-v2-source-12b.diff`.

## 5. Functional-parity report

| Module | Evidence, in MYOON after promotion |
|---|---|
| Authentication and onboarding | Sign-in, register, guards and redirect specs pass. All 20 onboarding captures are pixel-identical to the approved V2. V2 itself matched approved V1 everywhere except the sign-in wording "Run your store on MYOON". The legacy `/apply` form is unchanged |
| Store Overview | Dashboard spec passes, including the chart axis labels not overlapping at 360px |
| Orders and Order Details | Orders specs pass, including store and account switching, the confirm, pack and handover flows, and "Ready for dispatch" |
| Products | Products specs pass, including the 14px table at 1280 and cards at 1200, 1100 and 1024 |
| Inventory and Pricing | Inventory and review-fix specs pass, including store and account switching and stock adjustment |
| Store Settings | Phase 6 settings specs pass. The unit race is unchanged and documented |
| Team | Team specs pass, including invitation token scrubbing, cross-store isolation and manager/staff/suspended rules |
| Payments and Settlements | Payments specs pass, including Owner-only access, suspended read-only and the 10-viewport responsive matrix |
| Analytics | Analytics specs pass, including role access, delayed-result isolation, money-value fit and axe |
| Help & Support | Support specs pass, including audience and privacy, reference validation, isolation and axe |

**Also unchanged:**
- **Integrity rules:** authorisation, store isolation, repositories, query scoping, idempotency, revision handling and production fail-closed behaviour.
- **Deferred work:** Returns and Refunds is still deferred, and all 40 business-policy decisions remain pending.

**Accessibility coverage** (three different measures; they are not interchangeable counts):

| Measure | Count | Result |
|---|---|---|
| Shared axe tests in `a11y.spec.ts` | 12 tests × 3 viewport projects = **36** | All passed |
| Phase 11's "54 axe scans" | 36 shared + 3 Analytics + 15 Support axe *analyses* (5 Support call sites × 3 projects) | All passed: the Analytics axe test 3/3 and both Support axe tests 6/6 |
| Tests in the 11 specs that call axe anywhere | **201** | All passed. This counts whole tests, many of which also check non-accessibility behaviour |

## 6. Post-promotion test results (run in `C:\Users\Tharun\MYOON`)

| Check | First attempt | Rerun |
|---|---|---|
| Contracts typecheck and tests | Pass, **111/111** | — |
| TypeScript (`tsc -b --noEmit`) | **0 errors** | — |
| ESLint (`--max-warnings 0`) | **0 warnings** | — |
| Portal unit tests | 591/592. The only failure is `store.test.tsx › REVISION_MISMATCH conflict` (documented 250ms race) | **592/592**, full suite |
| Production build | Pass | — |
| Bundle security scan | Pass, 78 files against 21 rules | — |
| Fixture build | Pass | — |
| Full Playwright (Edge, 360/768/1280) | **472 passed, 2 intentional skips, 0 failed** (11.7 min) | — |
| Store, account and data isolation tests | **45/45** | — |

**About the race:**
- In isolation, `store.test.tsx` failed 2 of 3 times. That matches the V1 baseline (also 2 of 3), so it is the existing race, not a promotion regression.
- No test was weakened or retried.
- Logs are in `docs/recovery/phase12c-pre-v2-promotion/verification/`.

**Build output:** MYOON's `dist/` is byte-for-byte the same size as V2's: 1,449,240 B, main CSS 111,462 B, main JS 262,493 B.

## 7. Visual comparison

`docs/screenshots/phase12c-promotion/` holds the evidence. All captures are full-page, in Edge, with the same owner persona, store, routes and default filters.

**Promoted vs candidate:**
- **Promoted:** MYOON's production fixture build, on `myoon-seller-portal-preview`, port 5301.
- **Candidate:** the V2 production fixture build, on `phase12-v2-preview`, port 5303.
- **Pages:** Overview, Orders, Order Details, Products, Inventory, Payments, Analytics, Store hours, Team and Support, at 1440, 1280, 1024, 390 and 360.
- **Result:** 49 / 50 identical. The 50th (Orders at 1024, 0.04%) matched on re-capture (0.001%, then 0%), so it was a transient rendering artifact. Results are in `promoted-vs-v2.json`.
- **No horizontal page overflow** on either build at any viewport.

**Dialogs and ticket:** Team invite, Payments breakdown and the support ticket at 1440 and 390 are identical. The exception is the ticket's own "Created … 1:17 pm" timestamp, which fixture tickets set at load time.

**Onboarding:** 10 screens × 2 viewports are identical between the promoted app and V2 (`onboarding/onboarding-diff.json`).

**Points the brief asked about specifically:**

| Point | Result |
|---|---|
| Products row actions at 1280px | Match V2; no in-panel scroll (cards below 1280) |
| Orders and Payments table widths | Match V2 |
| Analytics money values | Identical |
| Overview chart labels at 360px | Identical; the e2e overlap check passes |
| Team invitations | Identical |
| Support tickets | Identical |
| Mobile navigation | Identical in the 390/360 captures; the navigation and More-sheet e2e tests pass |

**Launch commands now:**
- `myoon-seller-portal` (dev, 5174), `myoon-seller-portal-alt` (dev, 5184) and `myoon-seller-portal-preview` (preview, 5301) all run `C:\Users\Tharun\MYOON\seller_portal`.
- `phase12-v2-dev` and `phase12-v2-preview` still point at MYOON_UI_V2, kept for reference and rollback comparison.

## 8. Restoration instructions

Full steps are in `docs/recovery/phase12c-pre-v2-promotion/README.md`:
- **Quick rollback:** put back only the 33 promoted files (31 restored from the V1 snapshot, 2 removed), driven by `promotion-result.json`.
- **Full restore:** of either backup into a separate folder, with manifest verification.

The earlier archives keep their own README restore steps.

## 9. Remaining limitations

- **Backend:** not connected. Fixture builds only, so the portal is **not production-ready**.
- **Store Settings 250ms race:** still intermittent (Phase 13, Priority 1).
- **Inventory "data-state switch" test:** timed out once under load in Phase 12B (Phase 13, Priority 1).
- **Accessibility:** automated axe and the scripted keyboard and reflow checks are not a WCAG audit. No manual screen-reader pass has been done.
- **Legacy `/apply` form:** still says "boutique", because its step titles come from the shared contracts. Left unchanged on purpose.
- **Phase 12B critique findings** that need new functionality, recorded and not built: lead the Overview with the action queue, a "Cancel requested" Orders filter, bulk confirm, Inventory variant collapse, and a Payments placeholder-column decision that depends on finance policy.
- **Impeccable:** the skill, its design-workspace scripts and its config live only in `C:\Users\Tharun\MYOON_UI_V2`. MYOON has no Impeccable installation, hooks or Live Mode.

## 10. Phase 13 — Final Frontend Stabilization: task register (not started)

| # | Priority | Task | Done when |
|---|---|---|---|
| 1.1 | P1 Engineering stability | Investigate and fix the Store Settings 250ms fixture-latency race (`store.test.tsx › REVISION_MISMATCH conflict`) | 10 consecutive isolated runs and 3 full runs pass, without longer timeouts that hide a real race |
| 1.2 | P1 | Investigate the intermittent Inventory "data-state switch" test timeout (lazy editor under load) | Deterministic wait on the real UI condition; passes under parallel load |
| 1.3 | P1 | Make asynchronous tests deterministic: fake timers or controllable fixture latency, `findBy` over fixed waits, no reliance on wall-clock minutes | Audit list of timing-sensitive tests, each fixed or justified |
| 1.4 | P1 | Review production fixture exclusion (build guard, bundle-scan rules, `--mode fixtures` paths) | Documented review; bundle scan extended if gaps are found |
| 1.5 | P1 | Audit authorisation and data isolation (route guards, capability checks, query keys, store and account switching, direct-route access) | Written audit; any gap gets a failing test first |
| 2.1 | P2 Mobile usability | Move secondary list filters into an accessible "Filters" disclosure on phones | Active-filter count is visible; reset still works; 44px targets; keyboard and screen-reader operable |
| 2.2 | P2 | Update mobile e2e tests to open the disclosure as a user would, keeping every assertion | No assertion removed or weakened |
| 2.3 | P2 | Invite member dialog: a footer that stays visible on phones | Send and Cancel always reachable at 360px |
| 2.4 | P2 | Review the tablet navigation breakpoint at 1024px (icon rail vs full sidebar) | Decision recorded; tables measured at 1024 |
| 3.1 | P3 UI consistency | One semantic status-colour map (pipeline bars = status dots; tab selection colour) | Single source used by Overview, Orders and Analytics |
| 3.2 | P3 | Make warning KPI cells more visible where needed (value tint, not tiles) | Owner review of the Overview, Orders and Products strips |
| 3.3 | P3 | Team role-column layout at 1024 (no orphaned "Staff" column) | No single-item rows at 1024–1279 |
| 3.4 | P3 | Support ticket detail: back link and header width matching other detail pages | Same header pattern as Order and Product details |
| 3.5 | P3 | Remove developer-sounding wording ("Team revision v4", "not active in this frontend build") without hiding fixture limits | Copy review; fixture disclosures remain |
| 4.1 | P4 Accessibility | Manual screen-reader testing (NVDA + Edge) of the 10 modules and the key dialogs | Findings logged, P0 and P1 fixed |
| 4.2 | P4 | Keyboard and focus review, including segment-level focus in time inputs | Written pass and fail per page |
| 4.3 | P4 | Zoom and reflow (200% and 400%, text-only zoom) | No loss of content or function |
| 4.4 | P4 | Contrast verification of all text, icons and focus indicators | Measured table; anything below the minimum fixed |
| 4.5 | P4 | Accessible alternatives for charts and tables (data tables or summaries for the Overview and Analytics charts) | Every chart has an equivalent text alternative |

No business features are part of Phase 13. Features found during it are recorded for separate approval.

## 11. Boundaries kept

- No redesign, application rebuild, feature additions or removals.
- No contract, SQL, Supabase or backend changes, and no Returns and Refunds work.
- No Customer App, Admin Panel or Delivery Partner App changes.
- No new dependencies, no Git commits or pushes.
- No archive removed, and MYOON_UI_V2 is kept intact.
