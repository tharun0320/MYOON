# MYOON — Checkout Stage 2 Final Predeployment Gates

Assessment date: **9 November 2026**. Inspected repository: `C:/Users/Tharun/customer_app`.
Only permitted hosted target: **wearnow-customer-dev / `lwjkngivfhgkliqiucwv`**.

**Recommendation: CONDITIONAL PASS for the hardened schema proposal's technical readiness; NO-GO for immediate deployment or fixture activation.** B1–B3 are corrected in the inspected proposal. Gate A still lacks verified backup/recovery and exposed-schema evidence. The B4 fixture plan fails Gate C as written. Each gate below requires its own decision; this report authorizes none of them.

This assessment used repository reads, official-source research, project metadata and explicit hosted `BEGIN READ ONLY` catalog/count queries. `transaction_read_only = on` was observed. No VOLATILE RPC was executed, including Cart/Address list or quote/status functions. No hosted data, schema, app configuration or device was changed. The only new file is this report. No migration, fixture, account, order, payment, Git staging, commit or push was created.

## 1. Evidence and source identity

Read the B4 decision review, original hosted-readiness assessment, B1–B3 local-fix report, architecture and the actual complete Proposal 010; also inspected the relevant migrations, Flutter configuration/contracts, checkout action, fixture/discovery constraints and existing local test logs. The filename supplied as `B4_DECISION_REVIEW\\.md` resolves to the existing normal filename below.

| Source | SHA-256 of inspected bytes |
|---|---|
| `supabase/proposals/010_checkout_quotes.sql` | `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D` |
| `docs/MYOON_CHECKOUT_STAGE2_B4_DECISION_REVIEW.md` | `7C8A5642DDC8CABE58CC42E85F51C89AFDE7ED32E11FA2B61F6DBFCA603AA431` |
| `docs/MYOON_CHECKOUT_STAGE2_HOSTED_READINESS.md` | `99E0C97279A945E3A9750A4BD9E94C9D56579C35B82DDB506E8746BC5BCBF200` |
| `docs/MYOON_CHECKOUT_STAGE2_HOSTED_BLOCKER_FIXES_LOCAL.md` | `969C53B28588DD513C180D46BB2CBA66A7016ABF822486133FEBA30D634D3B03` |
| `docs/MYOON_CHECKOUT_STAGE2_ARCHITECTURE.md` | `F7FF61305FF8248D067B5647445CAB158C4AA13B4D86B5770EB2390701009B07` |
| `lib/features/checkout/domain/checkout_quote_models.dart` | `A9EFA8B6D05BB419D04AE2C5B6A3A43DBD5F637911731C08589C7A45697E1055` |
| `lib/features/checkout/data/checkout_quote_config.dart` | `07DBA06527BBCDAC38C17C3695B693FD621C32054468565A7869D4CF8042569F` |
| `lib/features/checkout/data/supabase_checkout_quote_repository.dart` | `C2EAD2B93358A122B852AD287BFEA4CC0F143786F0601E379C68A285A60A2BBF` |

**Expected Proposal 010 checksum: MATCH.** The older readiness report assessed pre-hardening hash `D07B28CAEB2F43E56D882666B3B9651227CB0463B97FCEBFDEFAF9CED21A6A30`; its B1–B3 FAIL must not be attributed to the current hash. Conversely, correcting those defects does not establish hosted acceptance or approve B4's fixtures.

## 2. Fresh hosted preflight

### Target and migration baseline

Project metadata confirms the exact name/ref above, region `ap-south-1`, status `ACTIVE_HEALTHY`, PostgreSQL `17.11.0.003`. Health is availability evidence only, not backup or restore evidence. No production connection was inspected.

The hosted migration list contains these eight entries, with no 007 or 010:

| Stage | Hosted version and name | Stored SQL SHA-256 |
|---|---|---|
| 001 | `20261029172036_create_profiles` | `34A6C9CD2D2E7A04F378CB27E5EE5FDDB4AD54EA3DC40013A8C16E74FEE97AF8` |
| 002 | `20261104060738_home_catalog` | `4FC463B44209FD7D93C3621852C16FF306E7D6587F900C716A168D8A7F2D594C` |
| 003 | `20261105085901_store_hours_exception_fix` | `498F20AD201DC15471C738956477BEC3A02BE2DFE87ABA2719FE396F95AC82F5` |
| 004 | `20261105183422_search_catalog` | `5FD05215EC0ED30F935055D83A8EFB1EE01B079441FFF19CE2633E46FD88F1BB` |
| 005 | `20261106053715_search_stores` | `68B143985339B84979EB60E23F36A63AD50536B3EB299A391151C7C84BD7C51B` |
| 006 | `20261106175528_product_details` | `9A86CC1214A2FD563B6184E9BBB21178918052E584127EC7053BEC1D840E15D2` |
| 008 | `20261107071409_cart` | `7361CCEB2F0A14D403BC244631FA2F67B7466FF96FF342BEA989823243260BD0` |
| 009 | `20261107135333_customer_addresses` | `BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4` |

These stored hashes match the baseline recorded by the preceding readiness work. That work compared stored hosted SQL to local migration files: 001/002/003/005/009 matched bytes; 004/006/008 had documented comment/header/blank-line differences with matching ordered non-comment SQL. This assessment refreshes the stored hashes and preserves all local files; it does not claim eight byte-identical local/hosted migrations or rewrite history to make them identical.

