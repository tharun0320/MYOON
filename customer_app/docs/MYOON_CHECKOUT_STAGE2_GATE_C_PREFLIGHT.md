# MYOON Checkout Stage 2 — Gate C preflight

9 November 2026. **BLOCKED / NOT EXECUTABLE for full hosted acceptance.**

**Owner update:** the existing Google account ending `9e58a2d5` is now designated
MYOON-GATE-C-TESTER; its existing Cart/line must be preserved. The account guard
in the previous hidden seed must not be bypassed. The current plan is
[local isolation first](MYOON_CHECKOUT_STAGE2_GATE_C_LOCAL_ISOLATION_PLAN.md),
still awaiting approval. Earlier statements below about no designated account
are historical and superseded; hosted fixture/READY isolation remains blocked.

Target inspected read-only: **wearnow-customer-dev**, `lwjkngivfhgkliqiucwv`.
Gate B is deployed. Gate C identity, isolation, fixture writes, tests and retirement
are separate approvals. No such writes were performed in this review.

## Owner clarification

The owner confirmed that **no separate developer test account is authorized**.
Do not use the owner's personal account, an existing customer account, or infer
authorization from the presence of two Auth users. Do not request passwords,
OTPs or tokens. Do not create accounts, change RLS or modify this shared database
without specific approval. Gate C remains blocked until account and isolation
plans are explicitly approved.

## Read-only evidence

- Project identity matches; PostgreSQL 17.11; migration `20261109122703` exists once.
- Nine checkout tables, ten functions and fourteen revision triggers are present.
- All **87 insert-column references** in the prepared hidden fixture exist in the
  actual hosted schema. Cart composite owner/line FKs, offer/product FKs,
  Auth-owner dependencies, nullable variant handling and configuration FKs were inspected.
- Existing state: **1 customer Cart, 0 addresses, 2 Auth users, 2 Profiles**.
  Existing Cart retry records are customer state, not test fixtures.
- No proposed fixture ID collisions were found in the checked store/product/offer,
  Cart/line/address and tax/policy/rule/classification IDs. Configuration and HSN
  tables currently contain no business fixtures. Recheck immediately before any seed.
- Live discovery RLS is `stores.status = 'approved'`, `products.is_active`, and
  active offers belonging to approved stores. Neither `is_demo` nor a synthetic
  name restricts customer access.
- Quote implementation requires an approved store and eligible catalog data.
  A draft store returns `DELIVERY_UNAVAILABLE / STORE_UNAVAILABLE` before pricing.
- RPCs verified: `checkout_quote(text,uuid,uuid)`,
  `checkout_quote_status(uuid)`, `address_save(jsonb,uuid,boolean,uuid)`,
  `address_delete(uuid)`, `cart_mutate(text,uuid,text,text,integer,text)`.

One read-only metadata query initially used an incorrect Cart retry-table name;
it failed without writing. Inspection identified `cart_private.requests` and the
corrected read-only query succeeded. No retry records were read into the report.

## Existing fixture specification review

Reviewed [the synthetic specification](MYOON_CHECKOUT_STAGE2_GATE_C_SYNTHETIC_FIXTURES.md)
and [the earlier gates review](MYOON_CHECKOUT_STAGE2_PREDEPLOY_GATES.md).
The specification's claims that identity/discovery isolation are resolved are
**not supported**. A shared-dev quiet window and later suspension do not prevent
exposure during the test. `is_demo=true` is a label, not an access boundary.

Other corrections required before execution:

- Replace assumed identity with an explicitly authorized dedicated account and
  genuine normal sign-in. No fabricated `auth.users` records or account switching
  on the owner's phone.
- Include exact Cart, line and address setup, deterministic IDs, owner binding,
  request IDs and retained quote IDs. Generated tax/rule/classification IDs in
  the older example are not a complete retirement manifest.
- The old `cart_clear` instruction is incorrect: use `cart_mutate` with
  `p_operation='clear_store'` and the exact fixture store. Direct customer address
  deletion is restricted: use `address_delete` with the exact authorized UUID.
- A policy with `status='SUSPENDED'` returns
  `DELIVERY_UNAVAILABLE / DELIVERY_SUSPENDED`, rather than the old example's
  `DELIVERY_POLICY_UNAVAILABLE`. Assert actual deployed status/reason pairs.
