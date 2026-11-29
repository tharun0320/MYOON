# MYOON Seller Portal — Phase 12B: Impeccable Full Frontend Design Rollout

**Date:** 2026-11-26.
**Status:** the rollout is complete in the candidate workspace and **waiting for owner approval**. V2 has **not** been promoted into `C:\Users\Tharun\MYOON`, and final frontend stabilisation has not started.

| | Location |
|---|---|
| V1 (approved, unchanged) | `C:\Users\Tharun\MYOON` |
| V2 (candidate) | `C:\Users\Tharun\MYOON_UI_V2` |
| V1 backup (kept, re-verified) | `docs/recovery/phase12-pre-impeccable-v1/` |
| V2 approved-pilot backup (new) | `docs/recovery/phase12b-v2-approved-pilot/` |
| Gallery, PDF, onboarding review, background study | `docs/screenshots/impeccable-full-rollout/` |
| Full comparison PDF | `docs/screenshots/impeccable-full-rollout/MYOON-V1-V2-Full-Design-Comparison.pdf` |
| PRODUCT.md, DESIGN.md, Impeccable config | `MYOON_UI_V2/seller_portal/` |
| Detector JSON, token classification, verification logs, full source diff | `MYOON_UI_V2/phase12/` |

## Summary

- Direction A ("Refined Enterprise") now covers the whole store workspace:
  - **Pilot pages, refined:** Overview, Orders and Order Details, Products and Product Details.
  - **Rolled out:** Inventory and Pricing, Payments and Settlements, Analytics, Store settings, Team and Help & Support.
- **The work area is now #F0F2F8**, chosen over #F8F8FC after a side-by-side browser comparison. It doubles panel separation (1.06:1 → 1.12:1).
- **Wording is standardised.** Ready for dispatch, store, Changes requested, Request changes, and no abbreviations. Status enums, contract values and order transitions are unchanged.
- **Measured gains:**
  - **Tables:** the Payments ledger is 14–20% shorter and fits at every desktop width. Products is 26% shorter at 1440 px.
  - **Phones:** the first record comes 68–305 px sooner on 4 of 6 list pages; Team and Support are unchanged.
  - **Fonts:** store pages download 1 font file instead of 4.
  - **Off-token values:** 205 → 65. The rest are approved onboarding, semantic colours or deliberate exceptions.
  - **Rendered detector findings:** 22 → 9 at 1440 and 36 → 15 on phones (rollout pages).
- **Final regression (run 5, on the final code):**
  - Playwright: 472 passed, 2 intentional skips, 0 failed.
  - Unit: 592/592.
  - Contracts: 111/111.
  - TypeScript, ESLint, both builds and the bundle scan pass.
- **First attempts are reported separately** in section 14, including one failure caused by this work and fixed, and two flakes.
- **Independent critique:** V1 25/40, V2 28/40. The one regression it found (Products row actions cut off at 1280px) was fixed and re-verified. See section 10.
- **Unchanged:** no business logic, contracts, SQL/Supabase, dependencies, onboarding design, other apps or Git state.

## 1. Verified V2 pilot recovery backup

`docs/recovery/phase12b-v2-approved-pilot/` holds "MYOON V2 — Approved Impeccable Pilot":

- **Snapshot:** `source/`, 636 files.
- **ZIP:** `MYOON_V2_Approved_Impeccable_Pilot.zip`, SHA-256 `34273d16…5b26`.
- **Integrity files:** `MANIFEST.sha256` (per file) and `INVENTORY.csv`.
- **Restore steps:** in `README.md`.

**What it contains:** source, contracts, tests, public assets and fonts, PRODUCT.md and DESIGN.md, the Impeccable config, the installed skill files, the CLI pin (package and lockfile), the pilot screenshot gallery, the pilot report, detector output, and the pilot and V1 verification logs.

**What it excludes:** `node_modules`, build output, the engine binary cache, and `.env*` files other than `.env.example`. No secrets exist.

**Restore test:** the ZIP was extracted with `tar.exe` into an isolated folder. All 636 files matched the manifest, with none missing or extra.

**V1 archive:** left untouched. Its ZIP checksum was re-verified (OK) and its 2,174-file manifest is intact.

## 2. Impeccable: versions, setup and how it was used

