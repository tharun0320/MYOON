# MYOON Seller Portal — Phase 12: Impeccable Design Upgrade (pilot)

**Date:** 2026-11-26. **Status:** pilot complete in the isolated candidate, **waiting for owner approval**. Nothing has been applied to the original website, and no other module has been redesigned.

| | Location |
|---|---|
| V1 (approved, untouched) | `C:\Users\Tharun\MYOON` |
| V2 (candidate) | `C:\Users\Tharun\MYOON_UI_V2` |
| V1 recovery backup | `docs/recovery/phase12-pre-impeccable-v1/` |
| Screenshots, comparison PDF, detector output | `docs/screenshots/impeccable-pilot/` |
| PRODUCT.md, DESIGN.md, Impeccable config, full V1→V2 source diff | `docs/screenshots/impeccable-pilot/context/` (copies; originals live in `MYOON_UI_V2/seller_portal/`) |

## Summary

- **Backup.** V1 was backed up first. The snapshot has 2,174 files, a 241 MB ZIP and a SHA-256 manifest. A restore into a temporary folder matched every file.
- **Impeccable.** Installed project-locally in V2 only, with no automatic hooks and telemetry off. Live mode was never used.
- **Pilot.** The shell, Store Overview, Orders, Order Details and Products were refined in the **Refined Enterprise** direction. Changes are presentation-only: 8 source files, with no change to contracts, repositories, queries, guards or business rules.
- **Biggest wins:**
  - **Products table:** rows went from 5–6 lines to 2–3. The page is 26% shorter at 1440 px (1919 → 1428 px), and every value is still shown.
  - **Orders table:** fixed a V1 bug where it scrolled sideways inside its panel at 1280 px.
  - **KPI cards:** one consistent KPI strip replaces three sets of icon-tile cards.
  - **One typeface:** a single type family inside the store workspace.
- **Verification.** V2 passes the full regression suite (results in section 18). An independent design review scored **V1 27/40 and V2 29/40**. The regressions it found were fixed before this report.
- **Decisions for you:** approve or reject the direction, settle the "Ready for pickup" vs "Ready for dispatch" wording, and choose hairline panels or V1's tinted page (section 22).

## 1–2. V1 recovery backup and restore instructions

- **Folder:** `docs/recovery/phase12-pre-impeccable-v1/`. Earlier recovery archives were left untouched.
- **Snapshot contents:** `source/` holds the root manifests and lockfile, `packages/contracts`, all of `seller_portal` (source, fixtures, tests, configs, public assets, the Inter font, tokens) and all of `docs/`.
- **Excluded:** `node_modules`, `dist*`, `test-results`, `*.tsbuildinfo` and `.env*` files other than `.env.example`. No secrets existed. All data is synthetic fixtures.
- **Integrity files:** `MANIFEST.sha256` (per file), `INVENTORY.csv`, and the ZIP plus `ZIP.sha256` (`f2e707d9…94ba8a`).
- **Restore test:** extracted with Windows `tar.exe` into an isolated temporary folder and re-hashed: 2,174 / 2,174 match, nothing missing, nothing extra.
- **How to restore:** step by step in `README.md` there. Fresh baseline results are in `BASELINE_VERIFICATION.md`.
- **No Git history:** MYOON is not a Git repository, so this snapshot (not Git) is the record of the uncommitted approved work.
- **Original workspace check:** after the pilot, all 377 non-document files still match the manifest except `.claude/launch.json`, where I added three preview-server entries. In `docs/`, 215 screenshot files differ because V1's own Playwright screenshot specs regenerate their galleries on every run. The pre-run copies are in the snapshot.

## 3. Isolated V2 workspace

