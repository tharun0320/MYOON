# MIOON Seller Platform Research

Started 17 November 2026. Research only: nothing in `customer_app`, `seller_portal`, `admin_panel`, the migrations or hosted Supabase is changed by this work.

This folder **extends** [`../MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md`](../MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md) (12 Nov 2026, "the S0 report"). The S0 report already covers open-source marketplace references (Mercur, Medusa, Vendure, Saleor, Spree, Basejump), the MYOON schema map, RLS rules, proposals 024–030 and a stage plan. This folder adds what S0 did not cover: **how the large commercial seller platforms behave**, their **public APIs**, and the gaps that evidence exposes in MYOON's plan. Where S0 already answers a question, these documents link to it rather than repeat it.

## Files

| File | What it answers |
|---|---|
| [01_Platform_Research.md](01_Platform_Research.md) | Per-platform evidence: Amazon, Flipkart, Meesho, Shopify, Myntra |
| [02_Complete_Feature_Inventory.md](02_Complete_Feature_Inventory.md) | Every seller feature area A–F, with purpose, flow, failures, data and MIOON equivalent |
| [03_Frontend_and_UI_Analysis.md](03_Frontend_and_UI_Analysis.md) | What can and cannot be known about each frontend; MIOON frontend decisions |
| [04_API_and_Integration_Analysis.md](04_API_and_Integration_Analysis.md) | SP-API, Flipkart API, Shopify Admin API patterns; credential types; MIOON API contracts |
| [05_Backend_Architecture.md](05_Backend_Architecture.md) | Backend responsibilities implied by the features; modular monolith on Supabase |
| [06_Database_Architecture.md](06_Database_Architecture.md) | Entity model and phased migrations, as a delta on the existing schema |
| [07_Security_and_Infrastructure.md](07_Security_and_Infrastructure.md) | Security, compliance, reliability, CI/CD, environments |
| [08_Competitor_Comparison.md](08_Competitor_Comparison.md) | Feature-by-feature matrix and adopt / avoid list |
| [09_MIOON_Technical_Blueprint.md](09_MIOON_Technical_Blueprint.md) | Decisions with problem, inspiration, fit, alternatives, difficulty, cost |
| [10_MIOON_Implementation_Roadmap.md](10_MIOON_Implementation_Roadmap.md) | Phases 1–6 mapped onto the existing S-stages |
| [11_Sources_Evidence_and_Unknowns.md](11_Sources_Evidence_and_Unknowns.md) | Source log with access dates, evidence labels, gaps register |
| [12_Architecture_Diagrams.md](12_Architecture_Diagrams.md) | Mermaid: architecture, flows, state machines, ER |

## Evidence labels (used in every file)

| Label | Meaning |
|---|---|
| **VERIFIED** | Read in an official source (developer docs, help centre, open-source repo) or observed directly on a public page in this research, with the source in file 11 |
| **STRONGLY INFERRED** | Follows directly from a verified fact (for example, an API that returns a field implies the backend stores it) |
| **WEAKLY INFERRED** | Plausible from indirect signs; treat as a lead |
| **UNKNOWN** | No usable evidence. Logged in the gaps register |
| **PROPOSAL** | A recommendation for MIOON. Never a claim about a competitor |

## Step 0 — Tool verification (17 Nov 2026)

| Check | Result | Evidence |
|---|---|---|
| REA repository | Exists: `morluto/rea`, MIT, not archived, pushed 17 Nov 2026. MCP entry `npx -y rea-agents@6.9.0 mcp` | `gh api repos/morluto/rea`, `mcp.json` read through the GitHub API |
| REA MCP server in this session | **Not connected.** No `rea` server is registered; tool search for REA tools returned nothing | Session tool list |
| REA skill installed locally | **No.** No `reverse-engineer-anything` skill under `~/.claude` | Directory search |
| REA runtime prerequisite | **Not met.** REA needs Node 22.x ≥ 22.23.4, 24.x ≥ 24.22.1, or ≥ 26.12.1. This PC has Node **24.22.0** | `node --version`; REA README "What you can analyze" |
| REA capabilities relevant here | Only two apply to web seller portals: **Websites** (page structure, scripts, network observation in a Chrome-family browser) and **Saved network captures** (HAR / SAZ). Everything else (native binaries, APKs, firmware) is out of scope. REA does not grant access to anything: it observes what the operator can already open | REA README capability table |
| Native analysis providers (Ghidra, Hopper, IDA, Kuna) | Not installed, and not needed: no binary is in scope | — |
| Built-in browser (Claude desktop) | Available. Used for public pages only | Session tools |
| GitHub CLI | Available, authenticated read of public repos works | `gh api` calls above |
| Seller accounts on any platform | **None.** Every logged-in seller screen is out of reach; those findings come from official help pages and API docs and are labelled accordingly | — |

### Missing REA setup (for the owner, optional)

REA would add little that the built-in browser cannot already do for **public** pages. It becomes useful if the owner later records a HAR of **their own** authorised seller session (for example a real Flipkart seller account) and wants it analysed. To enable it:

1. Upgrade Node.js to 24.22.1 or later (or 26.12.1+).
2. Run setup from a trusted directory outside this project, review the proposed config changes, approve, then restart Claude:

```bash
npx rea-agents@latest setup
```

3. Confirm the `rea` MCP tools appear in a new session.

Setup edits agent configuration and installs a package, so it was **not** run as part of this research.

## Research plan

Bounded stages, each finished before the next starts:

1. **Amazon** — SP-API (authorisation, Orders, Listings, Feeds, Reports, Notifications, Finances, rate limits, restricted data tokens) and Amazon.in seller registration requirements.
2. **Flipkart** — Flipkart Marketplace Seller API docs; Seller Hub onboarding requirements (GSTIN, PAN, bank, pickup).
3. **Meesho** — Supplier Panel public pages and help content (zero-commission model, onboarding, returns).
4. **Shopify** — Admin GraphQL API (cost-based rate limits, bulk operations, webhooks with HMAC, OAuth), Polaris (public design system).
5. **Myntra** — Partner portal public pages; expected to be the thinnest evidence.
6. **Synthesis** — feature inventory, comparison matrix, then MIOON blueprint, database delta, security, roadmap and diagrams.

Rules applied throughout: public pages and official docs only; no login attempts, no probing of private endpoints, no credential extraction, no bypassing bot protection; every claim carries a label; every source logged with its access date.
