# 20 — Owner Decisions Register

These are commercial, legal and risk decisions the research must **not** invent. Each stage adds to this list. Nothing here is implemented until the owner answers.

Status values:
- **Open**
- **Decided (date)**: answered by the owner
- **Direction set**: the owner gave a direction, but a detail is still open

## Decided or direction set (Stage 1 owner message, 19 Nov 2026)

| ID | Decision | Owner answer | Status |
|---|---|---|---|
| OD-00 | REA setup | Defer until a stage needs it. No Node upgrade, no agent-config change | Decided 19 Nov |
| OD-01 | Commission model and rate | Undecided. Stage 1 proposes versioned policies with no default rate ([ADR-008](ARCHITECTURE_DECISIONS.md#adr-008)) | **Open** (rate, basis, rounding) |
| OD-02 | Version control | Plan a private, company-owned GitHub repository. Do not create it yet. Plan: [03c](03c_VERSION_CONTROL_AND_ENVIRONMENTS.md) | Direction set. Open: org name, approval to execute each step |
| OD-03 | Environments | Plan separate dev, staging and prod. Do not create them yet | Direction set. Open: plan tier, timing |
| OD-04 | Inventory model | Unified variant-level model "requires evaluation". Stage 1 evaluates it and recommends it ([ADR-006](ARCHITECTURE_DECISIONS.md#adr-006)) | Open: approve ADR-006 |
| OD-05 | Payment provider + split settlement | Undecided | Open: Stage 8 |
| — | Stack baseline | Keep Flutter, React, TS, Supabase, Postgres | Decided 19 Nov |
| — | Architecture style | Modular, not microservices | Decided 19 Nov ([ADR-001](ARCHITECTURE_DECISIONS.md#adr-001) pending formal acceptance) |

## Open decisions raised in Stage 1

| ID | Decision needed | Why it blocks | Proposed default (for discussion only) |
|---|---|---|---|
| OD-06 | SMS OTP provider for seller and customer phone sign-in | Real phone OTP (today it is a simulation) | Pick in Stage 3. Must support India DLT templates (to verify) |
| OD-07 | GST / PAN verification: manual review only, or a provider | Screen 2 "verified" status | Manual review at launch; provider later |
| OD-08 | Final role to permission bundles for store and platform roles | ADR-005 | Draft matrix in Stage 3 |
| OD-09 | Return and replacement policy (window, categories, who pays reverse pickup) | Returns, settlement holds | — |
| OD-10 | Seller agreement text and versioning owner (legal) | Screen 6 acceptance | Legal to provide; MYOON stores version + hash |
| OD-11 | Is store **activation** separate from **approval** (e.g. needs at least one approved product)? | Onboarding state machine | Separate, with a short checklist |
| OD-12 | Money thresholds needing a second approver (manual refunds, payouts), and the bank-change payout hold in days | Maker–checker design | Every payout batch is dual-approved; refunds above a threshold are dual-approved |
| OD-13 | Hosting provider for the Seller Portal and Admin Panel static sites | CSP and headers, deploy pipeline | Stage 11 comparison |
| OD-14 | Who holds Supabase dashboard owner access (2 named people) and the break-glass procedure | Z6 boundary | — |
| OD-15 | Order acceptance deadline and auto-cancel time | Order state machine | Stage 7 |
| OD-16 | Public stock display: exact count or coarse ("only a few left") | MY-010 | Coarse |
| OD-17 | Whether to rebuild the dev project as `myoon-dev` with new-style keys, or keep `wearnow-customer-dev` | Legacy keys deprecated by end of 2026 (S1-45) | New projects for staging and prod start on new keys; dev decision open |
