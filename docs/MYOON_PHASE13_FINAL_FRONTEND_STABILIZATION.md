# MYOON Seller Portal — Phase 13 Final Frontend Stabilization

**Date:** 2026-11-26
**Workspace:** `C:\Users\Tharun\MYOON` (app `seller_portal`). `C:\Users\Tharun\MYOON_UI_V2` was left untouched as the comparison and recovery reference.

**Status:** complete. **Stopped for final frontend approval.** No backend architecture research or integration has begun.

Phase 13 was a stabilization phase, not a redesign. The approved V2 palette, typography and layout are unchanged. The visible changes are limited to the items in the Phase 13 task register:
- A phone Filters disclosure.
- A pinned dialog footer.
- The Team roles grid between 1024 and 1279px.
- The Support ticket header.
- One status-colour map.
- Tinted warning figures.
- Copy clean-up.
- Three accessibility fixes.

It does **not** make the portal production-ready, and the frontend alone does not secure anything. See [Security](#part-b--security) and the [backend-readiness register](MYOON_SELLER_BACKEND_READINESS_REGISTER.md).

## Results at a glance

| Area | Result |
|---|---|
| Store Settings race (`store.test.tsx`) | Root cause found and fixed in the test. **10 / 10 isolated runs pass** (before: 3 / 3 failed). **3 / 3 full unit runs pass** (593 / 593 each). |
| Inventory data-state timeout | Not reproducible: 0 failures in 11 probe runs, including under full parallel load. The slowest wait was 318 ms against a 1,000 ms budget. Documented with its uncertainty. No code change. |
| Release fixture exclusion | One leak found: the "(sample data)" label was in the release bundle. Gated and added to the bundle scan. The scan fails on the old build and passes on the new one. |
| Authorization audit | One defect: staff received the masked business and tax summary from the store repository. A failing test came first, then a narrow fix. No other gaps. |
| Mobile Filters disclosure | Orders, Products, Inventory and Payments. Heading to first record is 99–226px shorter at 360px. Six phone tests updated with a real "open Filters" step; no assertion removed. |
| Invite dialog footer | Send and Cancel stay visible at 360 and 390 (all three Team dialogs). |
| 1024px navigation | Keep the full sidebar: 800px work area, no clipped tables. |
| Design consistency | One status-colour map, tinted warning figures, Team roles without an orphan, Support header aligned, developer wording removed. |
| Accessibility | Focus is visible at every stop on 10 pages. Text contrast passes on all 1,702 elements measured. Reflow at 320px and 200% has no horizontal scroll. Text-only 200% overflow fixed on Overview. No running animations under reduced motion. Charts have text alternatives. **Manual NVDA testing was not performed: NVDA is not installed.** |
| Performance | +0.9 kB gzip JS and +0.2 kB gzip CSS. Runtime metrics unchanged within noise. Lighthouse is not installed. |
| Final verification | See [Part I](#part-i--final-verification). |
| Independent review | See [Independent review](#independent-review). |

---

## Backup before any edit

**"MYOON V2 — Pre-Stabilization Approved Baseline"** is in [`docs/recovery/phase13-pre-stabilization/`](recovery/phase13-pre-stabilization/README.md).
- 447 files with a SHA-256 manifest and an inventory.
- ZIP SHA-256 `5dffb7882de9c8586b06cf8d5e8422f7c88645b361eaa387c391c790e50a2c01`.
- Restore test: 447 / 447 files matched, 0 missing, 0 extra.
- Excluded: `node_modules`, builds, caches and `.env*`. The only env file is `.env.example`; no real credentials exist in the workspace.

All earlier archives were re-verified and kept: 2,174, 636, 1,861 and 1,153 files, all OK.

## Fresh baseline (before editing)

| Check | Result |
|---|---|
| Contracts typecheck and tests | Pass |
| Seller Portal typecheck and lint | Pass |
| Unit tests | **591 passed, 1 failed** (of 592), 54 files. The failure is the known Store Settings race. |
| Release build and bundle scan | Pass: 77 files, 21 rules |
| Fixture build | Pass |
| Playwright (first attempt, `retries: 0`) | **472 passed, 2 skipped, 0 failed** (474) |

Test counts are not accessibility-scan counts. The 474 Playwright tests include the shared axe tests (36 = 12 × 3 projects) and the Phase 11 analyses. The 201 tests in the 11 axe-using specs are tests, not 201 scans.

---

## Part A — Engineering stability

### A1. Store Settings timing race: fixed

**Reproduced.** `store.test.tsx › handles profile REVISION_MISMATCH conflict…` failed 3 / 3 in isolation with `Unable to find a label with the text of: Store name`.

**Root cause (in the test, not the app).** The test waited for the page heading "Store settings" and then simulated a concurrent manager edit. The heading renders before the store details arrive: the fixture has 250 ms latency. That left two outcomes, depending on timing:
- **The form isn't rendered yet.** The synchronous `getByLabelText` throws (the observed failure).
- **The details load after the concurrent edit.** The form starts from revision 2, the save succeeds, and no conflict is ever produced. The test would then fail without testing what it claims.

The app's conflict handling is correct:
1. A stale save gets `REVISION_MISMATCH`.
2. The app refreshes the details and keeps the draft.
3. "Retry" saves on the latest revision.

**Smallest fix.** Wait for the loaded revision-1 form before simulating the concurrent edit, and assert the form still holds revision-1 values before saving. The assertions are kept, and now enforced:
- The conflict alert appears.
- Retry succeeds.
- The final revision is 3.

No sleeps, longer timeouts, skips or retries were added.

**Acceptance:**
- 10 consecutive isolated runs: **10 / 10 pass**.
- 3 full unit runs: **593 / 593 each**.

### A2. Inventory data-state (D9) timeout: not reproducible, documented

The Phase 12 symptom was `Unable to find a label with the text of: Product name` under heavy load: unit tests plus Edge-based design tools at the same time. It never failed in isolation.

**Investigation.** A temporary probe copy of the test timed each wait; the probe has been deleted. The editor wait is the one that failed in Phase 12; it includes the lazy editor import.

| Condition | Runs | List | Error state | Ready | **Editor** | Save |
|---|---|---|---|---|---|---|
| Isolated | 5 | 473–494 ms | 92–138 | 94–109 | **160–171** | 140–169 |
| With the full unit suite in parallel | 6 | 488–590 | 109–151 | 91–138 | **181–318** | 154–239 |

The test already waits on the real UI condition: the "Product name" field appearing. Under normal parallel load the worst wait (318 ms) is about 3× inside the 1,000 ms `findBy` budget.

**Uncertainty.** The Phase 12 failure needed heavier CPU contention than this machine produced during Phase 13. A starved CPU can still exceed 1 second. Raising the timeout would hide that without fixing anything, so no change was made. All five final-run results include this test.

### A3. Async-test audit register

| Pattern | Where | Verdict |
|---|---|---|
| Heading appears before the data it introduces | `store.test.tsx` REVISION_MISMATCH | **Fixed** (A1). The other "heading then `getBy`" uses (orders, payments, products, team, support tests) wait for a heading that renders only after the data loads, or use `findBy` on the data. Each passed 3 full runs and 10 isolated runs of the store file. |
| `vi.setConfig({ testTimeout: 15_000 })` | dashboard, onboarding (7 files), store | **Justified.** Journeys that type into many fields take 2–3 s on an idle machine. 15 s keeps a real hang a failure. These are not `findBy` budgets and do not hide races. |
| Default 1,000 ms `findBy` on a lazy route | Inventory D9 | **Justified with measurements** (A2). |
| Fixed wait `setTimeout(resolve, 2200)` | `e2e/screenshots-store.spec.ts` | **Justified.** An upper bound on image decoding before a screenshot, raced with `decode()`. It never gates an assertion. |
| Explicit 12 s `toBeVisible` timeouts | `support.spec.ts`, `store-settings-phase6.spec.ts` | **Justified.** These wait for the 2.5 s "slow network" fixture state under 3 parallel workers. |
| `test.setTimeout(90–120 s)` | screenshot specs, support matrix | **Justified.** They loop over many viewports in one test. |
| `test.skip` | `payments.spec.ts:159` | Kept, as allowed. Two duplicate-viewport sweeps run once, on desktop. |
| Wall-clock dependence | Store hours "open now" badge | Uses an injected `now` / `page.clock.setFixedTime`. Deterministic. |
| New in Phase 13: `openFilters` helper | e2e | Waits for the toolbar's search form before reading the toggle state. The first version raced the toolbar render and was caught by the products filter test. |

---

## Part B — Security

### B1. Production fixture exclusion

- **Build guard.** `vite.config.ts` refuses a release build with `VITE_MYOON_SELLER_BACKEND=fixtures`. Fixture builds go only to `dist-fixtures/`.
- **Runtime.** `readBackendMode` returns `supabase` for every production build that isn't `--mode fixtures`. The not-configured repositories reject every call with `not_configured`, so the app fails closed. `bootstrap.ts` imports `../fixtures` only behind `IS_FIXTURE_BUILD`.
- **Release bundle sweep.** Fixture markers were searched for across all 77 release files and compared with the fixture build:

| Marker | Release files | Assessment |
|---|---|---|
| Fixture personas, `createFixtureRepositories`, "Indigo Loom", PAN `AABCI1234F`, "Data state", `latencyMs`, `owner-multi` | 0 | Excluded |
| `fixtureControls` | 14 | Property name on the repository bag. Always `null` in release, so no data. |
| `syntheticOneTimeToken` | 1 | Field name in the shared Team contract schema. No value. |
| `devfx-` prefix | 1 | `formatProductCode` strips this prefix. No fixture IDs (the scan rule `\bdevfx-[a-z0-9-]+` does not match). |
| `3456` | 1 | Inside the GSTIN checksum alphabet `0123456789…`. Not data. |
| **"(sample data)"** | **1** | **Leak.** Store settings rendered it behind a runtime `fixture` flag that is unreachable in release but still in the bundle. |

**Fix.** The two labels in `StoreConfigOverview.tsx` and `StoreProfilePage.tsx` are now behind `IS_FIXTURE_BUILD`, which is statically false in release, so the minifier drops them. The scan's "fixture status note" rule now also matches `(sample data)`. Proof:
- The new rule **fails** on the pre-fix release build.
- After rebuilding, it **passes**, with 0 release files containing the label.

### B2. Authorization audit, module by module

Each fixture repository re-checks the rule itself, not only the screen. Memberships come from `getMembershipsForUser`, which returns **active** members only.

| Module | Rule (hint in UI, re-checked in fixture) | Result |
|---|---|---|
| Orders | `orders.view_and_advance` includes staff. Cancel and review are for owners and managers. Suspended stores finish in-progress orders. Draft and pending stores have no access. | OK |
| Products | `catalog.manage` (owners and managers). Staff refused. Suspended stores read only. MYOON catalog items not editable. | OK |
| Inventory | `stock.adjust` includes staff. Price and listing for owners and managers. Suspended stores read only. | OK |
| Store settings | Staff read only. Suspended stores read only. Platform-managed keys refused. Tax summary for owners and managers only. | **Defect fixed** (below) |
| Team | Owner-only mutations. Managers view. Suspended stores view only. Generic acceptance errors. | OK |
| Payments | **Owner only.** Suspended stores keep read-only history. Draft and pending stores have none. | OK |
| Analytics | Active **owners and managers** of approved or suspended stores. | OK |
| Support | Owners, and managers of approved stores. Payments and Team categories owner-only on approved stores. **Account and ownership tickets requester-only.** Restricted-store lifecycle help for eligible owners. Scope re-checked mid-operation. | OK |
| Overview and sales report | Membership required. Revenue only with `dashboard.view_revenue`. | OK (one Low note below) |

**Defect: staff received the business and tax summary.**
- **Policy.** Phase 6 says business and tax values are read-only "for owners and managers". Its §46 says tax field access must be validated server-side.
- **Evidence.** The UI hid the section from staff (`canViewTax`), but the fixture `getStore` returned the masked tax profile (12 fields) to staff.
- **Failing test first.** `fixtures/store.test.ts › returns the business and tax summary to owners and managers only, never to staff`. It failed with `expected { …(12) } to be null`.
- **Narrow fix.** `requireStore` now also returns the caller's role. `getStore` returns `taxProfile: null` for staff. The test passes, and all store tests pass (52 / 52).

**Low note, not changed.** The fixture dashboard summary and sales report read the seeded store status, not the live one. For `dashboard.view_revenue` this cannot change the outcome, because owners and managers hold it in every status. The register records that the server must use live status.

### B3. Store and account isolation

- Query keys include `userId` and `storeId`.
- Store writes refuse to update the cache when the session's account has changed (`useStoreWriteSync.isCurrentAccount`).
- Support re-checks session generation and membership scope at every step.
- The 45 switch and isolation browser tests (store switching, account switching, direct-route access to foreign stores) pass in the final run.

**Payments, Analytics, Team and Support** each refuse a foreign store with not-found, and an insufficient role with unauthorised. These refusals are exercised by their unit and browser tests.

**What this does not prove.** All of this runs in the browser. Real isolation needs row-level security and server functions that derive the caller from the session, as listed in the [register](MYOON_SELLER_BACKEND_READINESS_REGISTER.md).

---

## Part C — Mobile usability

### C1. Filters disclosure on phone list pages

`src/shared/ui/FilterDisclosure.tsx` is one shared component, used by Orders, Products, Inventory and Payments.

**Phones (below 768px):**
- Secondary filters sit behind a **Filters** button (44px tall), with `aria-expanded` and `aria-controls`.
- When filters are set, the button shows their count. Screen readers hear "Filters 1 active".
- Search stays visible.
- **Escape** closes the panel and returns focus to the button.

**768px and wider:** the button is hidden and the filters stay inline. The wrapper is `display: contents`, so desktop and tablet layouts are unchanged.

**Reset:**
- Orders, Products and Inventory already show active-filter chips with "Clear all" or "Reset all" outside the disclosure, so reset stays one tap away while it is closed.
- Payments' "Reset filters" is inside the group.
- Every reset control on these pages now moves focus to the page's always-visible search box. Before, the control disappeared and focus dropped to the page body.

**Support was reviewed and left without a disclosure.** Its two filters share one row, and most of the distance to the first ticket is the Help Centre content above them. A disclosure would save almost nothing.

**Scripted check** at 360, 390, 768 and 1280:

| Check | 360 / 390 | 768 / 1280 |
|---|---|---|
| Toggle visible and 44px tall | Yes, 79 × 44 | Hidden |
| Filters hidden until opened | Yes | Always visible |
| Enter opens (`aria-expanded="true"`) | Yes | n/a |
| Accessible name with one filter set | "Filters 1 active" | n/a |
| Escape closes and focus returns to toggle | Yes | n/a |
| Horizontal overflow | 0 | 0 |

**Heading to first record** (`measure-first-record.mjs`, same fixture data):

| Page | 360 before | 360 after | Saved | 390 before | 390 after |
|---|---|---|---|---|---|
| Orders | 780px | 676px | 104 | 761 | 657 |
| Products | 800px | 649px | 151 | 763 | 612 (now on the first screen) |
| Inventory | 923px | 824px | 99 | 923 | 824 |
| Payments | 1,500px | 1,274px | 226 | 1,443 | 1,217 |
| Team (no change) | 690px | 690px | 0 | 642 | 642 |
| Support (no change) | 1,699px | 1,699px | 0 | 1,655 | 1,655 |

Most of the remaining distance is the approved KPI strips and the fixture notices, which are outside Phase 13 scope.

### C2. Mobile tests use real interactions

The new `e2e/helpers.ts › openFilters` clicks **Filters** the way a user would. It waits for the toolbar first, and does nothing where the filters are inline.

It was added before the filter steps in the six phone tests that failed after the change:
- `orders.spec` ×2
- `payments.spec` ×1
- `inventory.spec` ×1
- `products.spec` ×2

No assertion was removed or weakened. The affected specs then passed twice through on all three projects: 176 passed, 0 failed (the 4 skips are the 2 allowed Payments skips, run twice).

### C3. Invite member dialog footer

On phones, `.team-modal__actions` is now sticky at the bottom of the dialog's scroll area, with a hairline above it. The offsets match the dialog padding at both breakpoints. It applies to all three Team dialogs: invite, change role and revoke.

- At 360 × 800 and 390 × 844, **Send invitation** and **Cancel** are inside the viewport when the dialog opens, and still after scrolling it to the end.
- The stacked full-width buttons are unchanged.

### C4. Tablet navigation at 1024px: decision

The question was whether to keep the full sidebar or switch to an icon rail. Measured on 8 pages:

| Width | Sidebar | Work area | Visible tables scrolling inside their wrapper | Page overflow |
|---|---|---|---|---|
| 1024 | 204px | 800px | 0 | 0 |
| 1100 | 204px | 876px | 0 | 0 |
| 1280 | 204px | 1,056px | 0 | 0 |

The only table that "scrolls" is Overview's visually hidden chart-data table, which is a 1px accessible alternative and expected. Products, Inventory and Payments already switch to cards below 1280.

**Decision: keep the full labelled sidebar at 1024.** An icon rail would add 150px that no table needs, and would cost visible labels.

---

## Part D — Design consistency

| Item | Change |
|---|---|
| **Status colours (3.1)** | `ORDER_STATUS_DOT` in `order-labels.ts` is now the single status-colour map. Overview pipeline bars and Analytics outcome bars use the same `.ord-dot--*` colours as the Orders and Order detail dots. Before: Cancelled was grey on Overview but red in Orders; Confirmed and Packing were purple on Overview but teal and grey in Orders; Analytics used one accent for everything except Delivered and Cancelled. The old classes (`ov-pipe__fill--store/transit/done/void`, analytics `data-tone`) were removed. Tab selection colour was already consistent and is unchanged. |
| **Warning KPIs (3.2)** | A warning or danger figure above zero now takes its tone: Overview and Orders "requiring action", Products "Pending MYOON review" and "Changes requested", Inventory "Low stock" and "Sold out". Zero stays in the text colour. Meaning never rests on colour alone: the alert-shaped glyph and the label remain. No tiles were added. Amber `#9a5b00` and danger red both pass AA on white (all text measured, Part E). Inventory's earlier tint classes were overridden by the strip's own colour and never showed; they are replaced. |
| **Team roles at 1024–1279 (3.3)** | The roles grid split 2 + 1 below 1180px, leaving Staff alone on a full-width row. Now three columns down to 1024 (about 238px each) and a single column below. No orphan at any width. |
| **Support ticket header (3.4)** | Back link is now the shared `.back-link` "← Help & Support", like "← All orders" and "← All settlements". The container uses the same full-width shell and 1,440px cap as Order and Settlement details (was 1,040px). |
| **Copy review (3.5)** | Removed: "Team revision vN" (invite subtitle), "Revision vN" (role and revoke subtitles), "Retry … (vN)" (three buttons), "Latest team revision loaded: vN" (three alerts, now "The latest team details are now loaded."), "Store payout bank verification is not active in this frontend build" (now "Payout bank verification is not available in this preview."), and "…proposed for the next catalog schema revision" (now "Separate fields for these details are not available yet."). **Kept:** honest preview and not-connected disclosures, "Ready for dispatch", and `/apply` unchanged. **No contract change:** the revision is still used for retries and is exposed to tests as `data-team-revision`. |

---

## Part E — Accessibility

### E1. Screen reader: not performed

**NVDA is not installed on this machine.** It is not in `Program Files` or the uninstall registry. Installing it means downloading software, which needs your approval. Even then, I cannot listen to speech output.

Windows Narrator is present, but the same limitation applies. **No manual screen-reader test was carried out.** None was simulated with axe or any other tool.

What exists instead is not a substitute:
- Automated axe scans, in the Playwright suite.
- Scripted checks of accessible names and states (this report).

**Recommended before release:** an NVDA + Edge pass on the 10 modules and the dialogs, by a person.

### E2. Keyboard and focus

`keyboard-checks.mjs` at 1440 × 900 tabs through 40 stops per page and checks for a visible focus indicator.

| Page | Before | After |
|---|---|---|
| Overview, Orders, Products, Inventory, Payments, Analytics, Store profile, Team, Support | 0 without an indicator | 0 |
| **Store hours** | **7 without an indicator** | **0** |

**Root cause on Store hours.** In Edge, each `type="time"` input has a second Tab stop on its clock-picker button. While that button has focus, the input is not `:focus-visible`, so the ring disappeared (WCAG 2.4.7). **Fix:** time inputs also show the ring on `:focus-within` (`components.css`, `shell.css`).

**Dialogs:** inventory history, payments breakdown, team invite and order actions. Focus moves inside, Escape closes, and focus returns to the trigger. All pass.

**Phone Filters:** Enter opens, Escape closes, and focus returns (C1).

### E3. Zoom, reflow and motion

| Check | Result |
|---|---|
| Reflow at 320px (400% of 1280) | No horizontal scroll on any of 10 pages |
| 200% browser zoom (640px) | No horizontal scroll on any page |
| **Text-only 200%** (root font size 200% at 1440) | **Overview overflowed by 164px**: the pipeline footer could not wrap. Fixed with `flex-wrap`. Now 0 on all 11 screens at 1440. At 1280 a 1px sub-pixel remainder is reported, with no element past the edge and no lost content. |
| Reduced motion | 0 running animations longer than 50ms on 11 screens with `prefers-reduced-motion: reduce` |

### E4. Contrast (WCAG 2.2 AA, measured)

Every visible text element on 11 screens at 1440 was checked against its computed, composited background: **1,702 elements**.

- Thresholds: 4.5:1 for normal text, 3:1 for large text (24px, or 18.66px bold).
- Disabled controls are exempt under 1.4.3.

**Result: 0 below AA.** That includes the newly tinted warning figures.

Focus indicators use the standard ring (a 3px light gap and a 2px teal ring) from Phase 12B.

### E5. Charts and tables

- **Overview sales chart:** the SVG is hidden from assistive technology and paired with a visually hidden data table, "Delivered sales per day".
- **Analytics trend:** has "Show data table" and point inspection.
- **Pipeline and outcome bars:** `aria-hidden`, with the label and count as text in the same row.

Scripted check: every visible chart SVG is either named or hidden with a table or text alternative in the same panel. **0 without an alternative.** No analytics calculation was changed.

---

## Part F — Performance and code quality

**Bundles.** The baseline is the Phase 13 pre-edit build, which matches 12C code. No dependency was added.

| Build | Files | JS (raw / gzip) | CSS (raw / gzip) | Entry JS gzip |
|---|---|---|---|---|
| Release, baseline | 74 | 1,070.9 / 334.7 kB | 201.1 / 41.6 kB | 81.41 kB |
| Release, Phase 13 | 75 | 1,072.4 / **335.6** kB | 201.7 / **41.8** kB | 81.44 kB |
| Fixture, baseline | 85 | 1,266.6 / 403.4 kB | 201.1 / 41.6 kB | 82.08 kB |
| Fixture, Phase 13 | 86 | 1,268.3 / **404.3** kB | 201.7 / **41.8** kB | 82.11 kB |

**Runtime.** Lighthouse is not installed, and installing it would add a dependency, so Edge was measured directly:
- LCP, CLS, long-task blocking and DOM size, median of 3 loads.
- 1440 unthrottled and 390 with 4× CPU throttling.
- The V2 baseline build (5303) against Phase 13 (5301).

Every page is within noise of its baseline:

| Page | LCP 1440 (base → P13) | LCP 390 (4× CPU) | CLS 390 |
|---|---|---|---|
| Overview | 76 → 84 ms | 276 → 256 ms | 0.055 → 0.055 |
| Orders | 640 → 652 | 868 → 856 | 0.004 → 0.004 |
| Products | 644 → 652 | 244 → 304 | 0.037 → 0.037 |
| Inventory | 652 → 652 | 848 → 904 | **0.110 → 0.110** |
| Payments | 644 → 648 | 844 → 848 | 0 → 0 |
| Analytics | 900 → 912 | 868 → 888 | 0 → 0 |
| Support | 80 → 84 | 936 → 856 | 0 → 0 |

LCP includes the deliberate 250 ms fixture latency. **Pre-existing:** Inventory on phones has CLS 0.110, just above the 0.1 "good" line, in both builds. Not changed in this phase.

**Code quality (no refactors):**
- **New shared code:** one 45-line component, `FilterDisclosure`, used by four pages instead of four copies, with its own unit test.
- **Removed:**
  - The unused pipeline tone map (`PIPE_BAR`) and its four CSS classes.
  - The analytics `data-tone` rules.
  - Inventory's ineffective tint classes.
  - An unused `ButtonLink` import.
- **Line endings.** A first attempt with `sed -i` normalised mixed line endings. It was reverted from the backup and redone with exact edits, so the diff contains only intended lines.
- **Follow-ups, not done:**
  - The four list pages keep their own filter markup and class names. Merging them is a refactor, outside this phase.
  - Inventory's fixed-tint `stat-tile__value--muted` is still overridden by the strip colour (cosmetic, pre-existing).

---

## Part G — Journeys and responsive checks

**End-to-end journeys.** The Playwright suite covers all 10 modules across mobile-360, tablet-768 and desktop-1280, with their fixture states (normal, empty, error and slow), roles, store statuses, store and account switching. Results are in Part I.

**Responsive.** The screenshot set in [`docs/screenshots/phase13-final-stabilization/`](screenshots/phase13-final-stabilization/) was captured at the ten viewports: 1920, 1440, 1366, 1280, 1200, 1100, 1024, 768, 390 and 360. Each capture recorded page overflow. 320px reflow is covered in E3.

## Part H — Backend readiness

**[MYOON_SELLER_BACKEND_READINESS_REGISTER.md](MYOON_SELLER_BACKEND_READINESS_REGISTER.md)** has one entry per module, 13 in all, from sign-in to the deferred Returns. Each entry covers:
- frontend, repository interface and contract;
- fixture and unconfigured operations;
- required APIs and RPCs (catalog names and proposals);
- database, authorization and validation;
- idempotency, concurrency, audit and privacy;
- open decisions and integration tests.

It contains no SQL. It lists all **40 pending policy decisions** (15 Returns, 13 Payments, 12 Support) by title, with links to their research. None was decided or invented.

---

## Part I — Final verification

Everything was run from `C:\Users\Tharun\MYOON`. There were two complete runs. Run 1 came before the review fixes. Run 2 came after them and is the final result.

| Check | Run 1 | **Run 2 (final)** |
|---|---|---|
| Contracts typecheck and tests | Pass | **Pass, 111 / 111** |
| Seller Portal typecheck and lint | Pass | **Pass** |
| Unit tests | 593 / 593 | **596 / 596** (55 files) |
| Release build, bundle scan | Pass (77 files) | **Pass (78 files, 21 rules)** |
| Fixture build | Pass | **Pass** |
| Playwright, **first attempt** (`retries: 0`) | 472 passed, 2 skipped, 0 failed | **472 passed, 2 skipped, 0 failed** |
| Store Settings race, 10 isolated runs | 10 / 10 | **10 / 10** |
| 3 full unit runs | 593 × 3 | **596 × 3** |

The 2 skips are the allowed Payments duplicate-viewport sweeps.

The Playwright screenshot specs rewrote 195 images in the older phase galleries. All of them were restored from a copy taken before the final verification; 0 differences remain.

## Independent review

A separate reviewer agent read every changed file against the pre-stabilization backup. It was read-only and ran nothing.

**Result: 0 Critical, 0 High, 1 Medium, 7 Low, 3 Info.** All Medium and Low findings were fixed or recorded before the last verification run.

| # | Severity | Finding | Outcome |
|---|---|---|---|
| 1 | **Medium** | The phone sticky-footer rule for `.team-modal__actions` also applied to the accept-invitation page, which reuses that class inside a normal panel. Between 481 and 767px its action bar overshot the panel by 8px on each side. | **Fixed.** Scoped to `.team-modal .team-modal__actions`. |
| 2 | Low | The Filters toggle's accessible name ran together as "Filters2 active". | **Fixed**, and caught by the new unit test: the computed name was "Filters 2active". The button now has `aria-label="Filters, N active"` when filters are active. It starts with the visible label (WCAG 2.5.3). |
| 3 | Low | Other reset buttons (Orders "Clear all" and "Show all orders", Products "Reset all", Inventory "Reset filters", the Payments empty state) also unmount after a reset, dropping focus to the page body. | **Fixed.** Every reset handler now moves focus to the page's search box, which is always visible. |
| 4 | Low | The Overview recent-orders dots still used local copies of the status maps. | **Fixed.** They now use `ORDER_STATUS_DOT` and `ORDER_STATUS_TEXT_TONE`, so there is truly one source. The stray comment was removed. |
| 5 | Low | The register named `TeamRepository`; the interface is `SellerTeamRepository`. | **Fixed.** |
| 6 | Low | The register cited `public.categories` instead of the catalog entry `seller_categories_list`, and did not mention the `hosted_dev` stage. | **Fixed.** |
| 7 | Low | On phones, Refresh (Orders, Products, Inventory) and Payments' search-only "Reset filters" sit inside the collapsed Filters group. | **Recorded as a product decision for you.** Pull-to-refresh is not offered either. Reset stays reachable by opening Filters, and three of the pages also have chip resets outside the group. |
| 8 | Low | `FilterDisclosure` had no unit test for the Escape and focus logic. | **Fixed.** New `src/shared/ui/FilterDisclosure.test.tsx` with 3 tests: name and `aria-controls`, Escape returns focus on phones, Escape ignored where the toggle is hidden. |
| 9 | Info | Leftover CSS: an analytics category-track rule, a duplicate Team roles rule at 767px, and Inventory's unused `stat-tile__value--warn/--danger`. | **Removed.** |
| 10 | Info | `:focus-within` on time inputs also shows the ring after a mouse click. | **Accepted.** Normal for text-entry fields. The Edge clock-picker behaviour was confirmed in Edge (Part E2). |
| 11 | Info | The Support back link is 32px tall, smaller than the old 44px ghost button. | **Accepted.** Matches Order and Settlement details, and meets the WCAG 2.5.8 minimum. |

The reviewer **confirmed:**
- The store-test fix truly exercises the conflict path.
- Staff tax filtering is correct.
- The release gating is sound.
- Every `activeCount` default matches its page.
- No e2e assertion was removed or weakened.
- Contracts are unchanged.
- The register's RPC, proposal and access-rule claims are accurate, contain no SQL, and make no production or security claim.

---

## Files changed in Phase 13

All under `seller_portal/` unless stated.

**Added:**
- `src/shared/ui/FilterDisclosure.tsx` and `src/shared/ui/FilterDisclosure.test.tsx`
- `docs/MYOON_SELLER_BACKEND_READINESS_REGISTER.md`
- this report
- `docs/recovery/phase13-pre-stabilization/`
- `docs/screenshots/phase13-final-stabilization/`
- `docs/MYOON-Final-Frontend-Verification.pdf`

**Changed source:**
- **Orders:** `OrderListPage.tsx`
- **Products:** `ProductListPage.tsx`, `ProductSpecsHelper.tsx`
- **Inventory:** `InventoryListPage.tsx`
- **Payments:** `PaymentsPage.tsx`
- **Overview:** `DashboardPage.tsx`
- **Analytics:** `AnalyticsPage.tsx`, `analytics.css`
- **Store:** `StoreConfigOverview.tsx`, `StoreProfilePage.tsx`
- **Support:** `SupportTicketPage.tsx`, `support.css`
- **Team:** `InviteMemberModal.tsx`, `RevokeMemberModal.tsx`, `RoleChangeModal.tsx`
- **Fixtures:** `fixtures/store.ts`, `fixtures/payments.ts`
- **Shared styles:** `components.css`, `dashboard.css`, `inventory.css`, `shell.css`, `team.css`
- **Scripts:** `scripts/scan-bundle.mjs`

**Changed tests:**
- `src/features/store/store.test.tsx`
- `src/fixtures/store.test.ts`
- `src/features/team/team.test.tsx`
- `e2e/helpers.ts`
- `e2e/orders.spec.ts`, `e2e/payments.spec.ts`, `e2e/products.spec.ts`, `e2e/inventory.spec.ts`

**Not changed:** `packages/contracts`, SQL, Supabase, `/apply`, the Customer App, Admin Panel, Delivery Partner App, `MYOON_RESEARCH` and `MYOON_UI_V2`. No dependency added, nothing committed.

## Restore

To undo Phase 13, copy the listed files back from `docs/recovery/phase13-pre-stabilization/source/` and delete `FilterDisclosure.tsx` and its test. The [backup README](recovery/phase13-pre-stabilization/README.md) has the steps.

---

**Stopped here.** Waiting for your final frontend approval before any backend architecture research or integration.