- Taxes below are arithmetic assumptions only. Do not certify the example GSTIN
  as registered or merchant-approved, or claim legal HSN/rate/exemption validity.
  Do not add global real-HSN rules on the shared development project.

## Recommended isolation and exact setup sequence — approval required

**Use a separate, clean, non-production Supabase test project**, subject to owner
approval of creation, cost, project identity, region and retirement. Do not clone
customer/Auth data. A branch that copies existing data is not automatically safe.
No project or branch was created or selected by this review.

1. Owner approves the isolated environment and its separate target reference.
   Provision it only after that approval. Apply only reviewed existing schema
   migrations in dependency order (001–006, 008, 009, 010), with a separate exact
   manifest and approval; exclude 007, data imports and unreviewed seeds. Inspect
   existing migration seed contents before approving the bootstrap. This is not
   authorization to apply anything to the current development project.
2. Owner approves **one dedicated developer test account** in that environment,
   its purpose and retention. Owner creates/signs into it manually through the
   normal supported Auth flow using contact details they control. Verification
   happens privately in the normal UI. No passwords, codes or tokens are supplied
   to this chat or an ad-hoc terminal. If normal sign-in requires unsupported
   provider setup, stop and propose that separately.
3. Use a separate emulator installation/profile for this isolated target after
   separate build/config approval. Do not touch the vivo, current login, app
   data or existing development configuration. Verify the authenticated SDK's
   current user matches the approved identity without exporting its session.
4. Rebind/review the fixture SQL's endpoint guard to the newly approved target;
   do not remove guards or reuse these shared-dev scripts on another target.
   Approve exact fixture IDs, synthetic values, test mutations and retirement.
   Recheck schema, IDs, empty account and all nonfixture HSN consumers.
5. Seed the isolated test catalog, policy, synthetic address and store Cart.
   Initially leave the store draft, product/offer inactive and tax unverified.
   Run hidden-store/anonymous/foreign-owner denial checks first.
6. Only on the isolated environment, after a separate explicit acceptance-data
   approval, activate the fixture store/product/offer and mark the synthetic tax
   profile/rule/classification technically verified for arithmetic tests. This
   is a test exception, not a real seller/legal certification. Record a run
   manifest and verify zero non-test users can enter the isolated environment.
7. Execute genuine authenticated tests through the existing Supabase session and
   SDK/PostgREST transport. Do not extract tokens into logs or request them from
   the owner. No client adapter/build has been implemented or enabled here.
8. Two-user RLS evidence needs a **second separately approved test-only account**
   and isolated installation/session. Without it, report cross-user tests BLOCKED.
9. Stop clients/retries, verify outstanding requests settled, capture exact run
   IDs and retire as below. Retain evidence and history. Do not automatically
   delete the environment or accounts.

This plan changes no current RLS policies or customer data. No READY-capable
fixture is safe to activate in the current shared project under the owner's
strict discovery-isolation requirement. Naming, missing coordinates, omitted
hours or zero marketing placement do not solve direct API discovery exposure.

## Prepared local artifacts and proposed data manifest

- [Hidden fixture SQL](../supabase/fixtures/checkout_gate_c_hidden_seed.sql): psql
  draft with endpoint/identity/dependency guards, atomic plain inserts, no upsert,
  no Auth creation, collision failure, hidden assertions and default ROLLBACK.
  It is **not an approved instruction to run against shared dev**, and cannot
  produce READY. Runtime rehearsal remains pending in the isolated environment.
- [Retirement SQL](../supabase/fixtures/checkout_gate_c_retire.sql): exact fixture
  retirement, owner/marker/consumer guards, bounded transaction and default
  ROLLBACK. No deletes, account removal or history purge.
- [Request-contract generator](../scripts/checkout/Test-GateCQuote.ps1): emits
  eighteen prepared test cases. Despite its filename, it does **not execute
  acceptance tests**, connect to a service, prompt for credentials or acquire a
  session. A genuine authenticated runner remains to be approved/prepared.

Minimal candidate: **11 rows in 11 tables**, before automatic revision writes:

