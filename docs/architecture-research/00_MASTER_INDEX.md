# MYOON Architecture Research — Master Index

Started 19 November 2026. **Research only.** Nothing in `customer_app`, `seller_portal`, `packages`, `admin_panel`, `rider_app`, migrations or the hosted Supabase project is changed by this work. No migrations are executed, nothing is committed or pushed.

Resume point for any agent: read [RESEARCH_PROGRESS.md](RESEARCH_PROGRESS.md) first.

## Relationship to earlier research (do not duplicate)

This workspace is the **umbrella** for the backend blueprint. Three earlier bodies of work already answer parts of it. Every new file links to them instead of repeating them, and records where it disagrees.

| Earlier work | Date | Covers | How this workspace uses it |
|---|---|---|---|
| [MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md](../MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md) ("S0 report") | 12 Nov | Open-source references (Medusa, Vendure, Saleor, Mercur, Spree, Basejump), schema map, capability matrix, proposals **024–030** (prose only) | Baseline for Stages 2, 3, 5, 10 |
| [seller-platform-research/](../seller-platform-research/README.md) (01–12) | 17 Nov | Amazon SP-API, Flipkart, Meesho, Shopify, Myntra seller evidence; proposals **031–038** (prose only) | Baseline for Stages 1, 4, 8; its source log is reused |
| [security-research/](../../security-research/) (01–15) | 17 Nov | Threat model, findings **MY-001…MY-014**, remediation roadmap, test cases, release checklist | Baseline for Stages 3 and 12; findings are re-checked, not rewritten |
| [customer_app/docs/](../../customer_app/docs/) (~140 reports) and [customer_app/docs/ai/](../../customer_app/docs/ai/) | 27 Oct – 12 Nov | Per-feature backend reports, gates, acceptance evidence | Primary evidence for current state |

## Files

Status: `done` · `plan` (investigation plan written, research not started) · `—` (not started).

| # | File | Stage | Status |
|---|---|---|---|
| 00 | [00_MASTER_INDEX.md](00_MASTER_INDEX.md) | — | done |
| 01 | [01_MYOON_CURRENT_STATE.md](01_MYOON_CURRENT_STATE.md) | 0 | done |
| 02 | [02_PLATFORM_COMPARISON.md](02_PLATFORM_COMPARISON.md) | 1–10 (cumulative) | Stage 1 section done |
| 03 | [03_SYSTEM_ARCHITECTURE.md](03_SYSTEM_ARCHITECTURE.md) | 1 | done (awaiting approval) |
| 03a | [03a_DOMAIN_BOUNDARIES.md](03a_DOMAIN_BOUNDARIES.md) | 1 | done |
| 03b | [03b_ARCHITECTURE_CONFLICTS.md](03b_ARCHITECTURE_CONFLICTS.md) | 1 | done |
| 03c | [03c_VERSION_CONTROL_AND_ENVIRONMENTS.md](03c_VERSION_CONTROL_AND_ENVIRONMENTS.md) | 1 | prepared, not executed |
| ADR | [ARCHITECTURE_DECISIONS.md](ARCHITECTURE_DECISIONS.md) | all (cumulative) | ADR-001–014 proposed |
| 04 | `04_DATABASE_BLUEPRINT.md` | 2 | — |
| 05 | `05_DATABASE_DATA_DICTIONARY.md` | 2 | — |
| 06 | `06_SECURITY_ARCHITECTURE.md` | 3 | — |
| 07 | `07_RLS_AND_PERMISSIONS.md` | 3 | — |
| 08 | `08_SELLER_ONBOARDING.md` | 4 | — |
| 09 | `09_CATALOG_AND_INVENTORY.md` | 5 | — |
| 10 | `10_CART_AND_CHECKOUT.md` | 6 | — |
| 11 | `11_ORDER_MANAGEMENT.md` | 7 | — |
| 12 | `12_PAYMENTS_AND_SETTLEMENTS.md` | 8 | — |
| 13 | `13_DELIVERY_ARCHITECTURE.md` | 9 | — |
| 14 | `14_ADMIN_ARCHITECTURE.md` | 10 | — |
| 15 | `15_INFRASTRUCTURE_AND_DEVOPS.md` | 11 | — |
| 16 | `16_THREAT_MODEL.md` | 3 | — |
| 17 | `17_TESTING_STRATEGY.md` | 3–11 (cumulative) | — |
| 18 | `18_GAP_ANALYSIS.md` | 12 | — |
| 19 | `19_IMPLEMENTATION_ROADMAP.md` | 13 | — |
| 20 | [20_OWNER_DECISIONS.md](20_OWNER_DECISIONS.md) | all (cumulative) | OD-00–17 |
| 21 | [21_SOURCES_AND_EVIDENCE.md](21_SOURCES_AND_EVIDENCE.md) | all (cumulative) | Stage 0–1 sources, gaps G-01–09 |
| — | [RESEARCH_PROGRESS.md](RESEARCH_PROGRESS.md) | tracker | live |
| — | [diagrams/](diagrams/) | Mermaid sources | 00 current state; 01 system; 02 domains; 03 communication; 04 trust boundaries; 05 workflows (11 sequences); 06 infrastructure stages; 07 future scalability |