### Dependencies, collisions and customer boundaries

| Check | Evidence / result |
|---|---|
| Required relations | `auth.users(id uuid)` and nine public source tables exist: `profiles`, `stores`, `products`, `product_offers`, `product_variants`, `offer_variant_stock`, `customer_carts`, `cart_lines`, `customer_addresses`. All nine public tables have RLS enabled. |
| Required identity/helper functions | `auth.uid()` and `cart_private.item_status(text,text,integer)` exist. Helper existence was inspected without executing it. |
| Column/key compatibility | Fresh column/type and PK/unique/FK metadata confirms text store/product/offer/variant identities, UUID customer/Cart/address identities, paise bigint prices, nullable variant stock quantities, offer/product composite keys and customer-owned Cart/Address keys. Proposal dependencies are compatible with the inspected baseline. |
| Object collisions | No proposed relation/index-name collisions, public quote function name/overload collisions, `checkout_private` schema or `checkout_revision_%` triggers found. Policies require new tables that do not exist. Recheck immediately before any future application. |
| Existing Cart/Address RLS | `customer_carts_read_own`, `cart_lines_read_own`, `customer_addresses_read_own`: authenticated SELECT only, using `auth.uid() = user_id`. |
| Existing table privileges | Anon has no SELECT/INSERT/UPDATE/DELETE/TRUNCATE on those three customer tables. Authenticated has SELECT only; direct writes and TRUNCATE denied. |
| Existing RPC/private boundaries | Eight public Cart/Address functions are INVOKER, authenticated-executable and anon-denied. Twelve inspected private functions are DEFINER; only intended entry points permit authenticated execution; internal helpers deny it. All twenty have fixed empty search paths. Private schema USAGE is authenticated-only, not anon. This is catalog evidence, not a fresh JWT journey. |
| Customer/catalog integrity | Aggregate counts remained **1 customer Cart, 0 addresses, 9 products** across read-only inspections. No customer row contents were retrieved or changed. Counts are not a content checksum or a guarantee that other clients were idle. |
| Proposed fixture store | `store-stage2-tn` does not exist. |
| Proposed fixture products | None of `prod-apparel-low`, `prod-apparel-high`, `prod-accessory`, `prod-exempt` exists. No real merchant products were substituted. |

No whole-database equivalence claim is made. The earlier rehearsal's comparison of 87 columns, 66 constraints, twenty function definitions/security/grants and nine source-table RLS/ownership records remains historical local compatibility evidence, not a deployed 010 schema.

### Operational checks that remain UNVERIFIED

| Check | Status / required evidence |
|---|---|
| Actual PostgREST exposed-schema list | **UNVERIFIED.** Inspected database/role settings did not expose the authoritative list; connected project metadata does not provide it. Confirm `public` is exposed and `checkout_private`, `cart_private`, `address_private` are not. Schema USAGE grants do not prove API exposure configuration. |
| Backup availability and latest successful backup | **UNVERIFIED.** No backup identifier, completion timestamp, coverage or downloadable/recoverable snapshot was verified. |
| PITR capability, window and retention | **UNVERIFIED.** Do not infer paid-plan/PITR capabilities from project health or the existence of a restore tool. |
| Restore authority, procedure, destination and recovery test | **UNVERIFIED.** Identify authorized operator, documented steps, preservation of later customer writes and recovery-time/data-loss expectations. No restore was attempted. |
| End-to-end hosted quote JWT/timeouts/concurrency | **NOT TESTED.** Proposal 010 is absent; invoking existing VOLATILE functions would exceed this assessment. Prior database timeout metadata is not an HTTP acceptance test. |

## 3. Review of the B4 synthetic configuration

**Gate C finding: FAIL as a complete executable acceptance plan.** The shown column names and most scalar values fit hardened 010, but the snippets are incomplete, not safely isolated and contain unsupported statutory/verification assertions. No snippet was executed.

### Exact schema and dependency review

| B4 snippet | Actual-schema finding |
|---|---|
| A — store insert | Its five columns exist. A new approved store would be created. Omitted `is_demo` defaults to false; `is_verified` also defaults false. The name's synthetic suffix does not control discovery. |
| B — tax profile | All listed columns exist. Revision 1/current true, state `33`, regular/inclusive, delivery rate 1800 and verification labels satisfy relevant checks. Store FK requires A. Generated profile UUID is not captured in the proposal. Technical acceptance of these fields does not verify registration or tax treatment. |
| C — policy | UUID `10000000-0000-0000-0000-000000000001`, store FK, revision 1, ACTIVE + EXPLICIT_PIN_ALLOWLIST satisfy B1. Values are base 10,000 paise, minimum 50,000, free threshold 300,000, TTL 900 seconds. They are proposed testing values only. The text “authorized for dev testing only” is not owner authorization. |
| D — zone/PIN mappings | Zone UUID `20000000-0000-0000-0000-000000000001` references that policy. Code/name/fee 12,000 and enabled flag fit constraints. PINs 600018/base, 600028/6,000 override, 600004/zone, 560001/15,000 override fit PIN/state checks. Omitted 600019 tests denial, not real-world unserviceability. Zone FK is to the zone UUID, not a composite policy/zone key; runtime also checks policy association. The shown association matches. |
| E — five HSN rules | Columns/rates/ranges fit checks. IDs would be generated but are not recorded. There is no store FK or uniqueness/exclusion rule preventing overlapping HSN/date/price bands. Rules are global; same-HSN overlap is a semantic conflict even when UUIDs differ. Historical dates/source assertions need correction below. |
| F — four classifications | Columns exist; product FK requires four absent products. NULL variants are legal, with `UNIQUE NULLS NOT DISTINCT(product_id,variant_id)`. The classification table has no variant FK; non-NULL values would require explicit product/variant consistency verification. As written F fails its product FK. |
| Missing catalog/transaction prerequisites | No products, offers, availability, optional variants/variant stock, authorized user/profile, synthetic saved address or store-scoped Cart/line setup is defined. No authenticated identity is named or authorized by B4. A tax classification alone cannot make a quote READY. Existing customer Cart data must not be repurposed. |
| Collision status | Proposed store/product IDs are absent now. Policy/zone/HSN/classification tables do not yet exist, so their future row-ID/revision/current/overlap checks are **NOT VERIFIABLE yet**. Offers, variants, user, address, Cart, line and request IDs are not specified. Repeat exact collision checks after Gate B and before any Gate C write. |