| Record | Exact candidate ID / key | Initial posture |
|---|---|---|
| Store | `gate-c-010-store` | draft, demo, not verified |
| Product | `gate-c-010-product` | inactive, demo, not featured |
| Offer | `gate-c-010-offer` | inactive; INR 150000 paise; offer availability true |
| Delivery policy | `c0100000-0000-4000-8000-000000000001` | current, explicit PIN allowlist; arithmetic-only |
| PIN | policy above + `600018` | state `33`; no zone or fee override |
| Tax profile | `c0100000-0000-4000-8000-000000000002` | unverified, inclusive test model, no invoice eligibility |
| Rate rule | `c0100000-0000-4000-8000-000000000003` | unverified, synthetic code `99999999`, 500 bps |
| Classification | `c0100000-0000-4000-8000-000000000004` | unverified; NULL variant; no exemption |
| Address | `c0100000-0000-4000-8000-000000000008` | approved test owner only; clearly TEST ONLY |
| Cart | `c0100000-0000-4000-8000-000000000009` | same owner + fixture store only |
| Line | `c0100000-0000-4000-8000-000000000010` | same Cart/owner; exact offer/product; NULL variant; quantity 1 |

The address uses `MYOON GATE C SYNTHETIC TEST`, `TEST ONLY - 1 Example Lane`,
Chennai/Tamil Nadu, PIN 600018 and format-only `9999999999`. No calls/SMS.
No additional address or variant/stock rows are needed for this first variantless
offer. Availability is the offer's confirmed boolean; do not invent stock units.
The seed requires the approved identity to have no existing Cart/address/quote or
Cart retry state. It refuses to clear existing state to meet that prerequisite.

## Authenticated acceptance matrix — PREPARED, NOT RUN

All READY tests below require the isolation/activation approvals above. Quote
issue/status calls are not read-only: READY persists quote/line snapshots, and
status checks may update expiry/invalidation. Each independent case obtains a
fresh request UUID and baseline quote; after changing inputs, restore only the
exact fixture baseline, accept revision increments and obtain a new request UUID.
Never reuse an old READY result after a dependency mutation.

| Case | Exact intended action / assertion |
|---|---|
| Pricing/tax | Quantity 1, price 150000, inclusive goods 500 bps, fee 10000, inclusive delivery 1800 bps. Goods tax 7143 (CGST 3572 + SGST 3571), delivery tax 1525 (763 + 762), informational tax 8668, payable **160000**; no double addition. Assert `pricing.total_payable_paise`, not a non-existent READY top-level total. |
| Delivery | Approved test address PIN 600018 succeeds; edit ONLY fixture PIN to 600019 via `address_save`, expect `DELIVERY_UNAVAILABLE/COVERAGE_UNAVAILABLE`; restore. No city-wide coverage. |
| Missing / zero fee | Exact fixture policy `base_fee_paise=NULL`: `DELIVERY_POLICY_UNAVAILABLE/DELIVERY_FEE_UNCONFIGURED`; explicit zero: READY total 150000. Restore 10000. |
| Minimum / threshold | Policy minimum 150001 -> shortfall 1, non-READY; restore 50000. Threshold 150000 -> zero delivery, total 150000; restore 300000. |
| Tax configuration | Fixture profile verification -> unverified: `TAX_CONFIGURATION_INCOMPLETE`; restore approved technical test flag. Also unverify only its classification/rule in independent cases; assert missing classification/rate denial. No real exemption claim. |
| Replay | Same owner/request/store/address/unchanged dependencies -> same quote UUID, values and expiry; one retained row for that owner/request. Changed canonical inputs/dependencies with old request -> `REQUEST_CONFLICT`, no payable total. |
| RLS | Own quote/line visible. Separately approved user B sees zero user A quote/line/address rows; foreign `checkout_quote_status` -> QUOTE_UNAVAILABLE and foreign-address quote -> ADDRESS_REQUIRED; anonymous RPCs denied. Do not substitute SQL role simulation for genuine JWT results. |
| Price / stock | Exact fixture offer price -> 150001: old status PRICE_CHANGED; restore. Availability -> false: STOCK_CHANGED; restore. NULL-variant flow only; no claim of variant-stock coverage. |
| Invalidation | Change fixture quantity to 2 via `cart_mutate(set_quantity)`; old quote invalidated; restore 1. Change fee to 10001 or fixture address line2; old quote invalidated; restore. Triggers can bump global catalog/config revisions. |
| Expiry | Wait until actual server expiry (fixture TTL 60 seconds), then QUOTE_EXPIRED, no payable total. Do not edit stored quote timestamps. |
| Supersession | New request for unchanged fixture yields new quote; previous status QUOTE_INVALIDATED/QUOTE_SUPERSEDED. Preserve history. |
| Isolation / safety | Existing shared-dev data is untouched; no Orders/payments, inventory reservation, Place Order or app-flag activation. Independent-session concurrency, second-store and configured-variant acceptance require an expanded separately approved manifest; not covered by this minimal seed. |

