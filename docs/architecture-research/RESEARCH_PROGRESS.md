# Research Progress Tracker

Read this first when resuming in a new session. Update it at the end of every stage.

## Current position

- **Stage 1 (System Architecture) is complete (19 Nov 2026). Waiting for owner approval before Stage 2.**
- Next: Stage 2, Complete Database Architecture. The plan is in [03_SYSTEM_ARCHITECTURE.md §10](03_SYSTEM_ARCHITECTURE.md).

## Stage log

| Stage | Topic | Status | Main file(s) | Date |
|---|---|---|---|---|
| 0 | Current-state audit, REA check, methodology | Accepted by owner (19 Nov) | 00, 01, 20, 21, diagrams/00 | 19 Nov 2026 |
| 1 | System architecture | **Done, awaiting approval** | 02, 03, 03a, 03b, 03c, ARCHITECTURE_DECISIONS, diagrams/01–07 | 19 Nov 2026 |
| 2 | Database blueprint + data dictionary | Planned | 04, 05 | — |
| 3 | AuthN/AuthZ, security, RLS, threat model | — | 06, 07, 16 | — |
| 4 | Seller onboarding & verification | — | 08 | — |
| 5 | Catalog, inventory, pricing | — | 09 | — |
| 6 | Cart & checkout | — | 10 | — |
| 7 | Order management | — | 11 | — |
| 8 | Payments, commission, settlements | — | 12 | — |
| 9 | Delivery & location | — | 13 | — |
| 10 | Admin & operations | — | 14 | — |
| 11 | Infrastructure, DevOps, scaling | — | 15 | — |
| 12 | Gap analysis | — | 18 | — |
| 13 | Implementation roadmap | — | 19 | — |
| cumulative | Platform comparison, testing, owner decisions, sources | Ongoing | 02, 17, 20, 21 | — |

## Facts a resuming agent must not re-derive

- **Hosted:** one dev project, `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`), with 9 migrations (proposals 001–006 and 008–010). Everything else is local or prose ([01 §2](01_MYOON_CURRENT_STATE.md)).
- **Proposals:**
  - SQL 001–023 is in `customer_app/supabase/proposals/`;
  - 024–030 is prose in `docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md` §7;
  - 031–038 is prose in `docs/seller-platform-research/06_Database_Architecture.md`.
- **Stage 1 direction (proposed, pending approval):**
  - modular monolith in Postgres plus Edge integration layer (ADR-001);
  - scoped role assignments (ADR-005);
  - variant-only stock (ADR-006);
  - versioned commission (ADR-008);
  - section-based onboarding (ADR-009).
  - Amend 011–023 **before** hosting rather than migrating later.
- **Owner decisions of 19 Nov:**
  - REA deferred, no Node upgrade;
  - stack kept;
  - modular, not microservices;
  - commission, payment provider and commercial policies undecided;
  - GitHub organization and environments are planned only, not created.
- **Seller Portal:** fixture-only; Screens 1–6 approved and frozen; Screen 7 not started.
- **Working rules:**
  - the root workspace is not under Git, so never edit app source;
  - write only inside `docs/architecture-research/`;
  - on hosted Supabase, read-only metadata only.
- **Blocked fetches:**
  - `bytes.swiggy.com` and the Zomato blog failed to load;
  - Amazon docs host is `developer-docs.amazon`.

## Restrictions in force (whole project)

- No production DB changes, and no migrations deployed.
- No app source changes, no Seller Portal redesign, no Screen 7, no Admin Panel build.
- No unapproved installs, no Git init, no commits or pushes.
- No secrets in output.
- Hosted Supabase: read-only metadata only.
