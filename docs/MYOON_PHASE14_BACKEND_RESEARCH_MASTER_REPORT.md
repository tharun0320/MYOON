# MYOON Phase 14 — Backend Research Master Report

28 November 2026 · Research milestone · **Awaiting owner approval before Phase 15.**

Detailed documents: `C:\Users\Tharun\MYOON_RESEARCH\phase14\` (00–20). This report summarises them and does not repeat their tables.

## 1. What was investigated

- **Existing MYOON research first** (doc 02): the S0 report, seller-platform research, security research, architecture Stages 0–1, the REA Stage 1 workspace, phase reports, the Backend Readiness Register, the 9 migrations, proposals 001–023, the RPC catalog and both apps' repository interfaces. Phase 14 builds on that work rather than redoing it.
- **Commercial marketplaces**: Meesho, Flipkart, Amazon, Myntra and Shopify (docs 03–06). Phase 14 topics only; the Stage 1 reports hold the detail.
- **Open-source source code** (docs 07–09):
  - Medusa v2.22.7, Vendure v3.8.2 and Saleor 3.23.50, at recorded commits.
  - Traced end to end: order cancellation, stock reservation and locking, invitations, payment-event deduplication, and order state machines.
- **References**:
  - Supabase Auth docs: OTP, rate limits, sessions, MFA, SMS hook.
  - Razorpay Route and Cashfree Easy Split docs.
  - RBI's Payment Aggregator Master Direction and the DPDP Rules 2025, from secondary sources only.
  - OWASP standards (doc 10).

## 2. REA capabilities actually used

- **Installed version:** REA 6.9.0 (latest is 6.10.1, which adds nothing useful for MYOON; I recommend no upgrade).
- **Run 1 (worked):** `inspect-api-contract` on Vendure's Admin GraphQL schema.
  - Found 531 types and 2,044 fields.
  - Hash-bound evidence id `ev_6537aea8…`.
- **Run 2 (refused):** Amazon's SP-API models. They are Swagger 2.0, and REA's contract inspector reads OpenAPI 3 only.
- **Not used, and why:**
  - **Source code:** reading readable source directly is better evidence, and REA's own guidance says so.
  - **Browser capture:** not used, because no site was approved for it.

REA cannot recover private server code or databases from public websites, and nothing in this phase claims it did (doc 01).

## 3. What is genuinely verified

- **Source code:** every open-source claim has a commit and `file:line`, and 16 citations were re-checked (doc 20). The strongest findings:
  - **Vendure shipped an overselling race** (GHSA-8ghm-q833-cmgp). It was fixed with atomic SQL increments plus `SELECT … FOR UPDATE` in a fixed row order. The fix is tested with "two checkouts for the last unit → exactly one order".
  - **Saleor deduplicates payment events** by transaction, PSP reference and type. A replay with a **different amount** is recorded as a failure, never applied.
  - **Medusa invites:** tokens rotate and expire after 24 h, and a rotated token is rejected. The tokens are stored in plain form, so MYOON should hash them instead.
  - **Medusa locks:** checkout reservations use an application lock, in-memory by default. The order-cancel workflow takes no lock.
  - **Medusa licence:** its RBAC module and `authorize` middleware are **proprietary Enterprise code** at this commit. Earlier MYOON notes that cited them have been corrected.
- **MYOON's own SQL is already at the mature-systems standard on concurrency:**
  - Proposals 011, 020 and 021 lock rows in a fixed order, use request-id idempotency, use `SKIP LOCKED` workers, and keep `unique (provider, event_id)` for webhooks.
- **Defects confirmed in the proposals:**
  - Proposal 013 still lets sellers reject customer cancellation requests.
  - Proposal 021 still contains the unapproved 10% commission (line 922).
- **Official documentation:**
  - Supabase OTP and session limits, and the fact that session controls need the Pro plan.
  - **Razorpay Route eligibility:** more than ₹40 lakh domestic turnover in FY25 or FY26, plus a payer–payee transparency declaration, under RBI's September 2025 payment aggregator rules.

## 4. What remains unknown

- **Marketplaces:** how any of the four commercial marketplaces implements its backend, or how sellers there decide customer cancellations. Those parts sit behind logins, and bot protection was not bypassed.
- **Payment eligibility:** whether MYOON qualifies for Route, and whether Cashfree applies the same rule.
- **Regulation:** the exact RBI marketplace obligations, the TCS/TDS treatment, and the per-rule dates of the DPDP Rules.
- **Hosted Supabase today:** the read-only metadata call timed out.

All 13 open questions, with what would resolve each, are in doc 19.

## 5. How the marketplaces handle seller operations (short form)

- **Onboarding:**
  - Amazon: GST verified asynchronously, up to 72 h.
  - Flipkart: GSTIN required except for books.
  - Meesho: also accepts non-GST sellers.
  - Myntra: requires brand documents.
- **Orders:**
  - Flipkart: shipment-centric states, plus a platform-owned hold.
  - Myntra: pushes per-order accept, pack and ship deadlines.
  - Amazon: money broken down per line.
- **Settlements:**
  - Amazon: a deferred-to-released ledger.
  - Meesho: 7 days after delivery. Myntra: 15 days.
- **Size charts:** seller- or brand-supplied, with explicit units and basis, moderated like listings.

## 6. Which open-source implementations are useful

- **As pattern references:** all three.
- **As code:** none.
  - Saleor (BSD-3) could legally be reused, but it is Python/Django.
  - Vendure is GPL, so read only.
  - Medusa is MIT except its Enterprise paths.

Details in doc 14.

## 7. Existing MYOON components to reuse

- Live and local SQL:
  - the 9 deployed migrations (cart, addresses, quotes, catalog, search, hours);
  - the local proposals 008–023 for orders, cancellation, fulfilment, dispatch, handover, COD and payments;
  - their roughly 90 local SQL test files.
- The size-guide contract, which projects onto the **already deployed** customer display, so the Customer App needs no change.
- The 47-entry RPC catalog.
- Both apps' repository interfaces and the fail-closed release build.

## 8. Patterns to adapt

The seven patterns (P1–P7, doc 16):

| # | Pattern |
|---|---|
| P1 | Last-unit race tests |
| P2 | Payment amount-mismatch anomaly |
| P3 | Transactional outbox → pgmq → Edge workers |
| P4 | Explicit order transition function with typed errors |
| P5 | Hashed, rotating invite tokens |
| P6 | Deferred-to-released ledger with per-line commission snapshot |
| P7 | Platform-owned fulfilment hold with SLA timestamps |

## 9. Should Supabase remain the primary backend?

**Yes (recommendation).** Every researched pattern has a direct Postgres or Supabase mechanism (doc 11).

Keeping Supabase:
- reuses the most tested work;
- keeps one place where authorization is enforced;
- avoids adding Node, Redis or Celery services.

Adopting Medusa, Saleor or Vendure would mean rewriting working SQL and both apps' adapters. The conditions that would reopen this choice are listed in doc 11.

## 10. Must be built independently

- Seller application sections and the admin decision.
- Size-guide revisions.
- Server-side store availability.
- Team invites.
- Support tickets.
- Analytics aggregates.
- The outbox.
- **A minimal Admin Panel and the Delivery Partner App.** Both folders are empty today.

## 11. Security requirements (headline)

- **Authorization:**
  - Never authorise from JWT claims. Re-read membership, role and store status on every call, because Supabase enforces session changes lazily.
  - Use one `has_store_permission` checker everywhere.
  - Sellers can never reject a customer cancellation request.
- **Sign-in:**
  - Set OTP rate limits and CAPTCHA, and register DLT templates.
  - Require `aal2` for owner money actions and for all admin actions.
- **Database:**
  - Every `SECURITY DEFINER` function gets a fixed `search_path` and revoke-then-grant permissions.
  - Use ordered locks.
- **Payments:**
  - Verify webhook signatures over the raw body.
  - Enforce the refund cap under a row lock (MY-008).
  - Bank-account changes trigger a payout hold.
- **Storage:** private buckets with signed URLs, and a scanning decision still to make.

Full list in doc 10.

## 12. Cross-app dependencies

- Each order step needs specific apps and RPCs to cooperate; the full map is doc 13 §2.
- **Blocking gaps:**
  - no Admin Panel, which blocks approvals, moderation, escalations, support and reconciliation;
  - no Delivery Partner App;
  - Flutter's copy of the contracts is maintained by hand;
  - the hosted PostgREST version gate.

## 13. Pending owner decisions

- **Preserved:** all 40 policy decisions (15 returns, 13 payments, 12 support), plus OD-01–17 and OD-R01–R04.
- **New (11):** OD-P14-01 to 11 (doc 15). The most urgent are:
  - **Route eligibility and counsel review of RBI's payment aggregator rules (OD-P14-01/02):** these decide how sellers get paid at all.
  - **Building a minimal Admin Panel (OD-P14-08).**

## 14. Estimated effort (rough, one developer, ±50%)

| Work | Developer-days |
|---|---|
| Seller launch path, backend | ≈58–88 |
| Minimal Admin Panel | ≈15–25 |
| Payments, after the decisions are made | ≈10–15 |
| Delivery Partner App | Not estimated |

Phasing is in doc 17.

## 15. Recommended next phase

**Phase 15: Detailed MYOON Backend Audit and Architecture Planning.** Scope:
- A line-by-line audit of proposals 011–023 against the approved frontend contracts and doc 10.
- The amendment list:
  - 013: refuse seller `reject`;
  - 021: remove the `0.10` commission and the premature settlement path;
  - fix security findings MY-003, MY-004 and MY-008.
- The data dictionary.
- Final versions of ADR-005 (roles) and ADR-006 (inventory).
- A per-RPC test plan.

---

**Boundaries kept:**
- No application, contract, SQL, migration, database, deployment or payment-provider change.
- No installs and no commits.
- No third-party systems accessed beyond public docs and GitHub APIs.
- The only file written inside MYOON is this report.

**STOP. Waiting for owner approval before Phase 15.**