| Item | Value |
|---|---|
| CLI (npm `impeccable`, in `MYOON_UI_V2/.impeccable-tools`) | **4.10.0** (bundled engine 0.1.27) |
| Skill files (`MYOON_UI_V2/.claude/skills/impeccable/SKILL.md`) | **4.11.1** (engine 0.1.31, used by every scan in this phase) |
| Upgrades | None. Neither version was changed |
| Hooks | None. There is no `.claude/settings.json`, and the install used `--no-hooks` |
| Telemetry | Off: `DO_NOT_TRACK=1` on every call and `"telemetry": false` in `.impeccable/config.json`. `impeccable telemetry status` reports off |
| Live mode | Not used. `IMPECCABLE_LIVE_COPY_AGENT=off` was set on every call |

**Why the session wasn't moved into `MYOON_UI_V2`:** the brief asked for it so the project-local skill could be discovered. This app only moves a session's folder after the current turn ends, and skills are discovered when a session starts. Moving mid-task would not have exposed `/impeccable`. So, as in the pilot, I read and followed the installed playbooks directly and ran the engine's own CLI from inside `MYOON_UI_V2/seller_portal`.

**Playbooks applied:**

| Command | Applied to |
|---|---|
| critique | Isolated sub-agent, Assessment A, on every module |
| audit | Detector runs, keyboard checks, reflow checks |
| shape / document | DESIGN.md |
| layout | Payments ledger, Settlement statement, Products |
| typeset | The type scale |
| distill | Nested cards, icon tiles, column pairing |
| clarify | Terminology; the returned-product readiness copy; the help-search placeholder |
| adapt | Phone KPI density, 1024–1279 ledger |
| harden | Long codes and references stay on one line; unknown values stay unknown |
| extract | `.kpi-strip` on five pages |
| polish | Focus ring, placeholders, glyph tones |