Prepared numbers are **synthetic arithmetic assumptions**, not customer charges,
statutory rates, a registered GSTIN, or real delivery serviceability. HSN
`99999999` is a deliberate test namespace, not a claimed legal classification.

## Exact future writes requiring approval

1. Isolated project/schema bootstrap, then one dedicated Auth identity + automatic
   Profile/session records; second identity only for approved isolation tests.
2. Eleven exact candidate fixture rows above, plus catalog/config and owner
   dependency revisions generated by existing triggers.
3. Isolated-only store/product/offer activation and three synthetic tax
   verification changes. Current shared-dev activation is **not proposed**.
4. Test-only changes to policy fee/minimum/threshold/status, offer price and
   availability, line quantity, address PIN/line2 and tax verification flags,
   each on exact fixture IDs, plus restores of those values.
5. Quote issue/replay/status operations: generated quote/line records,
   supersession/expiry/invalidation lifecycle and revision state. Cart mutations
   create private idempotency records. Preserve and record their exact run IDs.
6. Exact fixture retirement and authenticated `clear_store`/`address_delete`.
   Any later purge, account deletion or environment deletion needs its own approval.

## Post-test retirement

Stop test clients and retry queues first. Confirm no requests/retries remain in
flight; a provided SQL switch alone does not prove quiescence. Record exact
owner/fixture/request/quote IDs privately. Recheck labels, ID ownership, affected
HSN consumers and unrelated state. Run the reviewed exact-ID retirement **before**
clearing the fixture Cart (the retirement guard uses that Cart's owner binding).

Retirement suspends the fixture store/policy, deactivates product/offer/PIN,
retires its tax profile and deprecates/rejects only its exact rate/classification.
These existing triggers invalidate quotes; schedule within the isolated window.
Keep all quote/line/request history, revision counters, store/profile/policy FK
targets and any retry tombstones. Do not delete Auth users or broad HSN/PIN rows.

Using the same authorized SDK session, call `cart_mutate` with
`p_operation='clear_store'`, a new request UUID, `p_store_id='gate-c-010-store'`,
and other optional mutation arguments NULL. Then `address_delete` ONLY
`c0100000-0000-4000-8000-000000000008`. Verify absence with fresh owner reads.
Never clear every Cart/address for the user. Retry-after-delete remains a required
production fix; stopping clients does not prove exact-once behavior across restart.

## Verification and readiness

Hosted work was metadata-only within explicit read-only transactions. No quote
RPC, fixture insert, account creation, download, migration or app activation was
executed. SQL insert columns/FKs were inspected, not runtime-executed. Local
PowerShell parsing, request-contract generation and static artifact safety checks
passed: **20 checks, 0 failures**, with **18 prepared request contracts** and
**0 hosted acceptance tests executed**. The shared documentation validator also
passed (20 skills, 40 frontmatters, 542 existing local links). This is static
verification, not a SQL execution rehearsal or authenticated acceptance pass.
No Flutter changes or app tests needed.

**Gate C: BLOCKED.** First approve a dedicated identity and a clean isolated
environment plan. Actual target, setup cost, approved account count, bootstrap
manifest, technical synthetic-tax exception, exact test scope, retention and
retirement must be settled before any writes. Genuine authenticated acceptance
has not passed. Do not start Gate D, enable Flutter Checkout or begin Stage 3.