### Discovery and verification-label risks

Approved stores are readable through existing catalog policies; store search permits approved matching stores. Home/Search serialize demo metadata rather than universally excluding demo rows. Missing coordinates can exclude a particular nearby result, but do not isolate the store from every discovery surface. Active products/offers needed for quote eligibility can likewise enter product discovery.

Setting `is_demo = true` and clear TEST ONLY names would improve labeling, but **would not establish access isolation**. Setting the store to draft avoids approved discovery and also prevents genuine quote eligibility. No isolated-fixture capability can be inferred from an ID prefix.

The sample GSTIN `33AABCM1234F1Z4` passes the proposal's format and mod-36 checksum algorithm (checked offline). **Actual GST registration, status and invoice entitlement are UNVERIFIED.** Mathematical validity neither proves a real registration nor guarantees that this plausible identifier is unassigned. Do not treat it as verified merchant data, create a real seller identity, or query/use another person's registration as a fixture.

`gst_registered = true`, `tax_invoice_eligible = true`, `verification_status = 'verified'`, `verified_at = now()` and a plausible “Pvt Ltd” name can be mistaken for onboarding evidence. The current quote path needs technically accepted tax configuration for READY; a synthetic provenance string does not turn that into legal approval. Any future isolated arithmetic fixture must explicitly record the owner-approved test exception and never represent these fields as real merchant verification. Ordinary unverified business profiles must continue to fail closed.

### Historical tax provenance and assumptions

The B4 rows must not be called verified statutory configuration:

- **6204 apparel:** dating the ₹2,500 / 5%-18% scheme to `2024-01-01` with only Notification 01/2017 is incorrect historical provenance. The legacy CBIC table shows the earlier ₹1,000 split at 5%/12%; that historical table is not a complete current-rate authority. [CBIC historical goods-rate table](https://cbic-gst.gov.in/hindi/gst-goods-services-rates.html).
- The Ministry of Finance identifies Notification 09/2025-Central Tax (Rate), dated 17 September 2025, as superseding 01/2017. Merely citing 01/2017 does not establish the later rate or its effective date. [Ministry of Finance notification FAQ](https://www.pib.gov.in/PressReleasePage.aspx?PRID=2168426).
- The CBIC-hosted reproduction of 09/2025-Integrated Tax (Rate) contains the ₹2,500 apparel/footwear bands and takes effect on 22 September 2025. That supports the timing of the footwear example, not certification of every 6403 product or all amendments through November 2026. Footwear thresholds are per pair, so a future fixture must explicitly define one unit as one pair. The original CGST PDF could not be retrieved through its linked endpoint during research; full classification/current applicability remains **UNVERIFIED**. [CBIC-hosted 09/2025 IGST text](https://courier.cbic.gov.in/ECCS/advisory/2025/NOTIFICATION%20NO.%209_2025-INTEGRATED%20TAX%20%28RATE%29%20-1759486719.pdf).
- **4202:** a blanket “handbags & leather goods, 18%, from 2024” row does not establish the exact article/material classification, applicable exceptions, legal commencement or current amendments. Mark those claims **UNVERIFIED** pending authoritative classification review; do not assume every 4202 article has the same treatment.
- **Exemption:** `prod-exempt` with `is_exempt = true` has no cited legal basis, eligibility facts or exemption notification. It can exercise a technical branch only under an explicitly approved isolated test assumption. Omit it from the minimum hosted smoke; never describe it as a legally exempt merchant product.
- **Delivery tax:** 1800 bps and tax-inclusive delivery are **testing assumptions**, not an established SAC/composite-supply decision. Explicitly entering 18% does not resolve the legal question in B4 section 6. The implementation derives delivery inclusion from the store's `tax_model`; it has no independently configured delivery-inclusive/exclusive basis. B4's `subtotal + fee` formula applies to its inclusive, zero-other-charge example; it is not a universal tax formula or confirmation that current catalog prices include tax.

No rates, fees, free-delivery funding, invoice eligibility, COD capability or other business values have been approved by this report. No statutory certification is offered.

### Minimum model for a separately approved future acceptance test

1. Start with one clearly labeled synthetic store, one active variantless product, one active INR offer with confirmed offer-level availability, quantity one, one policy, one explicit PIN and one tax classification/rule/profile. A NULL variant avoids unnecessary variant/stock fixtures for the first smoke. Add boundary-price, multi-store, variant and interstate scenarios only under their own exact approved manifest.
2. Bind a new test-only Cart for that store and one synthetic address to an **already authorized authenticated development identity** through existing APIs. Capture exact owner UUID without logging session tokens or personal address information. No new accounts, fabricated `auth.users` inserts, physical-phone account switch or reuse of the existing customer Cart is authorized. A second genuine JWT identity requires separate authorization.
3. Define exact IDs/returned IDs for every row, creation order, row values, effective ranges, expected statuses, request UUIDs and cleanup dependencies before approval. Capture generated profile/rule/classification/Cart/address/quote/line IDs. Recheck both UUID collisions and overlapping HSN/current-revision constraints.
4. Resolve isolation first. A genuinely isolated development environment/branch is the cleanest option but would need separate owner approval for creation, cost and target; none is created or selected here. Alternatively the owner must explicitly accept a bounded shared-dev test window, clearly labeled discoverable fixtures, paused other test clients, no affected nonfixture HSN consumers and controlled retirement. That alternative is **not strict access isolation**. No silent discovery/RLS redesign is proposed.
5. Keep legal assertions out of the evidence: record any technically “verified” fixture flags as an owner-approved arithmetic-test exception, not real seller registration, merchant approval, service coverage, statutory exemption or tax advice. If the owner requires both zero shared-discovery exposure and the current shared target with no isolation changes, Gate C remains blocked.

### Cleanup that preserves history

Before any cleanup, enumerate exact fixture row IDs and owner, stop test requests/retries, prove no operation remains in flight and compare unrelated customer counts/state using an approved privacy-safe plan. Only the fixture's Cart lines/Cart and address may be removed through authorized paths; never clear all rows for the user, HSN or PIN. Preserve unrelated defaults and the existing customer Cart.

Quote history changes what can safely be deleted: quotes retain FKs to store, policy and tax profile; quote lines cascade only with quote deletion. Quote `address_id` is intentionally not an address FK, retaining request binding after address deletion. Deleting the user would cascade quote history and is not a cleanup strategy.

Retain quote/request history and dependency-revision tombstones under an explicitly approved retention policy. Where references remain, retire the exact fixture store from approved discovery, deactivate its product/offer, suspend the fixture policy and retire applicable fixture configuration rather than deleting referenced store/profile/policy rows. Review global HSN consumers before deprecating exact rule IDs. Catalog/config retirement also bumps global revisions and can invalidate other quotes; schedule accordingly. A later purge or destructive cleanup requires its own approval. Do not promise exact-once address creation across deletion/restart: the delayed-create retry issue remains a production blocker.

## 4. Exact proposed migration manifest

This manifest is for the hash in section 1. The authoritative definitions remain the unchanged proposal. There is **no versioned 010 migration yet**. A future artifact would be `supabase/migrations/<workflow-generated-version>_checkout_quotes.sql`; its actual timestamp/version must be recorded when separately authorized, not invented now.

Dependencies: preserve the complete applied 001–006 → 008 → 009 baseline; PostgreSQL UUID generation, SHA-256/JSONB facilities and `UNIQUE NULLS NOT DISTINCT`; existing `auth.uid()`, `auth.users`, nine source tables and Cart eligibility helper. **007 is neither required nor authorized.** No new extension, service, Orders/payment table, merchant fixture or tax/business configuration seed is part of 010.

### Schema, tables and constraints

One new schema: `checkout_private`. Nine new tables: eight public and one private. Every UUID primary key below defaults to `gen_random_uuid()` except the composite-key tables; public tables have `created_at timestamptz NOT NULL DEFAULT now()`.

| Table | Column/constraint inventory |
|---|---|
| `public.store_delivery_policies` | UUID `id` PK; text `store_id` FK stores CASCADE; bigint positive `revision` default 1; boolean `is_current` default false; `status` in UNCONFIGURED/ACTIVE/SUSPENDED; `coverage_mode` in EXPLICIT_PIN_ALLOWLIST/POLICY_NOT_READY/SUSPENDED; nullable nonnegative bigint `base_fee_paise`, `min_order_paise`, `free_delivery_threshold_paise`; integer `quote_validity_seconds` 60–86400; nullable `approval_notes`; created timestamp. UNIQUE(store_id,revision). Named CHECK `store_delivery_policies_active_coverage_check`: ACTIVE requires EXPLICIT_PIN_ALLOWLIST. |
| `public.store_delivery_zones` | UUID PK; `policy_id` FK policy CASCADE; `code` matching lowercase letters/digits/underscore/hyphen; trimmed `name` length 1–80; nullable nonnegative `fee_override_paise`; boolean `is_enabled` default true; created timestamp. UNIQUE(policy_id,code). |
| `public.store_serviceable_pincodes` | Composite PK(policy_id,postal_code); policy FK CASCADE; postal_code regex `^[1-9][0-9]{5}$`; nullable zone UUID FK SET NULL; nullable nonnegative fee override; required two-digit `destination_state_code`; `is_active` default true; created timestamp. No composite same-policy zone FK. |
| `public.store_tax_profiles` | UUID PK; store FK CASCADE; positive revision default 1; current false; trimmed legal name 1–200, nullable trade name 1–200; nullable format-checked GSTIN; `gst_registered` true by default; two-digit seller state; taxpayer type regular/composition/unregistered/sez, default regular; tax model inclusive/exclusive/exempt; delivery rate bps 0/500/1200/1800/2800; invoice eligible true by default; verification unverified/verified/suspended/rejected, default unverified; nullable verified timestamp/source; created timestamp. UNIQUE(store_id,revision). GSTIN registration is not a database CHECK. |
| `public.hsn_rate_rules` | UUID PK; HSN regex 4–8 digits; required description; nonnegative bigint min piece price default 0; nullable max ≥ min; rate bps 0/300/500/1200/1800/2800; required effective_from, nullable effective_to ≥ from; verification unverified/verified/deprecated, default verified; required source_notification; created timestamp. Global table; no unique/exclusion constraint on overlapping bands. |
| `public.product_tax_classifications` | UUID PK; product text FK CASCADE; nullable text variant with no variant FK; 4–8-digit HSN; `is_exempt` false; verification unverified/verified/rejected default unverified; created timestamp. UNIQUE NULLS NOT DISTINCT(product_id,variant_id). |
| `public.checkout_quotes` | UUID PK; owner UUID FK auth.users CASCADE; required request UUID, canonical fingerprint, store text FK NO ACTION, address UUID without FK, PIN/two state codes and interstate boolean; status CHECK listed below; nullable reason_code/reason; currency INR only; pricing columns below; nullable policy UUID FK NO ACTION/revision and tax-profile UUID FK NO ACTION/revision; required JSONB quote_payload; created/required expiry/nullable superseded timestamps. UNIQUE(user_id,request_id). No CHECK asserting expiry > creation or a complete pricing equation; runtime/client validation supplies those boundaries. |
| `public.checkout_quote_lines` | UUID PK; quote UUID FK CASCADE; required product/offer text and nullable variant text are historical identity snapshots without source-catalog FKs; 4–8-digit HSN; quantity 1–10; positive bigint unit_price_paise/line_total_paise; allowed goods tax bps set above; required is_tax_inclusive; nonnegative taxable_value_paise/tax_paise; nonnegative cgst/sgst/igst default 0; created timestamp. |
| `checkout_private.dependency_revisions` | Composite PK(scope,scope_id), text scope/ID; nonnegative bigint revision default 0. Initial rows only: `(catalog,*)` and `(configuration,*)`, revision 0. Per-user Cart/Address rows arise later. No customer policy or direct table grant. |

Quote pricing columns are: required nonnegative `subtotal_paise`; nullable nonnegative `delivery_fee_paise`, `total_payable_paise`; default-zero nonnegative `delivery_fee_discount_paise`, `tax_included_in_subtotal_paise`, `added_goods_tax_paise`, `cgst_paise`, `sgst_paise`, `igst_paise`, `delivery_tax_paise`, `delivery_cgst_paise`, `delivery_sgst_paise`, `delivery_igst_paise`, `other_charges_paise`, `discount_paise`; nullable `delivery_fee_waiver_reason` restricted to EXPLICIT_ZERO/THRESHOLD_WAIVER.

Quote-table status CHECK allows exactly: READY, ADDRESS_REQUIRED, CART_EMPTY, DELIVERY_UNAVAILABLE, DELIVERY_POLICY_UNAVAILABLE, MINIMUM_ORDER_NOT_MET, STOCK_CHANGED, PRICE_CHANGED, TAX_CONFIGURATION_INCOMPLETE, CHARGES_CONFIGURATION_INCOMPLETE, QUOTE_EXPIRED, QUOTE_INVALIDATED, QUOTE_UNAVAILABLE, REQUEST_CONFLICT, RETRYABLE_CONFLICT, UNAUTHORIZED. This is the persisted column constraint, not an assertion that every early RPC error is stored as a row or that local Flutter-only states are database members.

Eight explicitly named indexes, in addition to automatic PK/unique indexes:

| Index | Definition |
|---|---|
| `store_delivery_policies_current_idx` | UNIQUE(store_id) WHERE is_current |
| `store_serviceable_pincodes_lookup_idx` | (postal_code,policy_id) WHERE is_active |
| `store_tax_profiles_current_idx` | UNIQUE(store_id) WHERE is_current |
| `hsn_rate_rules_lookup_idx` | (hsn_code,effective_from,min_piece_price_paise) |
| `product_tax_classifications_lookup_idx` | (product_id,variant_id) |
| `checkout_quotes_current_user_store_idx` | UNIQUE(user_id,store_id) WHERE superseded_at IS NULL |
| `checkout_quotes_lookup_idx` | (user_id,store_id,expires_at) |
| `checkout_quote_lines_quote_idx` | (quote_id) |

### Ten function identities, execution modes and grants

All functions fix `search_path = ''` and qualify application relations. Omitted volatility is PostgreSQL's VOLATILE default. No order/payment/purge/rate-limit RPC is introduced.

| Exact identity | Return / mode / volatility | Client execution after migration |
|---|---|---|
| `checkout_private.bump_dependency()` | trigger / DEFINER / VOLATILE | None |
| `checkout_private.request_fingerprint(uuid,text,uuid)` | text / DEFINER / VOLATILE | None |
| `checkout_private.lock_owner()` | uuid / DEFINER / VOLATILE | None |
| `checkout_private.validate_gstin(text)` | boolean / DEFINER / IMMUTABLE | None |
| `checkout_private.resolve_hsn_rate(text,bigint,date)` | TABLE(rule_id uuid,hsn_code text,rate_basis_points integer,description text,source_notification text) / DEFINER / STABLE; date defaults current_date | None |
| `checkout_private.calculate_line_tax(bigint,integer,integer,text,boolean)` | TABLE(taxable_value_paise,tax_paise,cgst_paise,sgst_paise,igst_paise), all bigint / DEFINER / IMMUTABLE | None |
| `checkout_private.quote_owned(text,uuid,uuid)` | jsonb / DEFINER / VOLATILE | authenticated only |
| `checkout_private.status_owned(uuid)` | jsonb / DEFINER / VOLATILE | authenticated only |
| `public.checkout_quote(text,uuid,uuid)` | jsonb / INVOKER / VOLATILE; store/address/request | authenticated only |
| `public.checkout_quote_status(uuid)` | jsonb / INVOKER / VOLATILE; quote | authenticated only |

The public API delegates to two privileged entry points. The owner is derived from `auth.uid()` and locked through the existing profile row; owned Cart/address and quote identity are checked server-side. Direct authenticated SQL execution of the two private entry points is intentionally possible to support INVOKER delegation, so their checks are essential and private-schema non-exposure still needs operational verification. A private namespace alone is not an authorization boundary.

Privilege/RLS manifest:

- Revoke ALL schema privileges on `checkout_private` from PUBLIC, anon and authenticated; grant only USAGE to authenticated, not CREATE.
- Revoke ALL privileges on all eight new public tables from PUBLIC, anon and authenticated. Grant SELECT only on `checkout_quotes` and `checkout_quote_lines` to authenticated. No client direct INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER grants.
- Enable RLS on all nine new tables. No FORCE RLS clause; guarded DEFINER ownership checks remain essential. Six configuration tables and the private counter have zero client policies and remain default-deny, even though the six tables physically reside in `public`.
- Create exactly two policies: `checkout_quotes_select_own` SELECT TO authenticated USING `(select auth.uid()) = user_id`; `checkout_quote_lines_select_own` SELECT TO authenticated USING existence of its owned parent quote.
- Revoke ALL on private dependency table from PUBLIC/anon/authenticated. Revoke ALL on ALL FUNCTIONS IN SCHEMA checkout_private from those roles, then explicitly revoke and grant authenticated EXECUTE only on the two private entry signatures.
- Explicitly revoke ALL on both public RPC signatures from PUBLIC/anon/authenticated, then grant authenticated EXECUTE only. Existing owner/service-role administration is not a new customer grant. No prior Cart/Address privilege or RLS policy is altered.

### Fourteen revision triggers and write-path impact

All are AFTER INSERT OR UPDATE OR DELETE, FOR EACH ROW, calling `checkout_private.bump_dependency(...)`:

| Trigger | Source table | Scope |
|---|---|---|
| `checkout_revision_cart` | customer_carts | cart / owner |
| `checkout_revision_lines` | cart_lines | cart / owner |
| `checkout_revision_address` | customer_addresses | address / owner |
| `checkout_revision_stores` | stores | catalog / global |
| `checkout_revision_products` | products | catalog / global |
| `checkout_revision_product_offers` | product_offers | catalog / global |
| `checkout_revision_product_variants` | product_variants | catalog / global |
| `checkout_revision_offer_variant_stock` | offer_variant_stock | catalog / global |
| `checkout_revision_store_delivery_policies` | store_delivery_policies | configuration / global |
| `checkout_revision_store_delivery_zones` | store_delivery_zones | configuration / global |
| `checkout_revision_store_serviceable_pincodes` | store_serviceable_pincodes | configuration / global |
| `checkout_revision_store_tax_profiles` | store_tax_profiles | configuration / global |
| `checkout_revision_hsn_rate_rules` | hsn_rate_rules | configuration / global |
| `checkout_revision_product_tax_classifications` | product_tax_classifications | configuration / global |

Semantic no-op/timestamp-only updates are ignored. Owner locks precede ordered dependency-row SHARE locks; revisions detect deletion/recreation and changes to catalog/configuration. They do not reserve inventory. Global revisions can invalidate another store's quotes and contend with administrative writes. Installing 010 changes future writes to eight existing public source tables even while the Flutter quote feature is off. Flag-off is therefore containment of quote UI, not removal of all database impact.

### Expected workflow/history and recovery

After Gate A closes and the owner approves Gate B for the exact target/hash/manifest, use the existing single-versioned-migration workflow: generate one 010 timestamp, copy the exact reviewed SQL, verify its byte checksum, review only that artifact, recheck baseline/collisions, and apply that one migration transaction through the approved migration operation. No general database push, pending-proposal batch, 007, reset or reseed.

The proposal has no outer BEGIN/COMMIT and expects the migration runner's atomic transaction. It is an apply-once CREATE migration, not an idempotent rerun script. Success should add exactly one history row named `checkout_quotes` after 009, with the recorded version and applied SQL identity. No earlier migration/history entry may change. If tooling normalizes stored SQL, record and reconcile the representation rather than silently claiming byte equality.

Failure before commit should leave no partial 010 objects/history. After commit, disable quote activation if necessary, stop affected test activity and diagnose the exact write path. Use a reviewed forward repair or separately approved narrowly scoped rollback only after inventorying quote/history/FK dependencies. Removing triggers/grants or dropping tables would itself require approval. Whole-project restore can overwrite later customer Cart/address writes and is not a harmless rollback. No recovery readiness is claimed until Gate A evidence exists; no rollback script, automatic purge or restoration is authorized here.

## 5. Evidence scope and outstanding design decisions

Current assessment executed **no Flutter, SQL behavior, emulator or JWT acceptance tests**. It inspected existing evidence without modifying or rerunning the local database tooling.

| Evidence | Recorded result | Scope/limit |
|---|---|---|
| B1–B3 SQL harness logs | **830 assertions**: 299 behavior + 299 recovery reapplication + 4 rollback + 41 concurrency + 82 Cart + 105 Address; no failure lines found in these logs | Prior disposable local PostgreSQL runs, including seven reported overlapping-session races. Not hosted JWT or hosted concurrency. |
| B1–B3 focused Flutter log | **157 passed, 0 failed** | Prior checkout/address unit/widget regression, not a device journey. |
| B1–B3 analyzer log | **No issues found** | Prior local analyzer execution. |
| Earlier full Flutter baseline | **1,047 passed**, previously reported | Not rerun or recounted here; not an additional 1,047 tests executed by this audit. |
| Emulator report | Conditional pass | Existing frontend/mock/local acceptance evidence. It cannot demonstrate hosted 010 functions that do not exist. |
| This review's fresh hosted checks | Target, history, dependencies, collisions, RLS/grants/security modes and aggregate counts verified read-only | No quote issue/status call, fixture seed, authenticated acceptance or concurrency test. |

The B4 deferrals are proposals for owner review, not approved decisions. The current SQL still allows in-place administrative configuration edits; revisions invalidate quotes but do not enforce append-only publication. HSN rule overlaps are not constrained. Global epochs are coarse. There is no quote-issuance rate limiter or approved retention/purge procedure. Hardcoded zero additional adjustments do not establish business approval of discounts/charges. Delivery tax basis and merchant price inclusion remain unconfirmed. These require explicit acceptance for any tightly bounded development test and further design/business/security decisions before production.

B4's illustrative rate-limit/purge SQL is not in 010 and must not be deployed with it. Its proposed 20-per-window limit and 30-day purge are not approved requirements; the shown pre-insert `count > 20` example would also need a boundary review. A retention requirement does not itself authorize pg_cron or a 30-day deletion policy. One client does not eliminate contention with admin/catalog writes. No Stage 3 work is authorized to resolve these findings.

Source quote activation defaults off and requires both `MYOON_CHECKOUT_QUOTE_BACKEND` and `WEARNOW_NEW_DEV_AUTH_APPROVED`. This does not verify installed APK flags or constrain every valid project ref. Future activation must positively verify this development URL/ref, preserve existing live Home/Search/Categories/Product/Cart/Address settings and the existing authenticated session, and enable only the separately approved quote feature. Do not turn off existing authentication merely because its source default is false. Live Checkout's Place Order action remains disabled when live Cart or quote mode is active; preview routes do not implement real orders or payments. Home Delivery only remains required.

## 6. Four independent approval gates

### Gate A — Hosted schema, backup and recovery readiness: HOLD

- **Evidence:** Correct development identity; unchanged eight-migration baseline through 009; compatible dependencies; no 010 object collisions; current customer RLS/grants inspected; 1 existing Cart untouched.
- **Blockers:** Authoritative exposed-schema configuration, backup/PITR availability/latest completion/retention, restore rights and a recovery procedure are **UNVERIFIED**. A healthy project does not close them.
- **Exact proposed next action:** Obtain read-only dashboard/operator evidence of those settings and backup records; name the recovery operator and document a restoration/forward-repair plan that protects later customer writes. Recheck schema/history immediately before Gate B. If evidence cannot be supplied safely, keep A on hold.
- **Potential data changes:** None for closing this review gate. Backup enablement, plan changes, exports containing customer data, restore rehearsal or environment creation would need a separately scoped authorization; they are not silently included.
- **Cleanup/recovery:** No test data to clean. Keep recovery evidence private and credential-free; do not run a restore to prove readiness during this assessment.
- **Owner approval:** **Still required** for the operational readiness/recovery plan after evidence is available. Approval cannot substitute for missing evidence and does not approve B, C or D.

### Gate B — Final migration artifact: CONDITIONAL PASS, NOT AUTHORIZED

- **Evidence:** Exact checksum matches; manifest above; hardened B1 constraint/runtime guard, default-deny configuration and explicit private/public function revokes; compatible fresh hosted baseline; prior local rehearsal/regression evidence.
- **Blockers:** Gate A open; explicit acceptance or revision decision on B4's remaining development risks; versioned artifact/version has intentionally not been created. Refresh target/history/collision checks at execution time.
- **Exact proposed action:** Once separately approved, create one version-controlled byte-verified 010 artifact and apply only that transaction to `lwjkngivfhgkliqiucwv`, keeping app quote activation off. Verify stored history/checksum, all nine RLS tables, exact grants/policies/functions/triggers and unchanged existing permissions/counts read-only afterward. Do not issue quote/status RPCs at this gate.
- **Potential data changes:** Nine tables, ten functions, eight explicit indexes, two policies, fourteen revision triggers, schema/grants and two initial global counter rows; one migration-history entry. No fixture/catalog/customer business rows seeded, but future existing-table writes invoke new triggers.
- **Cleanup/recovery:** Atomic failure rollback; after successful commit, containment and reviewed forward recovery preferred. No blanket DROP or restore over customer writes. Gate A must supply an actual recovery path.
- **Owner approval:** **Still required** for this exact hash, manifest, target and application step. B approval does not authorize fixtures, authenticated writes, app activation or any other proposal.

### Gate C — Synthetic fixtures and authenticated tests: FAIL AS WRITTEN / HOLD

- **Evidence:** Schema comparison, absent fixture store/products, missing offer/identity/address/Cart setup, discovery/global-HSN analysis, offline GSTIN checksum and primary-source provenance review.
- **Blockers:** B4 incomplete FKs/setup; no approved test identity; no discovery/global-rate isolation decision; misleading verification/tax assertions; unrecorded generated IDs; no history-preserving exact cleanup manifest. Gate B is not applied.
- **Exact proposed action:** First prepare and review a corrected minimal, non-executed fixture manifest using section 3. Only after its separate approval and Gate B verification may exact authorized synthetic rows and JWT requests be created. Define READY/denial, retry, ownership, mutation/invalidation and independent-session concurrency evidence. Separate database role simulation from genuine JWT testing; second-account tests require a second authorized identity.
- **Potential data changes:** Only individually approved fixture store/product/offer/configuration, owned synthetic address and separate store Cart/line, quote/history/counter records. No new account, real seller, existing merchant edit or modification of the existing customer Cart.
- **Cleanup/recovery:** Exact IDs/owner/in-flight checks; remove only approved transient fixture data; retire referenced configuration/catalog rows and retain request/history/tombstones until an explicit retention decision. No broad deletes or account deletion.
- **Owner approval:** **Still required**, independently for identity, fixture values/isolation, authenticated writes and cleanup. The current B4 snippets are not suitable for approval without correction. No one has authorized their execution in this review.

### Gate D — Development app activation and emulator acceptance: HOLD

- **Evidence:** Quote flag off by default; authenticated repository/model boundary; safe non-READY behavior from earlier contract work; live Place Order disabled; prior conditional emulator report.
- **Blockers:** Gates A/B/C incomplete; no hosted quote JWT/functional/concurrency acceptance yet; no approved quote-enabled build or current installed-build inspection.
- **Exact proposed action:** After separate approval and hosted tests, build an explicitly development-targeted Pixel 8 configuration with the quote flag enabled, retaining existing approved live flags and session/data. Use normal Home → Cart → Home Delivery navigation and only the authorized synthetic fixture. Verify READY/non-READY/unknown/expired/invalidated states, refresh/restart, address/Cart mutation, ownership, totals and disabled Place Order. Capture privacy-safe evidence and report results honestly. No physical phone interaction is authorized here.
- **Potential data changes:** Approved build/launch configuration and emulator installation/state only at this gate; quote issuance/status may write quote/history rows and revisions, so test request scope must already be authorized by C. No orders, payments, reservations or Store Pickup.
- **Cleanup/recovery:** Turn the quote feature off in the approved dev build if needed while retaining authentication/app data and server history. This does not remove database triggers or authorize database rollback. Fixture retirement follows C's plan.
- **Owner approval:** **Still required**, separately for development activation and emulator testing. No A/B/C approval implies D or Stage 3 authorization.

## 7. Repository preservation and validation

| Item | Initial | Final |
|---|---|---|
| Branch / HEAD | `main` / `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e` | Unchanged |
| Upstream / intended remote | `origin/main` / `https://github.com/tharun0320/MYOON-Customer-App.git` | Unchanged |
| Local tracking comparison | HEAD vs locally recorded origin/main: 0 ahead / 0 behind | Unchanged; no fetch or claim of fresh remote-tip verification |
| Tracked modifications | 12 | 12, preserved |
| Untracked files | 539 | 540, including only this new report |
| Total porcelain entries | 551 | 552 |
| Staged changes | None | None |
| Existing nonignored file inventory | 1,713 | Same 1,713 files excluding this new report |
| Existing-file aggregate SHA-256 | `650D64BCCECB28B63EEDF75A189FED5D5B1B231374345C8F91956F6060E977A5` | Same |

The aggregate sorts unique tracked/untracked nonignored paths, hashes each existing file's bytes, joins `path + space + SHA256` entries with LF, then hashes the UTF-8 manifest. No file-backed checkpoint or diagnostic artifact was created. It covers the inventoried source/evidence, not ignored build caches or Git metadata.

The twelve existing tracked changes are the AI/handoff/feature documents, address-phone acceptance report/test, existing current-screen capture, distance formatter/test experiment, and Checkout models/draft/screen/address-section files. All 539 pre-existing untracked files, including proposals/tests/reports/artifacts, remain local and unstaged. No attempt was made to classify them for a commit. No frozen screen, backend SQL, launch configuration or migration was edited.

Executed `scripts/ai/Test-AiSystem.ps1`: **PASS**, exit 0; 20 skills/mirrors, required documents, 40 frontmatters and 540 existing local links verified. Its offline check does not fetch external URLs or anchors. Final source-preservation verification matched all 1,713 pre-existing inventoried files and the aggregate above; index entries remain zero, versioned migration count remains eight, and Proposal 010 still has the expected hash. Application/analyzer/SQL suites were not rerun for this report-only task.

## 8. Decision requested

**Next gate: A only.** Obtain the missing backup/recovery and exposed-schema evidence, then request explicit approval of Gate A's operational plan. Do not apply 010 while A remains unresolved. B needs an independent exact-artifact deployment approval; C needs a corrected isolated-fixture/authentication approval; D needs a separate development activation approval. No production-readiness claim is made. Stop here; do not begin Stage 3.