Files are created when their stage starts, not as empty stubs.

## Methodology

### Evidence classes (every significant claim carries one)

| Label | Meaning | Minimum support |
|---|---|---|
| **VERIFIED** | Supported by primary documentation or readable source code | Link + access date (+ file:line for code) |
| **OBSERVED** | Seen in legitimate behaviour of an app we may use (MYOON local/dev, public pages, owner's own authorised accounts) | What was done, where, when |
| **INFERRED** | Reasonable architectural hypothesis | The facts it is inferred from; confidence High/Med/Low |
| **PROPOSED FOR MYOON** | Our own recommendation | Rationale + alternatives rejected |
| **UNKNOWN** | Insufficient evidence | Logged in the gaps register (file 21) |

Mapping to earlier labels: seller-platform-research's *STRONGLY/WEAKLY INFERRED* → **INFERRED (High / Low)**; *PROPOSAL* → **PROPOSED FOR MYOON**. Private schemas, internal endpoints or infrastructure of Amazon, Flipkart, Swiggy etc. are **never** labelled VERIFIED unless the company published them.

### Source priority (best first)

1. Readable source code under a licence that permits inspection (Medusa MIT, Saleor BSD-3, Vendure GPL-3/commercial — read, do not copy code into MYOON).
2. Official developer docs, API references, published schemas (SP-API, Shopify Admin GraphQL, Stripe, Razorpay, Cashfree, Supabase, PostgreSQL).
3. Official engineering blogs, conference talks, standards (OWASP ASVS 5, API Top 10 2023, MASVS 2, PCI DSS 4, RBI PA/PG guidance).
4. Official help-centre pages (seller onboarding requirements).
5. Observed behaviour of public pages or the owner's own authorised accounts.
6. Third-party articles — leads only, never sole support for VERIFIED.

### One strongest reference per problem

Time is not split evenly across platforms. Initial picks (refined per stage):

| Problem | Primary reference | Why |
|---|---|---|
| Data model, modules, workflows | Medusa v2 source (+ Saleor for checkout/payments) | Readable, modern, modular-monolith commerce |
| Marketplace seller APIs, notifications, finances | Amazon SP-API docs | Most complete public seller API |
| India seller onboarding (GST/PAN/bank) | Flipkart Seller Hub + Amazon.in help pages | India-specific, official |
| Admin API shape, webhooks, rate limits | Shopify Admin API docs | Best-documented admin API |
| Payments, ledger, idempotency | Stripe docs (patterns) + Cashfree/Razorpay docs (India rails, Route/Easy Split, settlements) | Stripe for theory, Indian PG for what MYOON can actually use |
| Hyperlocal delivery & dispatch | Swiggy/Zomato engineering blogs (INFERRED at best) | Only public material; private systems out of reach |
| Postgres security & RLS | Supabase + PostgreSQL docs | MYOON's actual stack |

### Twelve questions per major topic

What it does · how platforms do it · evidence · unknowns · how MYOON should do it · why · tables · API contracts · security controls · failure modes · tests · when to build. Stage files use these as section headings.

### Rules of engagement (from the brief, condensed)

- Public docs, open source, owner's authorised accounts, and MYOON local/dev only. No private systems, no auth/anti-bot bypass, no leaked data, no testing against third parties, no replay of production requests.
- Hosted Supabase: **read-only metadata** calls only (migration list, table list, advisors). No SQL writes, no `apply_migration`, no row reads of personal data.
- No secrets printed or copied. No dependency installs without owner approval (this includes REA).
- Commercial and legal rules (commission %, fees, payout schedule, agreements, KYC outcomes) are never invented — they go to [20_OWNER_DECISIONS.md](20_OWNER_DECISIONS.md).
- Customer self-pickup is out of scope.
- Each stage ends with the summary block (research completed, evidence, verified, inferred, proposed, unknowns, next stage, files, owner decisions) and **stops for approval**.