**Engine commands actually run:** `context`, `detect` (source scans; rendered scans of signed-in pages attached over Edge's DevTools port, because plain URL scans only see `/sign-in`), `ignores` and `telemetry status`.

**Not used:** bolder, delight, animate and overdrive. No animation libraries were added.

**Accessibility coverage, reconciled:**
- Phase 11's "54 axe scans" were 36 shared tests (12 tests × 3 viewport projects), 3 Analytics analyses and 15 Support analyses (5 call sites × 3 projects).
- The suite also runs axe inside 8 more specs: dashboard, register, the onboarding screens and others.
- In the final run, all 201 tests in the 11 specs that call axe passed. No accessibility coverage was dropped.

## 3. PRODUCT.md and DESIGN.md

**PRODUCT.md** (`MYOON_UI_V2/seller_portal/PRODUCT.md`) is unchanged in substance. It records users, purpose, operating context, the fixed palette, Inter, anti-goals and principles.

**DESIGN.md** was rewritten for the final system:
- **Tokens:** the full colour set, including Workspace Mist, the semantic washes and lines, and the chart colours.
- **Type scale:** 11 roles, from caption at 12px to large figure at 30px.
- **Radius scale:** 4, 6, 8, 10 and pill.
- **Components:** KPI strip, tables, buttons, navigation, grouped sections and conversation.
- **Terminology table, named rules, do's and don'ts.**
- **Scope note:** approved onboarding keeps its own approved styling.

## 4. Redesigned modules

| Module | What changed (presentation only) |
|---|---|
| Shell | Workspace Mist work area (#F0F2F8). Inter for the brief "Checking your session" and "Loading your store access" screens on `/s/...` routes. Inter placeholder letters on product thumbnails. Standard focus ring on fields (already present in V1; redundant safeguard). Search placeholders at 4.5:1 or better. |
| Overview | "Open order" link is now a chevron (it opens the order; "···" dots suggested a menu). Wording comes from the shared vocabulary. |
| Orders and Order Details | "Ready for dispatch" in tabs, status, history, flash messages and errors. Chevron "open order" control. "Store" instead of "boutique" in next-step and error copy. |
| Products and Product Details | "Changes requested" in tab, status and KPI. "Request changes" button text now matches its accessible name. "+ 1 change request in review" instead of "+ 1 change req.". A product returned by MYOON says "Ready to resubmit?" and points to the review note; the submit control and its behaviour are unchanged. Cards below 1280px (was below 1201px), so the table never scrolls sideways; laptop cell padding tightened. |
| Inventory and Pricing | Five icon-tile KPI cards became the KPI strip, with sentence-case labels and amber/red glyphs on low stock and sold out. Quiet table header. SKUs never break mid-code. Availability cell has a minimum width. Old KPI layout rules fenced so the strip works at every width. |
| Payments and Settlements | KPI strip; unknown values still read "Pending MYOON policy". Ledger and settlements go from 10 to 8 columns: transaction with its order link, type with payment, settlement with its period, status with its settled date. The same applies to the Settlement statement's transactions. References never break mid-code. Quiet headers, flat cards. Owner-only access is unchanged. |
| Analytics | KPI cards became one strip. The container-query money-wrapping safeguards and all metric definitions are unchanged. Coloured top bar removed from "Inventory now"; its tinted tiles became a ruled row. Quiet table headers. Order outcomes read "Ready for dispatch". |
| Store settings | Business-hours table header is a quiet rule; flat surfaces. Forms were not split into decorative cards; the whole workflow is unchanged. |
| Team | Role summaries are hairline-divided columns (no cards inside a card). Quiet headers. The danger note lost its coloured side bar and uses the semantic wash. Search placeholder at 4.5:1 or better. Invitation token protection and all authorisation unchanged. |
| Help & Support | Help search placeholder is now "Search help topics". Conversation messages lost their coloured side bars; support replies are tinted and each message names its author. Ticket audience, privacy and reference validation unchanged. |

## 5. Exact changed files (V1 → V2)

There are 30 files under `seller_portal/src` (+894 / −582) and 1 under `seller_portal/e2e`. The full diff is in `MYOON_UI_V2/phase12/v1-to-v2-source-12b.diff`.

**Styles:**
- `shared/styles/components.css`, `dashboard.css`, `orders.css`, `products.css`, `inventory.css`, `payments.css`, `shell.css`, `store.css`, `team.css`
- `features/analytics/presentation/analytics.css`
- `features/support/presentation/support.css`

**Presentation:**
- Dashboard: `DashboardPage.tsx`
- Orders: `OrderListPage.tsx`, `OrderDetailPage.tsx`, `order-labels.ts`
- Products: `ProductListPage.tsx`, `ProductDetailPage.tsx`, `product-labels.ts`
- Inventory: `InventoryListPage.tsx`
- Payments: `PaymentsPage.tsx`, `SettlementDetailPage.tsx`
- Products card switch: `PRODUCT_CARDS_MEDIA_QUERY` in `ProductListPage.tsx`, now `max-width: 1279px` (was 1200px)
- Analytics: `AnalyticsPage.tsx`
- Support: `HelpCenter.tsx`
- Sign-in: `SignInPage.tsx`
- Shared UI: `shared/ui/States.tsx`

**Shell plumbing:** `app/layout/CenteredLayout.tsx` (new optional `workspace` flag), `app/guards/RequireSession.tsx` and `app/guards/StoreScope.tsx` (both pass that flag on store routes).

**Test copy assertions only:** `InventoryListPage.test.tsx` ("Total variants", "Changes requested"), `products.test.tsx` (tab name), and `e2e/orders.spec.ts` (three "Ready for dispatch" strings). No behaviour assertion was weakened.

**Also added:**
- **Docs and config:** DESIGN.md (rewritten) and `.impeccable/config.json`.
- **Design-workspace scripts** in `seller_portal/scripts/` (not part of the app or the test suite):
  - capture: `capture-pilot.mjs`, `capture-rollout.mjs`, `capture-onboarding.mjs`
  - measurement and checks: `measure-overflow.mjs`, `measure-first-record.mjs`, `keyboard-checks.mjs`, `detect-rendered.mjs`
  - tokens: `classify-tokens.mjs`, `consolidate-tokens.mjs`
  - PDF builders.

**Unchanged:** contracts (`diff -rq` identical), repositories, fixtures, queries, guards' logic, routes, `package.json` dependencies and the lockfile.

## 6. Design-token improvement report

**Method:** `impeccable detect src/` reports any colour, size, radius or font not on a DESIGN.md token. Each finding was classified by `scripts/classify-tokens.mjs`; the JSON is in `phase12/detector/12b-token-classification-*.json`.

| Class | Before | After |
|---|---|---|
| Genuine drift in workspace CSS | 113 | 6* |
| Near-duplicate border/tint shades | 16 | 2 |
| Semantic state and chart colours (documented in DESIGN.md) | 29 | 24 |
| Approved onboarding files (out of scope, untouched) | 42 | 30 |
| Responsive requirements (`clamp()` money and title sizes) | 3 | 1 |
| Intentional monospace for codes and SKUs | 2 | 2 |
| **Total** | **205** | **65** |

The "before" scan already includes the newly written DESIGN.md. Some approved-onboarding and semantic findings dropped only because DESIGN.md now documents their values (for example the 12px caption and the semantic washes). Those files themselves were not edited.

**How the drift was consolidated:**
- 55 off-scale literals were snapped onto the scale (radii 7/9/11/12/14px; sizes such as 1.0625rem and 1.15rem; Tailwind-style reds and ambers onto the semantic tokens). This was a one-off script, listed in `scripts/consolidate-tokens.mjs`.
- The scale itself (12–30px type, radii 4/6/8/10/999) was documented in DESIGN.md.

*\*The 6 remaining "drift" items are deliberate:*
- 11px navigation labels for the 84px tablet rail and the five-tab phone bar.
- Two 11px chart-axis label sizes (Overview, Analytics). The token pass first raised these; that made the Overview chart labels overlap at 360px in the first-attempt run, so both were restored.
- One modal backdrop colour.

**Not converted:** not every literal became a token. Component-specific values stay literal where a token would add nothing.

## 7. Terminology consistency report

| Term | Where it changed | How |
|---|---|---|
| Ready for pickup → **Ready for dispatch** | Orders tabs, status cells, filter chips, order history, success flash, "not ready" error, next-step copy, Analytics order outcomes, Overview | The portal's `ORDER_STATUS_LABELS` / `ORDER_EVENT_LABELS` in `order-labels.ts` spread the contract maps and override one key. Contract values, enums and transitions are untouched. |
| boutique → **store** | Sign-in ("Run your store on MYOON"), order next-step and error copy, the wrong-account page | Copy only |
| Changes needed → **Changes requested** | Product moderation label (tab, status, KPI), Inventory review status | `product-labels.ts` (portal) |
| + 1 change req. → **+ 1 change request in review** | Products KPI note | Copy only |
| Changes → **Request changes** | Product row button: visible text now matches its existing accessible name "Request changes for …" | Copy only |

- **"View requested changes":** no control with that meaning exists. A pending change request appears as the "Change in review" flag plus "Withdraw change request" on the detail page. Nothing was renamed there.
- **Not changed:** the legacy `/apply` form still says "boutique". Its step title "Your boutique" comes from the **shared contracts**, which this phase may not change. Renaming only its field labels would have left the form half-renamed, so it was left exactly as V1. Owner decision needed.

## 8. Before-and-after screenshots, all modules

**Galleries:** `docs/screenshots/impeccable-full-rollout/v1/` and `v2/`. Each has 20 pages and states:
- 17 pages × 10 viewports (1920, 1440, 1366, 1280, 1200, 1100, 1024, 768, 390, 360);
- 3 dialog states at 1440, 1280, 768 and 390.

**Same conditions for both:**
- production fixture builds served by `vite preview`, in Edge;
- the same persona (owner of several stores), store (Indigo Loom Studio), routes, default filters and period (7 days);
- reduced motion.

Each gallery has a `capture-report-all.json` with page height and horizontal overflow per capture. V2 is captured from its own build. Dev-server captures can differ because of CSS chunk order: a 6px "difference" on an onboarding screen turned out to be this.

**Full comparison PDF:** `MYOON-V1-V2-Full-Design-Comparison.pdf` (cover plus 56 side-by-side pages: desktop, laptop, tablet and phone, with notes for each page).

**Other evidence:**
- **Workspace background study:** `background-study/` (#F8F8FC vs #F0F2F8, real captures and sampled pixels).
- **Onboarding review:** `onboarding-review/` (V1 vs V2 captures and a pixel-diff JSON).

## 9. Responsive verification

| Check | Result |
|---|---|
| Horizontal page overflow across all 182 V2 captures (and 182 V1) | **0** |
| In-panel table overflow (Overview, Orders, Products, Order Details, 1024–1920, plus Products at 1201–1300) | **0** in V2. V1 had +27px on Orders at 1280, +2px on Products at 1440, and +41px on Products at 1201 |
| Payments ledger in-panel overflow (1200–1440) | 0 in both. V2 is 14–20% shorter |
| Reflow at 320px (400% zoom of 1280) and at 640px (200% zoom) | No horizontal page scroll on any of 10 pages, in V1 or V2 |
| Navigation | Desktop rail, 84px tablet icon rail, five-tab phone bar, More sheet and safe-area clearance all unchanged; the navigation e2e tests pass |
| Long values | Order and settlement references, SKUs and product codes never break mid-code. Money stays on one line; Analytics' clamp safeguards are unchanged. Long product names truncate with an ellipsis only where V1 already did |

**Page height, V1 → V2 (px):**

| Page | 1440 | 1280 | 390 |
|---|---|---|---|
| Payments | 1989 → 1758 | 1934 → 1770 | 6280 → 5975 |
| Settlement statement | 1398 → 1311 | 1363 → 1362 | 3126 → 3126 |
| Products | 1919 → 1428 | 1717 → 1468 | — |
| Inventory | 2332 → 2329 | — | 7857 → 7755 |

Analytics, Store settings, Team and Support are within ±1% of V1. Their changes are surface, not density.

**Phones: heading to first record (390×844, px):**

| Page | V1 | V2 | Change |
|---|---|---|---|
| Orders | 880 | 761 | −119 |
| Products | 831 | 763 | −68 |
| Inventory | 1025 | 923 | −102 |
| Payments | 1748 | 1443 | −305 |
| Team | 643 | 642 | 0 |
| Support | 1655 | 1655 | 0 |

The gains come from the compact phone KPI strip and from smaller figures and notes. No figure, warning or fixture disclosure was hidden. Collapsing filters into a disclosure on phones would save another 150–250px. It was **not** done, because the existing mobile tests drive those selects directly. See section 15.

## 10. Independent design critique

**Method.** An isolated sub-agent ran Impeccable's critique "Assessment A" on the final V1 and V2 galleries, using only the screenshots, PRODUCT.md and the rubric. It was not shown DESIGN.md, this report, the detector output or my reasoning. The detector evidence ("Assessment B") was produced separately (section 11). It reviewed every state at 1440, 1280 and 1024 and most phone captures; it did not review 360, 768, 1920 or 1100.

**Scores.** On Nielsen's ten heuristics, **V1 scored 25/40 and V2 28/40.** V2 improved on real-world match (2 → 3), consistency (2 → 3) and minimalist design (2 → 3), and tied on the other seven.

| Dimension (1–5) | V1 | V2 |
|---|---|---|
| Visual hierarchy | 3 | 3 |
| Professional appearance | 3 | 4 |
| Consistency | 2 | 3 |
| Operational usability | 3 | 3 |
| Information density | 2 | 3 |
| Originality | 2 | 2 |
| Accessibility (visible evidence) | 3 | 3 |
| Responsive quality | 3 | 3 |

The pilot-only review had scored V1 27/40 and V2 29/40. This review did not anchor on those numbers and covers every module. Its V1 baseline came out lower and its V2 gain larger (+3 instead of +2).

**The reviewer's verdict, in short:**
- **Where V2 is more refined:** the icon-chip KPI cards are gone, the Products and Payments tables are denser and easier to scan, the wording is unified, and Overview has a clearer chevron for opening an order.
- **Where it is still generic:** the structure is still interchangeable with any marketplace admin, and fashion comes through only in the product thumbnails.

**Regressions it found, and what was done:**

| Regression | Status |
|---|---|
| Products row actions cut off at 1280px (the longer "Request changes" label) | **Fixed after the review.** Measured +34px inner overflow at 1280, +14px at 1300 and +79px at 1201. V1 itself overflowed +41px at 1201. Products now switches to its card layout below 1280px (was below 1201px) and laptop cell padding is tighter. Measured 0px from 1201 to 1440. Covered by the final run. |
| The KPI strip makes the warning stat less distinct (one small amber glyph instead of a tinted tile) | Open. A deliberate trade-off; see section 15. |
| Team role columns at 1024: "Staff" sits alone on its own row | Open (P3). |
| Orders product names wrap at 1440 | Open (P3). |
| The higher-contrast placeholders could be mistaken for entered values | Open. The higher contrast is the WCAG requirement; see section 15. |
| "Boutique" still appears in the Delivery policy fixture text | Open. That is fixture data, not portal copy; the legacy /apply form is also unchanged. |

**Where V1 is better:** the reviewer named only V1's Products table at 1280, which was complete there. That is now resolved by the card switch.

Full sub-agent findings are summarised in section 15.

## 11. Impeccable detector results

| Scan | V1 | V2 final |
|---|---|---|
| Source, anti-patterns (no DESIGN.md context) | 1 (`side-tab`, team.css) | **0** |
| Source, design-system token findings | n/a (no DESIGN.md in V1) | 65 (classified in section 6) |
| Rendered pilot pages, 1440 / 390 | 10 / 14 | 6 / 6 |
| Rendered rollout pages, 1440 | 22 | **9** |
| Rendered rollout pages, 390 | 36 | **15** |

**V1 rollout findings removed in V2:**
- placeholder `low-contrast` (Inventory, Payments, Team);
- `border-accent-on-rounded` and `tiny-text` (Analytics);
- `nested-cards` (Analytics stock tiles, Team role cards);
- most `straggler` findings.

**What remains in V2:**
- **Fixture banner:** `repeating-stripes-gradient` on every page. Fixture-only and kept on purpose.
- **Image frames:** `nested-cards` on the Store profile logo and storefront image frames, which are image previews and a false positive.
- **Phone record cards:** on phones, `nested-cards` where list pages show mobile record cards inside the list panel (Inventory, Payments, Settlement, Team). V1 has the same structure.
- **Orders search field:** flagged as a nested card. It is a false positive.

Raw JSON is in `MYOON_UI_V2/phase12/detector/`.

## 12. Performance comparison

| Measure | V1 | V2 |
|---|---|---|
| Release build `dist/` | 1,444,504 B | 1,449,240 B (+4,736 B, +0.33%) |
| Main CSS | 109,247 B (18,913 gz) | 111,462 B (19,297 gz, +384 gz) |
| All CSS | 197,401 B | 201,182 B (+3,781) |
| Main JS | 262,433 B | 262,493 B (+60) |
| Fonts downloaded by a store page (Orders) | 4 (Inter, Instrument Sans ×2, Fraunces) | **1 (Inter)** |
| Rendered text in a non-Inter face on the pilot pages | about 13 elements per page | **0** |
| Dependencies and lockfile | — | Identical to V1. No new dependencies |

**Fonts:** Instrument Sans and Fraunces remain bundled because approved onboarding uses them; their usage and licences were not changed.

**Fixture exclusion:** the bundle scan passes (78 files against 21 rules). No fixture text, personas or test codes reach `dist/`.

**Rendering:** no new animation or layout work was added, and no new network requests appear in normal browsing.

## 13. Functional-parity report

**Unchanged:**
- **Access:** authentication, routes and guards (the guards only pass a styling flag), store membership, role capability checks, Owner-only Payments and the Analytics role check.
- **Data handling:** query keys and scoping, repositories and fixture adapters, idempotency and revision handling.
- **Workflows:** order lifecycle actions, product moderation, inventory operations, store settings, team invitation and token protection, finance privacy (unknown amounts are never ₹0), analytics calculations, and support-ticket audience and validation rules.
- **Safety:** production fail-closed behaviour.

**Still deferred or pending:** Returns and Refunds remains deferred, and all 40 open Returns, Finance and Support policy decisions remain pending.

**Every visible control kept its accessible name.** The one visible-text change, "Request changes", now matches its existing accessible name.

**Evidence:** the full Playwright suite passed, including:
- the 45 store, account and data-switching and isolation tests;
- Owner-only finance and suspended-store tests;
- invitation token scrubbing;
- support audience tests.

**Keyboard checks (V1 and V2 identical):**
- Every tab stop on 10 pages shows a visible focus indicator. A script flagged 7 Store hours time fields, but direct inspection shows the standard ring in both versions.
- Inventory, Payments, Team and Orders dialogs move focus inside, close on Escape and return focus to the trigger.

## 14. Complete regression results

**Fresh V2 baseline before the rollout:** the pilot's final run (`phase12/verification/pilot-final/`) — contracts 111/111, unit 592/592, Playwright 472 passed, 2 skips, 0 failed, typecheck, lint, both builds and the bundle scan all pass. No code changed between that run and the start of this phase.

| Run | Contracts | Unit | Playwright | TypeScript, ESLint, builds, scan |
|---|---|---|---|---|
| 1 (first attempt) | 111/111 | 591/592: Store Settings race | **471 passed, 1 failed**, 2 skipped. Failure: Overview chart axis labels overlapped at 360px because the token pass enlarged them. Fixed by restoring the size | Pass |
| 2 | 111/111 | **592/592** | **472 passed**, 2 skipped, 0 failed | Pass |
| 3 | 111/111 | 591/592: Inventory "data-state switch" test timed out under load (parallel browser scans). It passes 3/3 in isolation and in runs 1, 2 and 4 | **472 passed**, 2 skipped, 0 failed | Pass |
| 4 | 111/111 | 591/592: the documented Store Settings 250ms race | **472 passed**, 2 skipped, 0 failed | Pass |
| **5 (final code, after the critique fix)** | **111/111** | **592/592** | **472 passed, 2 skipped, 0 failed** (13.0 min). The 36 shared axe tests, all 201 tests in the 11 axe-using specs, and the 45 switching and isolation tests all passed | **Pass** |

Runs 1–4 were on earlier code. Run 5 includes the Settlement statement pairing and the Products card switch at 1280px.

**About the Store Settings race:**
- The test is unchanged and documented.
- It failed in 2 of 3 isolated V1 runs and in V1's fresh baseline.
- Fixing it belongs to the stabilisation work.

**Retries:** none were configured (`retries: 0`). No test was retried within a run, and none was edited to pass, apart from the 3 copy assertions above.

**Logs:** `MYOON_UI_V2/phase12/verification/12b-run1`, `12b-run2`, `12b-run3` and `12b-run4`.

## 15. Remaining issues and recommendations

**Business functionality, recorded for later approval (not built in this phase):**
1. **Lead the Overview with the action queue.** Show cancellation requests to review, orders to confirm and orders to hand over first, ahead of sales. This needs product sign-off on what counts as "next action".
2. **A "Cancel requested" filter in Orders.** The Overview links to "2 cancellation requests", but Orders cannot filter to them. A new filter is a feature.
3. **Bulk confirm and multi-select** in Orders and Inventory.
4. **Inventory density.** Collapse variant rows by default, move History into a row overflow menu, and stop child rows repeating the product name. This changes interaction design and should be a separate, approved step.
5. **Payments placeholder columns.** While every deduction and net amount is "Pending MYOON policy", consider replacing the two columns with one table note. This depends on the finance policy decisions that are still pending.

**Presentation work recommended for the next pass:**
- **Phones:** move list filters into a "Filters" disclosure, saving 150–250px before the first record. This needs the mobile e2e tests updated to open the disclosure first. Also give the Invite dialog's send button a sticky footer.
- **Treat 1024px as tablet** (icon rail instead of the full sidebar), as PRODUCT.md describes.
- **One status colour map.** Pipeline bars and status dots differ today (the Confirmed bar is purple, the Confirmed dot is teal). Settings tabs are teal while navigation is purple.
- **Support ticket page header:** add a back link and match the width of the order and product detail headers.
- **Orders rows:** show a chevron on every row (or make the whole row a link), and rename "Handover" and "Review" by what they actually open.
- **Wording:** sentence case for the "Update Stock" dialog title. Rewrite developer-sounding copy ("Team revision v4", "not active in this frontend build").
- **KPI urgency:** if the amber glyph proves too quiet in use, tint only the urgent cell's value. Do not bring back tiles.
- **Placeholders:** if the darker placeholder text reads as entered values, use example-style wording ("e.g. …") rather than lowering contrast below 4.5:1.

**Owner decisions:**
- Approve V2 for promotion into `C:UsersTharunMYOON`. Promotion should start with a fresh V1 backup, then copy the 30 changed files plus DESIGN.md and PRODUCT.md.
- The legacy `/apply` form's "boutique" wording comes from contract-owned step titles. Should the contracts change, or should the portal override them?
- Keep the Store Settings 250ms race for the stabilisation phase.

**Known limits of this verification:**
- Automated axe and the scripted keyboard and reflow checks are not a full WCAG audit. No manual screen-reader pass was done.
- The backend is not connected, so the portal is not production-ready. Fixture builds only.

## 16. Boundaries kept

- V1 is untouched: only docs and the earlier preview entries in `.claude/launch.json` differ from its backup manifest.
- V2 has not been promoted.
- No application rebuild, feature removal or business-logic change.
- No contract, SQL, Supabase or backend change.
- No Returns and Refunds work.
- No Customer App, Admin Panel or Delivery Partner App changes.
- No REA research and no MYOON_RESEARCH changes.
- No new dependencies, no permission bypasses, no Git commits or pushes.