- **What it is:** `C:\Users\Tharun\MYOON_UI_V2` is a verified copy of the working monorepo: root `package.json` and lockfile, `packages/contracts` and `seller_portal`.
- **Dependencies:** installed with `npm ci --prefer-offline` from the identical lockfile. `@myoon/contracts` links to V2's own copy.
- **Why a copy:** a Git worktree wasn't possible because MYOON has no repository.
- **Not committed:** nothing was committed or pushed.
- **Preview servers** (entries in `MYOON/.claude/launch.json`):
  - V1 preview: port 5301
  - V2 dev: port 5302
  - V2 preview: port 5303
- **Same data on both:** both use the same fixture data.

## 4. Impeccable: installation details

| Item | Value |
|---|---|
| Package | `impeccable` on npm, maintainer `paulbakaus`, repo github.com/pbakaus/impeccable, Apache-2.0 |
| Version pinned for the CLI | **4.10.0** (published 2026-11-18). I avoided 4.11.1, which was published the same morning. Integrity `sha512-eEyW+lJiwwHa…h08oxw==` |
| Package review | 7 files, no install or postinstall scripts. The shim runs a native engine from the optional dependency `@impeccable/cli-windows-x64@0.1.27`. Its SHA-256 (`ba9627d4…`) matched the shipped checksum list, and its Authenticode signature is valid (Renaissance Geek, Inc.; Microsoft ID Verified CS EOC CA 04) |
| Where installed | `MYOON_UI_V2/.impeccable-tools/` (tooling folder, not an app dependency). `IMPECCABLE_HOME` pointed at `MYOON_UI_V2/.impeccable-home/`, so nothing went to the global `~/.impeccable` |
| Install command | `impeccable install --providers=claude --scope=project --no-hooks -y`, run from `MYOON_UI_V2` |
| Installed skill version | **4.11.1**, engine **0.1.31** (SHA-256 `f6606bbf…`, verified against the skill's checksum file). `install` downloads the current skill release rather than one matching the pinned CLI. This is recorded rather than hidden |
| Files created (70) | `.claude/skills/impeccable/` (SKILL.md, 50 reference files, 12 scripts and data files), `.claude/agents/` (5 Impeccable sub-agent definitions), `.impeccable-home/bin/0.1.31/impeccable.exe` and its `.verified` stamp |
| Hooks | **None installed.** `--no-hooks` was used, and no `settings.json` was created. Global agent settings and `~/.claude` are untouched |
| Telemetry | `DO_NOT_TRACK=1` on every call, and `"telemetry": false` in `seller_portal/.impeccable/config.json`. `impeccable telemetry status` reported "off" |
| Live mode | **Not used.** `IMPECCABLE_LIVE_COPY_AGENT=off` was set in every environment that ran Impeccable |
| Remaining network behaviour | `install` fetched the skill and engine from GitHub releases. The detector scanned only local servers. The skill's new-surface flow can fetch "visual directions" from impeccable.style even with telemetry off, but that flow was not used. No sign-in |
| Supported CLI verbs (installed engine) | `detect`, `ignores`, `help`, `install`, `link`, `update`, `check`, `telemetry`, `login`, `logout`, `whoami`, `status`, `walkthrough`, `world`, `health`, `foundations`, plus skill-side `context` |

**How the commands were used:**
- The `/impeccable` slash commands are skill playbooks that an agent session follows. The skill is installed in V2's project scope, and this session runs from MYOON.
- So I followed the installed playbooks by reading them: `init`, `document`, `critique`, `critique-rubric`, `audit`, `layout`, `typeset`, `distill`, `polish` and `craft-floor`.
- The engine's CLI verbs were actually run: `context`, `detect` and `ignores`.
- To use the slash commands directly, open a Claude Code session in `C:\Users\Tharun\MYOON_UI_V2`.

## 5. Research report

### Official capabilities (from the README, SKILL.md and the installed references)

- **One skill, 23 commands:**
  - Steer: bolder, quieter, distill, colorize, typeset, layout, animate, delight, overdrive
  - Review: critique, audit
  - Finish: polish, harden, clarify, adapt, optimize, onboard
  - Iterate: live, generate
  - Set-up: shape, init, document, extract
  - Plus `craft`, a deprecated alias.
- **Context files:** `init` writes PRODUCT.md (product truth, no visuals) and `document` writes DESIGN.md (tokens in YAML frontmatter plus eight fixed sections). Every command reads both.
- **Modes change the ambition.** This portal is **Operate** mode: "scanability, consistency, native expectations … outrank expression. Brand lives in precise details."
- **Critique method:** two isolated assessments, a design review (A) and detector/browser evidence (B), scored on Nielsen's 10 heuristics (0–4), with P0–P3 severities.
- **Detector:** 62 deterministic rules, no LLM. Source scans apply only the pattern rules. Rendered scans add contrast, type-scale and layout rules. Brand fonts can be waived with `ignores add-value`. With a DESIGN.md present, it also reports values that are off the design tokens.
- **Known limits (stated in the docs):**
  - The design hook runs outside model approval.
  - Live mode's "Apply" can launch an agent with sandboxing off unless `IMPECCABLE_LIVE_COPY_AGENT` is `chat` or `off`.
  - The detector only judges pattern-level problems, not layout quality.
  - The skill itself says the "Inter is overused" rule should yield to a pinned brief.

### Community experience (subjective, single-source; treat as directional)

- **Reddit:** I could not read Reddit; my search tool is blocked from reddit.com. No Reddit opinion is cited here.
- **Write-ups and comparison pages** (blog-style; no controlled benchmarks found):
  - They describe Impeccable as stronger for **reviewing and polishing existing UIs** than for generating new ones, which matches the README's own claim.
  - UI/UX Pro Max is described as better at choosing a style from scratch.
  - Taste Skill is described as more token-hungry.
  - Sources: [claudeskills.info comparison](https://claudeskills.info/blog/frontend-design-vs-impeccable-vs-ui-ux-pro-max/), [UX Planet test 1](https://uxplanet.org/i-tested-3-claude-code-skills-for-web-design-which-one-is-best-521137220dc1), [UX Planet test 2](https://uxplanet.org/ive-tested-3-popular-claude-code-skills-for-web-design-24b7866e05a7), [DevToolLab](https://devtoollab.com/blog/ai-taste-skills).
- **Third-party reviews and directory listings:**
  - [Tessl registry](https://tessl.io/registry/skills/github/pbakaus/impeccable) gives one SKILL.md version a 71% quality score.
  - [Latent Space, "Skill engineering and the case against one-shot AI design"](https://www.latent.space/p/skill-engineering-design).
  - [Apidog](https://apidog.com/blog/impeccable-claude-code-skill).
  - Directory listings ([enterprisedna](https://enterprisedna.co/directories/skills/impeccable), [claude-codex.fr](https://claude-codex.fr/en/skills/impeccable)) mention open issues about context-loading cost.

### How Impeccable is used for MYOON

- Use it as a **reviewer and refiner**, not a generator:
  - PRODUCT.md and DESIGN.md pin the brand.
  - `critique` and `audit` run per page.
  - Targeted `layout`, `typeset` and `distill` passes run on named components.
  - The detector acts as a regression check.
- **Inter is waived** as an owner decision (`ignores add-value overused-font Inter`).
- Not used: live mode, the hook, `bolder`, `delight`, `animate` and `overdrive`.

## 6–7. PRODUCT.md and DESIGN.md

Both files are in `MYOON_UI_V2/seller_portal/`, with copies in `context/`.

**PRODUCT.md** (schema 1) records:
- users (owner, manager, staff) and the product's purpose;
- Operate context and capabilities, including Returns & Refunds being deferred;
- the fixed palette, Inter, personality and anti-goals;
- the evidence on hand (synthetic fixtures only) and five product principles;
- WCAG 2.2 AA as the working target.

Your brief answered `init`'s interview questions, so no separate interview was run; the file says so.

**DESIGN.md** documents the Refined Enterprise system as built:
- **Tokens:** colours, typography roles, radii and spacing, in the frontmatter.
- **Overview and north star:** "The Well-Run Counter".
- **Colour roles and named rules:**
  - one filled colour per table;
  - three meanings in the pipeline;
  - status is a dot plus a word.
- **Typography:** Inter only, on a tight scale.
- **Layout:** rail widths and breakpoints.
- **Depth:** flat.
- **Shapes:** 8 px controls, 10 px panels.
- **Components:** KPI strip, buttons, tables, navigation and status.
- **Do's and don'ts.**

## 8–9. Audit of V1 (severity-ranked)

**Method:**
- Rendered V1 pages at 10 viewports in Edge, with the same owner persona and store.
- Ran the detector on the source and on signed-in rendered pages, attaching to Edge through its DevTools port, because a plain URL scan only sees `/sign-in`.
- Measured in-panel overflow and font use in the browser.
- Had an isolated reviewer score the pages against Impeccable's rubric.

**Evidence:**
- Screenshots: `docs/screenshots/impeccable-pilot/v1/<viewport>/<page>.png`.
- Detector output: `…/detector/v1-*.json`.

| # | Sev | Finding (V1) | Evidence | V2 |
|---|---|---|---|---|
| 1 | P1 | Products table wraps Variants and Availability onto 5–6 lines per row at 1280–1440 px, which makes the catalog slow to scan. | `v1/1366x768/products.png`, `v1/1440x900/products.png`; 8 columns in `ProductListPage.tsx` | Fixed |
| 2 | P1 | Orders table scrolls sideways inside its panel at 1280 px (+27 px), so the Action column is cut off. | Overflow measurement script | Fixed (no inner overflow from 1024 px up) |
| 3 | P1 | Mixed typefaces: page text is Inter, but shared buttons, fields, selects, panels and the fixture banner render Instrument Sans, and placeholders use Fraunces. | In-browser font audit: about 13 non-Inter text nodes per page; `tokens.css` `--font-ui` | Fixed inside the store workspace (0 non-Inter text nodes) |
| 4 | P1 | The same status is "Ready for pickup" in Orders and "Ready for dispatch" on the Overview, and MYOON has no customer pickup. | `v1/1440x900/orders.png` vs `overview.png` | **Not changed**: wording is your decision |
| 5 | P2 | Rows of identical icon-tile KPI cards (the generic AI-dashboard pattern). On Orders and Products, four of five cards repeat the tab counts. | All pilot pages | Replaced by one KPI strip. The overlap with tab counts is kept as accepted |
| 6 | P2 | Order pipeline uses seven unrelated colours. | `overview.png` | Three colours, each with a meaning |
| 7 | P2 | In a narrow panel (1280 px, tablets), each order item is a four-row stack. | `v1/1280x800/order-detail.png` | Two compact lines |
| 8 | P2 | Two filled button colours in one table: Confirm is purple, Mark ready is teal. | `orders.png` | One filled style |
| 9 | P2 | Search placeholders are 4.3:1 contrast, below the 4.5:1 WCAG AA minimum. | Detector `low-contrast` | Fixed in the shell |
| 10 | P2 | Three-level surface (lavender page, white shadowed cards, grey filled table headers) gives a "card soup" look. | All pages | Flat panels, quiet header rules |
| 11 | P2 | "Payments & settlements" wraps onto two lines in the sidebar at 1280–1440 px. | `v1/1440x900/*.png` | Fixed |
| 12 | P2 | ₹14,939 appears three times on the Overview (KPI, Sales report, delivered orders). | `overview.png` | Not changed (left for your call) |
| 13 | P3 | Phone Overview has a flat type scale (adjacent steps 1.22:1). | Detector `flat-type-hierarchy` | Fixed |
| 14 | P3 | Orphaned last words in notes. | Detector `straggler` | Fixed (`text-wrap: pretty`) |
| 15 | P3 | The faint "···" row link on Overview and Orders. | Screenshots | Not changed (see section 22) |
| 16 | P3 | The no-photo placeholder letter on Product Details is in the display serif. | `product-detail.png` | Fixed |

- **No P0 issues found.**
- **Detector false positives:** the striped fixture banner (fixture builds only) and the Orders search field flagged as a "nested card" (it's a control, not a card).

## 10. Professional visual reference board

These are text references to public documentation; I took no screenshots of other products' admin screens.

| Reference | Principle taken for MYOON | Source |
|---|---|---|
| Shopify Polaris index table and badge guidance | Same-type objects in one index table; short one- or two-word status labels placed in the cell; bulk actions only where central | [Polaris index table](https://polaris-react.shopify.com/components/tables/index-table), [badge](https://shopify.dev/docs/api/app-home/web-components/feedback-and-status-indicators/badge) |
| Linear UI redesign (2024) and refresh (2026) | Treat the chrome as an "inverted L"; dim the navigation so content leads; fewer icons and softer separators | [How we redesigned the Linear UI](https://linear.app/blog/how-we-redesigned-the-linear-ui), [UI refresh changelog](https://linear.app/changelog/2026-03-12-ui-refresh) |
| Vercel Geist | A role-named type scale (heading-32 … heading-14) on one family; weights capped at semibold | [Geist typography](https://vercel.com/geist/typography) |
| Stripe Apps design guidance | Consistency over custom styling inside a financial dashboard | [Stripe Apps design](https://docs.stripe.com/stripe-apps/design) |
| Amazon Seller Central home | Lead with health and alerts. Sellers objected when quick status tabs (Pending, Shipped, Cancelled) were removed, so keep the status tabs | [myamazonguy summary](https://myamazonguy.com/news/seller-central-homepage-update/), [seller forum](https://sellercentral-europe.amazon.com/forums/t/new-layout-on-sc-again/545004) |
| Flipkart Seller Hub, Meesho Supplier Panel, Square | No reliable current public description found; not used as evidence | — |
| Saledash (Korsa), Finexy | Dribbble-style concepts; not researched, deliberately not used for an operational tool | — |

**Direction chosen:** a calm, Polaris- and Linear-like operational shell. MYOON comes through the tinted rail, Blueberry Purple for actions, Chocolate Brown text and product photography.

## 11–12. Two directions and the recommendation

**Direction A — Refined Enterprise (implemented).**
- **Look:** neutral Pearl White work area; Icy Glaze rail; flat bordered panels; KPI strip; quiet table rules; Blueberry Purple only for actions, selection and links; dense, 14 px tables.
- **Trade-off:** fast to scan and close to what sellers know from Shopify and Amazon, but expressive only in details.

**Direction B — Modern Fashion Commerce (proposed, not built).**
- **Look:**
  - a deep Blueberry rail with white navigation;
  - Chocolate Brown page titles and section headings;
  - larger, photo-led rows (64 px thumbnails, an image-first product grid on Products);
  - Soft Lavender selection;
  - variant colours shown as small labelled swatches.
- **Trade-offs:** more distinctive and fashion-aware. However:
  - it costs table density (about 20–30% fewer rows per screen);
  - it needs reliable product photos, which the fixtures only partly have;
  - colour swatches would need real colour values, and the data holds only colour names.

**Recommendation: A.**
- The portal is an Operate surface where sellers work under time pressure.
- Your brief rules out decorative styling on tables.
- B's strengths depend on product data that doesn't exist yet.
- B's photo-led product grid could be revisited for Products once real catalog imagery exists.

## 13–14. Implemented pilot and exact changed files

**Shell (`shell.css`):**
- Inter for the whole store workspace (scoped to `.shell`, so onboarding keeps its approved type).
- Icy Glaze rail and Pearl White work area.
- The current section is a white sheet; the Orders count is a solid badge.
- Rail is 248 px from 1440 px (V1: 240 px) and 224 px on laptops (as in V1), with tighter padding.
- 24 px / 650 page titles, flat panels, 4.5:1 placeholders, `text-wrap` pretty and balance.

**Shared pattern (`components.css`):**
- `.kpi-strip`: one bordered strip with hairline dividers.
- Responsive without empty cells: one row from 1100 px; 2 + 2, 3 + 2 or 3 per row below; the first cell full-width on phones when there are 5.
- Inline 16 px glyphs, amber or red on the cells that ask for attention.

**Store Overview:**
- KPI strip.
- Pipeline in three colours by who holds the order.
- Sales total in the text colour.
- Header rule instead of a filled bar.

**Orders:**
- KPI strip.
- Flat panel and quiet header.
- "Mark ready" uses the primary colour.
- Laptop tightening, so there's no inner scroll from 1024 px up.

**Order Details:**
- Compact two-line items when the panel is narrow.
- Payment facts as label/value rows.
- 16 px section titles.

**Products:**
- 6 columns: Category moved into the product line, "Updated" under the review status, and SKU parts that never break mid-code.
- KPI strip with amber and red glyphs.
- Row actions on one line at 1280 px.

**Product Details:**
- Compact variant rows.
- Inter placeholder letters.
- Flat panels.

| File (V2) | Lines + / − | Nature |
|---|---|---|
| `src/shared/styles/shell.css` | ±94 | Shell foundation |
| `src/shared/styles/components.css` | +139 | New `.kpi-strip` pattern and tones |
| `src/shared/styles/dashboard.css` | −144 / + | Overview, with the old KPI rules removed |
| `src/shared/styles/orders.css` | ±220 | Orders and order detail, with dead KPI rules removed |
| `src/shared/styles/products.css` | ±111 | Products and product detail. KPI rules fenced with `:not(.kpi-strip)` so Inventory keeps V1 |
| `src/features/dashboard/presentation/DashboardPage.tsx` | 47 | Class names, `tone` prop, pipeline colour keys |
| `src/features/orders/presentation/OrderListPage.tsx` | 25 | Class names, unused `tone` field removed, warn tone |
| `src/features/products/presentation/ProductListPage.tsx` | 97 | Class names, 8 → 6 table columns (same data), nowrap meta parts |

**Totals:** 8 files changed, +498 / −379.

**Also added:**
- `PRODUCT.md`, `DESIGN.md` and `.impeccable/config.json`.
- Four design-workspace scripts in `seller_portal/scripts/` (capture, overflow measure, rendered detect, comparison PDF). They are not part of the app or the test suite.

**Unchanged:** contracts, repositories, fixtures, tests, routes, guards, package manifests and the lockfile.

## 15. Impeccable detector results

| Scan | V1 | V2 final |
|---|---|---|
| Source, same config (Inter waived) | 1 (`side-tab`, `team.css:1114`, non-pilot) | 1 (same) |
| Rendered, signed in, 5 pilot pages at 1440×900 | 10 | **6** |
| Rendered, 5 pilot pages at 390×844 | 14 | **6** |

- **V2's 6 rendered findings:** 5 × `repeating-stripes-gradient` (the fixture-only banner) and 1 × `nested-cards` (the search field, a false positive).
- **Removed by V2:**
  - 2 × placeholder `low-contrast`;
  - all `straggler` findings;
  - the phone `flat-type-hierarchy` finding.
- **Token drift (backlog, not a regression):**
  - With DESIGN.md present, the source scan also reports 209 values that aren't on a DESIGN.md token, across all modules' CSS.
  - V1 has no DESIGN.md, so this check doesn't run on V1.
  - These findings are the backlog for tokenising the rest of the CSS when the direction is rolled out.
- Raw JSON: `docs/screenshots/impeccable-pilot/detector/`.

## 16–17. Before-and-after screenshots and comparisons

- **Screenshots:** V1 and V2 for 5 pages × 10 viewports (1920, 1440, 1366, 1280, 1200, 1100, 1024, 768, 390, 360), in `docs/screenshots/impeccable-pilot/v1/` and `v2/`.
- **Same conditions:** the same Edge browser, owner persona, store and fixture data, routes, reduced motion and full-page capture.
- **Horizontal page overflow:** 0 of 50 pages in both versions.
- **Comparison PDF:** `MYOON_Phase12_Pilot_Comparison.pdf` (cover plus 25 side-by-side pages: desktop, laptop, two tablet sizes, phone), with an explanation per page.
- **Non-pilot check:** Inventory, Payments, Analytics, Store settings, Team and Support at 1280 and 390 in V1 and V2, in `non-pilot-check/`. They render correctly inside the new shell and keep their V1 module styling.

**Measured page heights (px, V1 → V2):**

| Page | 1024 | 1100 | 1200 | 1280 | 1366 | 1440 | 1920 |
|---|---|---|---|---|---|---|---|
| Orders | 2584 → 2566 | 2204 → 2135 | 1949 → 1880 | 2042 → 1984 | 1903 → 1876 | 1953 → 1926 | 1890 → 1893 |
| Overview | 2006 → 1977 | 2006 → 1880 | 2006 → 1880 | 1151 → 1155 | 1123 → 1127 | 1140 → 1144 | 1140 → 1144 |
| Products | 2383 → 2378 | 2357 → 2272 | 2337 → 2252 | 1717 → 1468 | 1669 → 1396 | **1919 → 1428** | 1265 → 1286 |

**Other measurements (V1 → V2):**
- Overview KPI block on a 390 px phone: 346 → 221 px.
- Orders KPI block on a 390 px phone: 390 → 313 px.
- Products table body at 1440 px: 1237 → 760 px.

## 18. Regression results

| Check | V1 baseline (fresh) | V2 final |
|---|---|---|
| Contracts tests | 111 / 111 | 111 / 111 |
| Portal unit tests | 591 / 592 (known race) | **592 / 592** |
| TypeScript | 0 errors | 0 errors |
| ESLint (`--max-warnings 0`) | 0 warnings | 0 warnings |
| Production build | Pass | Pass |
| Fixture build | Pass | Pass |
| Bundle scan | 78 files / 21 rules, pass | 78 files / 21 rules, pass |
| Full Playwright regression | 472 passed, 2 intentional skips, 0 failed | **472 passed, the same 2 intentional skips, 0 failed** (12.2 min) |
| Axe tests (`a11y.spec.ts`) | 36 / 36 | **36 / 36** |
| Store-, account- and data-switching and isolation tests | 45 / 45 passed (by test title, across the 3 projects) | **45 / 45** |

**About the known race:**
- The Store Settings 250 ms timing race is unchanged and still intermittent.
- It failed 2 of 3 isolated V1 runs, and in the first V2 run.
- It passed in both final V2 runs.
- No test was changed.

## 19. Functional-parity report

**No change to:**
- routes or route guards;
- capability checks, the Owner-only Payments access check or the Analytics role check;
- query keys, repositories or fixture adapters;
- contracts, order lifecycle actions, product moderation, inventory rules, revision or idempotency handling, or fail-closed configuration.

**Kept exactly:**
- all mobile navigation (five tabs, More sheet);
- every link destination;
- every button label and its accessible name (the tests that query them pass).

**What the markup changes are:**
- class names;
- icon sizes;
- an unused `tone` field removed;
- the pipeline colour keys;
- the Products table restructure, which moves the Category and Updated values into neighbouring cells of the same row (row count and content unchanged; the unit test checks the 11 rows).

## 20. Performance and accessibility comparison

**Performance:**
- **Bundle:** 1,444,504 → 1,446,788 bytes (+2,284, +0.16%).
- **CSS:** +1,571 bytes raw, +398 gzipped. **JS:** main chunk unchanged in size.
- No new dependencies and no animation libraries.
- **Fonts:** every piece of text in the V2 store workspace renders in Inter. The Instrument Sans and Fraunces files are still bundled for onboarding, and are still requested briefly while the app shows its loading state (see section 22).

**Accessibility:**
- Placeholder contrast went from 4.3:1 to 4.5:1 or better.
- Status is always a dot plus a word.
- Focus rings, 44 px touch targets, reduced-motion handling and mobile-navigation clearance are unchanged, and their tests pass.
- Automated axe checks pass. That is not proof of full WCAG compliance; a manual screen-reader and keyboard review has not been done.

## 21. Independent design review

**How it ran:**
- An isolated reviewer ran Impeccable's critique "Assessment A". It used the screenshots and the rubric, and could not see the detector output or my reasoning.
- The detector evidence ("Assessment B") was run separately, in this session.
- This is not the skill's full two-sub-agent setup; it's declared rather than hidden.

**Scores:**

| | V1 | V2 |
|---|---|---|
| Nielsen total | 27 / 40 (Acceptable) | 29 / 40 (Good) |
| Consistency and standards | 2 | 3 |
| Aesthetic and minimalist design | 2 | 3 |
| Other eight heuristics | Equal | Equal |

**Where V2 is better:**
- the Products table;
- the compact Order Details;
- Orders fitting at 1280 px;
- one KPI pattern;
- meaningful pipeline colours.

**Where V2 was worse on the first pass, and how each was fixed:**

| Regression | Fix |
|---|---|
| Orders rows taller at 1024–1199 px | Laptop rail back to V1's 224 px. Now equal or shorter at every width |
| Recent orders Payment wrapping to three lines at 1280 px | Fixed by the same change |
| Lost urgency colour on action KPIs | Amber and red glyphs restored |
| SKUs breaking mid-code | Fixed with nowrap meta parts |

**Where the reviewer preferred V1, and what was kept:**
- Separate Category and Updated columns on very wide screens (1920 px). Products at 1920 is 21 px taller in V2. Not changed, for consistency at every width.
- V1's stronger panel separation (shadowed white cards on a lavender page). V2's hairline panels are a deliberate choice, flagged for your review.

**Problems the reviewer raised that need features or copy decisions** (not part of this pilot):
- "2 cancellation requests" and "Orders requiring action" can't be clicked, and Orders has no "Needs action" filter.
- A product returned for changes still says "Everything MYOON needs is filled in" next to an active "Submit for review" button.
- No bulk confirm.
- Terminology drift: "pickup" vs "dispatch", "boutique" vs "store", "change req.", and a "Changes" button that means "Request changes".

## 22. Outstanding issues and owner decisions

**Decisions for you:**
1. **Approve, adjust or reject Direction A.** If approved, roll the same shell and KPI and table patterns out to Inventory, Payments, Analytics, Store settings, Team and Support, then promote V2 into MYOON, with a fresh backup first.
2. **Wording:** should "Ready for pickup" (Orders) become "Ready for dispatch" (as on the Overview), or the reverse?
3. **Panel separation:** keep V2's hairline panels on Pearl White, or go back to V1's tinted page so cards stand out more?

**Known gaps:**
- Inside the V2 shell, the non-pilot modules still show V1's icon-tile KPI cards and filled table headers, so they look inconsistent until they're rolled out. Inventory shares the Products KPI classes, so it will pick up the strip easily.
- The "···" row link is faint and only on some rows.
- ₹14,939 appears three times on the Overview.
- On phones, list pages show about 1,000 px of controls before the first row.
- The backlog of 209 values not on DESIGN.md tokens, mostly in non-pilot CSS.
- Onboarding fonts (Instrument Sans, Fraunces) are still bundled and load during the brief initial loading state.
- The Store Settings 250 ms timing race (for the stabilisation work).
- The Payments table is cramped at 1280 px (non-pilot; V1 behaviour).
- On phones, full-page screenshots show the fixed bottom bar part-way down the image; this is a capture artifact, not a layout bug.
- The Impeccable skill can only be called as `/impeccable` from a session opened in `MYOON_UI_V2`. Its hook is deliberately not installed.

**Boundaries kept:** no contracts, SQL, Supabase, backend, Customer App, Admin Panel, Delivery Partner App or MYOON_RESEARCH changes; no Returns & Refunds work; no Git commits or pushes; and V2 has not been promoted.
