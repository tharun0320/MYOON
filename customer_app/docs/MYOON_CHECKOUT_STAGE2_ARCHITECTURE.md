# MYOON — Checkout Stage 2 Architecture and Conceptual Proposal 010

Version 2.0 — 8 November 2026. **Design only; implementation requires separate authorization.**

Repository: C:/Users/Tharun/customer_app. Inspected main HEAD:
a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e.
Intended development backend: wearnow-customer-dev / `lwjkngivfhgkliqiucwv`.

## 1. Executive summary and scope

Home Delivery is the only fulfilment method. Proposal 010 will define explicit,
store-specific coverage and verified pricing/tax configuration, then issue
authenticated, server-generated quotes. A missing policy, fee or tax basis blocks
READY. Valid PIN syntax, GPS proximity, store opening hours and catalog membership
are not evidence of delivery coverage.

Use a public PostgREST RPC, narrow private privileged entry functions, immutable
configuration versions and persisted quote/line snapshots. PostgreSQL permissions,
ownership checks and revalidation protect the quote; UUIDs and comparison hashes
are not cryptographic signatures. No quote reserves stock or enables Place Order.

This revision replaces the previous draft's unsupported Chennai coverage examples,
assumed tax inclusion, illustrative customer charges, direct Flutter-to-private
RPC, hardcoded validity, instant-invalidation and zero-deadlock claims.

Only this document is edited. No application behaviour, SQL file, migration,
configuration, hosted row, device or Git history changes are authorized here.
No executable 010 file is created. Google Antigravity + Pixel 8 is the later
implementation workflow, not a test execution claimed by this document.

## 2. Verified repository facts and inspection limits

| Surface inspected | Confirmed fact and architectural consequence |
|---|---|
| [Checkout models](../lib/features/checkout/domain/checkout_models.dart) | Existing CheckoutQuote binds store, fulfilment and subtotal/charges. It has no quote ID, address ID, timestamps, revisions or server validity state. CheckoutPricing rejects non-delivery, mismatched store/currency/subtotal and incomplete charges. It cannot yet validate a live quote's lifecycle. |
| [Quote/draft providers](../lib/features/checkout/presentation/providers/checkout_draft_provider.dart) | checkoutQuoteProvider currently returns null; no quote repository/RPC adapter exists. Draft watches address identity and defaults to Home Delivery. Reuse these state boundaries rather than create a parallel checkout/cart/address system. |
| [Checkout screen](../lib/features/checkout/presentation/screens/checkout_screen.dart) and widgets | Saved address presentation, pending charges, skeleton, animated paise totals and motion tokens exist. Live Place Order remains disabled. Preview payment capabilities are examples, not verified store capabilities. |
| [Money](../lib/core/commerce/commerce_models.dart) | Integer minor units; client/parser safe maximum 9,007,199,254,740,991. Range and arithmetic checks are required server-side too. |
| [Cart migration 008](../supabase/migrations/20261107071409_cart.sql) | One cart per (user_id,store_id); offer/product identity and optional variant, quantity 1–10, up to 50 lines across stores. Public invokers call guarded private definers. Every Cart operation takes the user's profile-row lock. observed_price_paise is a warning baseline, not an authoritative price or final quote. |
| [Address migration 009](../supabase/migrations/20261107135333_customer_addresses.sql), [repository](../lib/features/addresses/data/supabase_address_repository.dart), [provider](../lib/features/addresses/presentation/address_provider.dart) | Auth-owned persistent addresses, explicit save/delete/default RPCs, shared model/provider, temporary guests and account-change guards. Address writes use the same profile-row lock. No delivery eligibility is established by address validation. |
| [Catalog migration 002](../supabase/migrations/20261104060738_home_catalog.sql) | product_offers has price_paise, nullable original_price_paise, INR currency, in_stock and is_active. products has display/category fields and active/demo flags. stores has location/status/timezone; no delivery-policy model. |
| [Product Details migration 006](../supabase/migrations/20261106175528_product_details.sql) | Variant price overrides and nullable stock_quantity exist. Variant IDs are text, not UUID. Effective selling price is variant override when present, otherwise offer price. Unknown variant quantity is not confirmed stock. |
| Existing tests and SQL files | Cart, address, Money, Checkout, navigation and security fixtures exist for reuse. There are no implemented Stage 2 tests or quote functions. |
| Local migration inventory / Git | Versioned files through 009 present; 007 is an unrelated proposal, not a versioned dependency. HEAD matches the requested checkpoint. Local handoff/status, address test/runner, distance experiment, screenshots and this untracked architecture draft differ from HEAD. Preserve them all. |

The repository has no checked-in Supabase API configuration establishing the
current hosted exposed-schema list. Historical deployment reports describe public
RPC access and denial of private schema access, but that is not a fresh hosted
check. This task did not query the hosted database, reconfirm deployment history,
inspect live catalog rows or run a device. Catalog statements above describe
checked-in schemas/contracts, not newly verified merchant data.

The earlier tax/quote assertions are therefore withdrawn. In particular,
original_price_paise is a reference/original display amount; it is not documented
proof of legally verified MRP, tax inclusion, a tax invoice or an extra discount
available at checkout.

## 3. Gaps and non-negotiable invariants

No current schema records store delivery enablement, approved coverage, delivery
fees, minimums, thresholds, tax inclusion, product tax classification or delivery
tax treatment. There is no server quote, reservation or order-placement contract.

READY requires all of: authenticated owner; own store Cart and saved address;
eligible visible catalog/offer/variant; verified availability; unchanged acknowledged
prices; confirmed coverage; complete approved delivery and tax configuration;
explicit treatment of every supported charge/adjustment; checked arithmetic and
configured validity. Null is unknown, never a zero fallback.

COD remains UNVERIFIED and unavailable for selection in live Stage 2. No COD fee
is assumed zero, and no COD charge is calculated. READY describes the scoped
delivery quote before payment selection; changing/introducing a payment method
later must revalidate charges through a separately approved flow. No current
READY response authorizes payment, fulfilment, stock reservation or ordering.

## 4. Public/private RPC design and permission matrix

### Contracts and call chain

Proposed public APIs (signatures only; not executable SQL):

- public.checkout_quote(p_store_id text, p_address_id uuid, p_request_id uuid)
  returns jsonb, contract_version=1.
- public.checkout_quote_status(p_quote_id uuid) returns the same response envelope
  after current-state validation; it does not extend expiry.

The first two quote arguments are the requested Cart/address selection. The third
is a required client-generated UUID for safe transport retries. No user ID, PIN
override, prices, fees, tax rate, stock count, totals, timestamps or quote body
is accepted from Flutter. Null address returns ADDRESS_REQUIRED; malformed types
may be rejected by PostgREST before function entry. IDs do not confer authority.

Flutter's existing authenticated Supabase client POSTs to public RPC via
PostgREST. JWT authorization selects authenticated role and auth.uid(). Both APIs
and their private entry functions are VOLATILE because they lock rows and may
persist or invalidate quote records; they must not be declared STABLE. The public
SECURITY INVOKER wrapper rejects null identity and delegates to
checkout_private.quote_owned(...) or checkout_private.status_owned(...), narrow
SECURITY DEFINER entry functions. Each independently derives auth.uid(), obtains
the profile lock and enforces ownership before reading private customer data.
Internal helpers implement coverage, calculation, snapshot and comparisons.
The wrapper returns only the typed owner-scoped response.

| Object/role | PUBLIC / anon | authenticated | Migration/controlled configuration owner |
|---|---|---|---|
| Two public RPCs | No EXECUTE | EXECUTE on exact signatures | Manage |
| checkout_private schema | No USAGE | USAGE only for invoker delegation | Manage |
| quote_owned / status_owned | No EXECUTE | Exact EXECUTE grants; identity/ownership enforced inside | Manage |
| All other private helpers, including helpers accepting user IDs | No EXECUTE | No EXECUTE | Exact internal access |
| New configuration and quote tables | No privileges | No SELECT/DML/TRUNCATE/REFERENCES | Required scoped access only |

This intentionally follows 008/009's boundary. The two private entry functions
**are SQL-executable by authenticated** because the public invoker needs that
grant. They are not Flutter endpoints and must remain outside exposed schemas.
Do not claim that every private function is uncallable. All other internal helpers
must be denied to customers, and accidental schema exposure must still not bypass
the entry functions' ownership checks.

All new functions use a fixed empty search_path and fully qualified relations,
operators/helpers where needed. Revoke default PUBLIC EXECUTE and explicit anon
grants inside the migration transaction before commit; never broadly grant all
routines or alter grants on existing 001–009 objects. Privileged function ownership
is the controlled migration owner, not a client-controlled role. Definers can
bypass RLS: every customer query therefore includes the derived owner predicate.
Never authorize using editable user_metadata.

Require public to be exposed and checkout_private to be unexposed; confirm actual
Data API configuration and schema-cache behaviour before later deployment.
Exposed schemas and SQL grants are separate controls. Supabase's
[functions guidance](https://supabase.com/docs/guides/database/functions) and
[custom-schema guidance](https://supabase.com/docs/guides/api/using-custom-schemas)
are references, not evidence that this project's settings were checked.

Ownership order: validate identity, lock own profile, find own Cart by
(user_id,store_id), find own address by (id,user_id), then evaluate visible store
and catalog. A foreign/missing address produces the same ADDRESS_REQUIRED reason
ADDRESS_UNAVAILABLE; a forged store with no own Cart yields CART_EMPTY. Never
return another owner's identity, counts, address or quote existence.

## 5. Coverage and delivery policy model

A policy is an approved immutable version for one store. Configuration has
UNCONFIGURED, ACTIVE or SUSPENDED state; no row also means UNCONFIGURED.
Only ACTIVE, approved, complete versions may confirm coverage. Each store has
at most one is_current policy version, regardless of state. Always select that
current version first, then evaluate its state; never fall back to an older ACTIVE
version when the current policy is SUSPENDED or UNCONFIGURED.

Coverage modes:

- EXPLICIT_PIN_ALLOWLIST: an enabled exact PIN mapping confirms coverage; an
  explicit denied mapping or absent PIN under this approved complete allowlist
  is COVERAGE_UNAVAILABLE.
- POLICY_NOT_READY: missing/unapproved coverage configuration yields
  COVERAGE_UNKNOWN, not a claim that the merchant has rejected the PIN.
- SUSPENDED: delivery is unavailable even if a PIN was previously mapped.

Optional zones are labels/configuration groups within one policy, not GPS-derived
polygons in Stage 2. Each PIN resolves to at most one mapping and optional zone,
enforced by uniqueness. Ambiguous/inconsistent mappings are configuration errors.
A syntactically valid PIN and store coordinates do not establish coverage.

Store approval/active catalog checks remain prerequisites; store Open/Closed
display status is not a delivery-hours promise. No courier, service window,
transit time or arrival date is invented. PIN-to-jurisdiction metadata must come
from approved coverage/tax configuration, not free-form address state or GPS.
A conflicting/unknown destination jurisdiction blocks verified tax calculation.

## 6. Deterministic delivery pricing and adjustments

Order of evaluation:

1. Authenticate/bind data, validate items/current selling prices and tax
   configuration needed to establish a comparable merchandise amount.
2. Require active confirmed coverage; suspension/unavailability wins over pricing.
3. Resolve a non-null underlying fee: explicit PIN override, else explicit zone
   override, else store base fee. Null override means inherit; explicit zero wins.
   Negative amounts, currency mismatch and invalid override ownership are errors.
4. Apply minimum order, then free-delivery threshold, using the approved threshold
   basis. The proposed supported basis is the merchandise selling-price sum BEFORE added
   tax and delivery; this basis must be approved and versioned, never silently
   changed when tax modes differ.
5. If a configured free threshold is reached, resulting delivery charge is zero
   with reason THRESHOLD_WAIVER. The underlying fee must still be configured:
   a threshold must not conceal an otherwise missing charge.
6. Resolve verified delivery-tax treatment and all adjustment states; persist
   breakdown, reason, applied policy/zone and funding metadata.

Minimum/threshold null means the optional rule is disabled only on an approved,
complete policy. It does not make a missing policy complete. Boundary comparisons
are >=: meeting a minimum permits quoting; meeting a threshold waives the fee.
A directly configured zero has reason EXPLICIT_ZERO, not THRESHOLD_WAIVER.
Missing fee gives DELIVERY_POLICY_UNAVAILABLE / DELIVERY_FEE_UNCONFIGURED.

No delivery promotion amount or subsidy budget is invented. A threshold cannot be
activated until its funding responsibility is approved. Store policies include
a confirmed adjustment state: UNCONFIGURED, NONE_VERIFIED, or REQUIRES_FUTURE_MODEL.
Only NONE_VERIFIED supports zero additional checkout charges/discounts in initial
Stage 2; another required surcharge blocks READY until separately modelled.
The catalog's original-to-selling difference is already reflected in the selling
price: never subtract it again as a quote discount.

## 7. Tax and pricing metadata: proposed, not legal assumptions

| Current value | Safe interpretation | Additional confirmation |
|---|---|---|
| original_price_paise | Nullable original/reference display price | Whether a merchant-verified MRP exists, its amount/provenance and tax meaning |
| Effective price_paise | Current selling amount in paise | INCLUSIVE, EXCLUSIVE or verified EXEMPT basis; classification/jurisdiction |
| Difference from reference price | Display difference only | Not a checkout coupon, tax exemption or platform-funded subsidy |
| stock_quantity / in_stock | Availability inputs only | No relationship to tax classification or delivery coverage |

Minimum proposed tax metadata:

- Immutable per-store tax-profile version: verification status/time/provenance,
  seller jurisdiction identifier, approved jurisdiction rule, rounding/allocation
  algorithm identifier and supported component definitions.
- Per-offer tax treatment, optional explicit variant override: price basis
  INCLUSIVE / EXCLUSIVE / EXEMPT, verified classification identifier, applicable
  jurisdiction selection, rational rate components (integer numerator and
  denominator), and verification/provenance. Unknown is a separate pending state.
- Delivery-charge tax basis and rational components in the profile, including
  treatment of a threshold waiver/discount. Do not infer it from goods.
- Optional separately verified MRP amount/provenance; preserve the existing
  reference field without relabelling it as verified MRP.
- Explicit absence/configuration of other mandatory charges. COD/payment charges
  remain outside supported selectable methods; their unknown status never means
  verified free COD.

No GST rates or classifications are inferred from product name/category, no
numeric GST percentage is seeded, and no merchant GST registration is invented.
Legal/classification, inclusive-price, component split, rounding, delivery tax,
discount funding and destination rules require merchant/client tax confirmation.
This is a data/validation design, not a regulatory determination or invoice system.

Exact calculation design (to implement later): multiply quantities by authoritative
unit selling amounts using integer/numeric intermediates; never binary floating
point. For a verified rate p/d, inclusive tax is derived from gross using gross*p/
(d+p), while exclusive tax is added from net*p/d. A verified exemption has explicit
zero tax. These are design formulas, not current catalog calculations.
Use a versioned, approved per-line rounding rule; proposed algorithm is total-tax
half-up followed by deterministic largest-remainder allocation among components,
stable ties by component code. It is NOT an approved tax policy merely because
specified here. Round goods per line, delivery separately, then sum rounded
amounts. Do not silently fall back to a different rounding rule.

Define:
S = sum(quantity * current selling price), before added tax and delivery;
I = included goods tax (informational, already in S);
A = additional goods tax for exclusive lines;
F = resolved delivery selling charge after any authorized waiver;
DI = tax included in F (informational);
DA = tax added to F for exclusive delivery treatment.
With verified absence of other adjustments, payable = S + A + F + DA.
Never add I or DI again. Tax total disclosed may be I+A+DI+DA; the existing Flutter
tax-addition field must receive only A+DA, not that informational total.
All intermediate/final amounts must be nonnegative integers within Money's safe
range; reject overflow, unsupported currency, contradictory MRP/price data or
unverified classifications. Tax incompleteness yields no final payable amount.

## 8. Conceptual Proposal 010 object inventory

Names/types below are specifications, not executable DDL. Proposed new tables all
live in checkout_private; currency initially INR to match actual catalog.

| Table | Columns and relationships | Constraints/indexes and purpose |
|---|---|---|
| store_delivery_policies | id uuid PK; store_id text FK stores; revision bigint; is_current boolean; status; coverage_mode; base_fee_paise bigint nullable; minimum_order_paise/free_threshold_paise bigint nullable; threshold_basis; funding_state; adjustment_state; quote_validity_seconds/window_seconds/max_quotes/retention_seconds integer nullable; approval metadata; created_at | Unique(store_id,revision); partial unique(store_id) where is_current, including suspended/unconfigured states; nonnegative fees/thresholds; positive revision/operational durations; retention >= request window and quote validity. ACTIVE requires approved complete fields. Owner/store index supports policy selection. No business amounts defaulted. |
| store_delivery_zones | id uuid PK; policy_id uuid FK policy; code text; enabled boolean; fee_override_paise bigint nullable; destination jurisdiction metadata where appropriate | Unique(policy_id,code), unique(id,policy_id); nonnegative override. Policy-owned immutable version; no geographic eligibility inference. |
| store_serviceable_pincodes | policy_id uuid FK policy; pincode text; availability; zone_id uuid nullable; fee_override_paise bigint nullable; verified destination jurisdiction | PK(policy_id,pincode), PIN regex [1-9] plus five digits; composite(zone_id,policy_id) FK zones prevents cross-policy overrides; nullable override means inherit. PK covers lookup. |
| store_tax_profiles | id uuid PK; store_id text FK stores; revision bigint; is_current boolean; verification state/provenance; seller jurisdiction/rule; delivery price basis/rate components; rounding/allocation version; timestamps | Unique(store_id,revision), partial unique(store_id) where is_current regardless of verification state. Select current first; pending current profile blocks instead of falling back to old verified data. Structured component JSON validates exact keys, unique codes, nonnegative integer numerators and positive integer denominators; no arbitrary expressions. No client configuration grants. |
| offer_tax_treatments | id uuid PK; profile_id uuid FK profile; offer_id/product_id text; variant_id text nullable; verification state; price basis; classification; rational component definitions/jurisdiction scope; optional verified_mrp_paise/provenance | Unique NULLS NOT DISTINCT(profile_id,offer_id,variant_id). Existing composite offer/product and variant/product FKs from006 enforce identity. Offer must belong to profile's store, checked by controlled writer and quote evaluator (not a cross-table CHECK). Exact variant rule wins, else verified offer-level rule. |
| checkout_quotes | id uuid PK; user_id uuid FK auth.users; request_id uuid; canonical request fingerprint; store_id text FK stores; cart_id uuid; address_id uuid FK addresses; cart/address/source revision snapshots; policy/profile version IDs; issued_at/expires_at timestamptz; lifecycle CURRENT/SUPERSEDED/INVALIDATED; canonical dependency snapshot/digest; typed bigint monetary totals; currency; contract_version; line_count | Unique(user_id,request_id); unique CURRENT(user_id,store_id) partial index; (cart_id,user_id) FK existing Cart key. Quote/address live-parent deletes cascade quote removal, not block address deletion. Address ownership additionally explicitly checked before insert. CHECK expiry > issue and all amounts/ranges/reconciled equation. Owner/recent-time index supports bounded issuance; expiry index supports controlled purge. |
| checkout_quote_lines | quote_id uuid FK quotes CASCADE; ordinal integer; source line/offer/product/variant identifiers; quantity; source revisions; observed/current unit price; nullable reference price; selling basis; typed net/included/added tax/gross amounts; tax-rule snapshot | PK(quote_id,ordinal), unique quote/source-line identity; qty1–10 and checked monetary bounds. Source identifiers are immutable snapshots, not cascading catalog FKs that silently remove quote lines. Parent quote owns access; snapshot item count/digest must reconcile. |

Versioned policy/profile contents and children are immutable once approved.
Only the is_current selector is mutable through the controlled activation path;
changing policy state, rates, fees or coverage publishes a new content version.
Quote policy/profile IDs have RESTRICT foreign keys so retained provenance cannot
silently disappear. An explicit variant tax row takes precedence even when pending:
it blocks readiness rather than falling back to a verified generic offer rule.
Activating/replacing a policy/profile is a controlled store-locked transaction;
the previous version remains for quote provenance. No merchant configuration UI,
customer write policy or public admin-config RPC is added in initial Stage 2.
An authorized migration/configuration owner can configure only separately approved
values; store employees are not implicitly database administrators.

### Revision support and ABA correctness

Conceptually add monotonic checkout_revision bigint counters through the future
010 to customer_carts, customer_addresses, stores, products, product_offers,
product_variants and offer_variant_stock. This does not edit historical migration
files. Counter maintenance is needed because current updated_at values do not
cover all inputs, and fingerprint equality misses A→B→A changes.

A Cart-line INSERT/UPDATE/DELETE increments its own parent Cart revision, including
mutation/Undo/merge paths. Address relevant content changes increment address
revision; default-marker-only changes need not change delivery content revision.
Catalog price/stock/visibility updates increment the relevant row. Variant insert/
delete/activation also increments the parent product revision so adding the first
configurable option invalidates a previous no-options snapshot. Store policy/tax
activation increments store revision. Deletes remain detectable by missing
dependencies or cascaded quote absence.

Use narrow fixed-path trigger functions, no customer EXECUTE, and increment on
relevant operations including restores to former values. Do not use xmin as a
durable version. Direct approved admin writes must fire these triggers too;
disabling triggers requires operational maintenance, gate-off and revalidation.

RLS enabled on every new table. Configuration tables default-deny customers.
Quotes have owner SELECT policy; line policy follows its parent owner. Nevertheless
customer table SELECT/DML grants stay revoked: reads use owner-checked RPCs.
Customer rows can never move owners. Retention cleanup has migration-owner-only
execution and cannot touch Cart/addresses/catalog.

### Proposed function/trigger list

- Public checkout_quote / checkout_quote_status: INVOKER entry wrappers.
- Private quote_owned / status_owned: only authenticated-callable privileged
  entries; no caller-supplied owner.
- Internal lock_quote_inputs, evaluate_coverage, resolve_delivery_fee,
  resolve_verified_tax, snapshot_inputs, calculate_totals, persist_quote,
  compare_quote_dependencies and serialize_quote_response: internal only.
- Internal revision triggers for the source rows/parent Cart and version activation;
  configuration validation/immutability triggers.
- Internal purge_expired_quote_history: owner-only maintenance; no automatic
  unapproved Cron, service or infrastructure deployment.

Dependencies: existing001–006,008,009 schemas/keys, auth.uid, existing profile lock
and exact-money conventions. 007 is not required. Compare hashes may use existing
pgcrypto digest as 008 does, but verify extension/schema availability locally
before implementing. No catalogue reseed or migration to 010 is performed now.

## 9. Quote lifecycle, storage, revalidation and concurrency

Only complete READY evaluations create a quote snapshot. Business-blocked attempts
return typed reasons without accumulating quote history. Required request_id binds
(user,store,address,contract version) using canonical request serialization.
An identical retry finds the same header and revalidates it; it never extends
expiry or automatically regenerates a quote after input changes. Same request ID
with different input is REQUEST_CONFLICT. A deliberate new quote uses a new key.

One CURRENT header per (user,store): a new successful quote supersedes that store's
previous header atomically, without changing another store's Cart or quote.
An unsuccessful evaluation does not make an old quote valid; status validation
must still reject changed inputs. Successful issuance rate limits count recent
headers per authenticated user under the profile lock; operational window, cap,
TTL and retention must be configured before activation. Blocked requests allocate
no unbounded rows. Bound input sizes, line counts and query time; confirm existing
gateway/connection protections rather than claiming rate limits already exist.

The suggested validity is 15 minutes, pending client approval; store policy supplies
the configured value, with no silent hardcoded default. Set issued_at from server
clock at successful completion and derive expires_at there. Enforce a documented
positive operational maximum during implementation; do not accept a client clock.
Status requests and retries do not renew validity.

Revalidate on every server use: auth/ownership, server expiry, current Cart revision/
line identities/quantities, full selected address content revision and PIN,
current visible offer/variant/stock/price revisions, policy/tax versions and coverage.
Use current database rows, not request totals or old snapshots. A stable sorted
dependency JSON representation plus SHA-256 digest can accelerate equality checks;
revisions and comparison logic remain necessary. This is an unkeyed comparison
fingerprint, not an HMAC, signature or tamper-proof bearer token. Server-owned
stored amounts are authoritative; a client changing JSON or a quote UUID cannot
change them.

Persist only minimal address binding (ID/revision, approved destination PIN/
jurisdiction), not another copy of recipient name, phone or full street address.
Address deletion cascades its quotes; a missing/foreign quote yields the same
QUOTE_UNAVAILABLE. Changed addresses/policies/tax/catalog/Cart invalidate existing
snapshots, even when values later return to their old state. Expiry is evaluated
lazily on access; no cleanup job is required for expiry enforcement. A stale row
may still say CURRENT in storage until checked, but it is never usable without
current-state validation. Do not claim instantaneous UI/background invalidation.

Transactions: PostgREST invokes one VOLATILE quote RPC transaction. First take the
existing own profile FOR UPDATE lock (same convention as008/009), then store
FOR SHARE, policy/tax versions, product/offer/variant/stock rows in a documented
stable table/key order. Lock selected current dependencies before computing and
again verify existence/revisions. Parent-product revision triggers cover option
insertion/deletion phantoms; store locking serializes configuration activation.
No-option products follow authoritative offer availability, allowing only one unit
when availability is verified but a numeric quantity is not supplied. Unknown
variant numeric stock cannot produce READY. Reuse/audit item_status semantics,
not product RPC display doubles.

All future configuration writers must use the same lock order; existing arbitrary
administrative transactions may not, so zero deadlocks is NOT promised.
Deadlock/serialization/lock-timeout failures roll back the whole attempt and map
to a bounded retryable error, reusing the request ID. Current policy/source locks
make issuance a consistent snapshot, not a reservation. Inventory may change
immediately after commit; future order placement must lock/revalidate again in
its own atomic stock/order transaction, outside Stage 2. No such function exists.

Retention: expire by server time regardless of storage cleanup, supersede only
within one store, purge private stale snapshots under separately approved retention.
Idempotency is bounded by retained request headers; no exact-once guarantee after
purge. No Redis, edge cache, signed token or queue is required.

## 10. Versioned response contract and structured errors

Common fields: contract_version integer, state enum, reason_code allowlisted text,
retryable boolean, correlation_id uuid, server_time ISO timestamp, store_id,
address_id where authorized, coverage {state,policy_version,zone_id}, currency.
Financial aggregate fields and payable_total_paise are null in every non-READY
state. Unauthorized/foreign references reveal no names, full addresses, phone,
owner IDs or detailed catalog-private state.

READY additionally returns quote_id UUID, request_id, cart_id, cart_revision,
address_revision, delivery_policy_id/version, tax_profile_id/version, issued_at,
expires_at, source/dependency fingerprint, line snapshots and totals:
selling_subtotal_paise, included_goods_tax_paise, added_goods_tax_paise,
delivery_fee_paise, included_delivery_tax_paise, added_delivery_tax_paise,
other_charges_paise, checkout_discount_paise, payable_total_paise.
Included amounts are informational; total equation from section7 must reconcile.
Explicit zero adjustments require verified absence, not missing configuration.
Every READY includes fulfillment HOME_DELIVERY, payment_eligibility UNVERIFIED,
reserves_inventory false and can_place_order false.

Invalid states may return owned-line IDs, booleans and old/new **unit** selling
prices for review, but never a stale final payable amount. Client messages are
localized from reason codes, not raw SQL exception strings.

| State | Meaning / required extra fields | Payable | Customer message / recovery |
|---|---|---|---|
| READY | Complete snapshot and metadata above, coverage confirmed | Required exact amount | “Delivery quote ready.” Timer/status refresh; ordering disabled |
| UNAUTHORIZED | No authenticated identity; no customer fields | Null | “Sign in to request a quote.” No automatic retry; anon normally receives HTTP401/403 before RPC |
| ADDRESS_REQUIRED | Missing, deleted or foreign address; generic ADDRESS_UNAVAILABLE | Null | “Choose a saved delivery address.” Reselect; retry after selection |
| CART_EMPTY | No own Cart for store, or no lines | Null | “Review your Cart.” Back to own store Cart; no blind retry |
| DELIVERY_UNAVAILABLE | Confirmed denial or suspended approved policy; coverage unavailable | Null | “Delivery is unavailable for this address.” Choose another address/store; refresh only after relevant change |
| DELIVERY_POLICY_UNAVAILABLE | Unknown/unapproved/incomplete policy, missing fee/TTL or configuration inconsistency; reason identifies category only | Null | “Delivery details are not available yet.” Retry may be offered; never display free delivery |
| MINIMUM_ORDER_NOT_MET | Approved basis, minimum and shortfall in paise | Null | “This store's delivery minimum is not met.” Review Cart; no timer retry |
| STOCK_CHANGED | Owned line IDs, current verified availability/allowed quantity where known | Null | “Availability changed. Review your Cart.” User reviews/reduces/removes, then new request |
| PRICE_CHANGED | Owned line IDs and old/current unit prices; no auto-acknowledgment | Null | “Prices changed. Review your Cart.” Use existing explicit Cart price refresh, then new request |
| TAX_CONFIGURATION_INCOMPLETE | Missing/unverified goods/delivery basis, jurisdiction, rates or rounding | Null | “Tax details are not available yet.” Retry after configuration; no guessed tax |
| QUOTE_EXPIRED | Owned quote ID if known; server time | Null | “Quote expired. Refresh it.” Explicit fresh request/key |
| QUOTE_INVALIDATED | Own existing quote's dependency revision changed / superseded | Null | “Checkout details changed. Refresh the quote.” Refresh after resolving underlying issue |
| QUOTE_UNAVAILABLE | Missing or foreign quote ID, same generic result | Null | “Quote unavailable. Refresh checkout.” No existence oracle |
| CHARGES_CONFIGURATION_INCOMPLETE | Mandatory adjustment outside verified NONE state | Null | “Charges are not confirmed yet.” No invented zero |
| REQUEST_INVALID / REQUEST_CONFLICT | Malformed/overlong input or reuse of request ID for different selection | Null | “Refresh checkout and try again.” Correct selection/key, no repeated bad payload |
| RETRYABLE_CONFLICT / RATE_LIMITED | Transaction conflict or configured issuance budget; safe retry hint | Null | “Please try again shortly.” Bounded backoff; same key for transport/conflict, no infinite loop |

Precedence: auth/ownership/input, Cart empty, visibility/variant/stock, unacknowledged
price, coverage, goods tax, minimum/fee/threshold, delivery tax/other adjustments,
then snapshot persistence. Status checks first enforce owner/expiry and then classify
dependency changes. Multiple blocking issues may be returned as bounded allowlisted
reason codes, but one primary state and no final total.

## 11. Flutter integration plan (no implementation in this task)

Replace the null checkoutQuoteProvider seam with a feature-local typed repository/
controller keyed by authenticated identity, store and **saved address UUID**.
Current CheckoutDraft stores a DeliveryAddress value snapshot but not its saved ID;
future wiring must add selectedAddressId/revision and verify that snapshot still
matches the shared addressBookProvider. Do not match only street text or send a PIN
chosen independently of the owned address. Keep existing AddressRepository and
CartController as the sole sources of those entities.

Request only when an authenticated live Cart has loaded and a valid saved address
is selected; guests retain honest temporary/preview behaviour and cannot obtain a
live quote. Debounce local edits, serialize explicit retry and retain the same
request UUID/body until the outcome is reconciled. On any owner/store/address/
Cart revision change, immediately clear rendered payable state, increment a local
request generation, and generate a new key for a deliberate new evaluation.
Reject late responses when generation, identity, store, address, request ID or
contract version no longer matches. Session switches/errors discard cached quotes.

Future live Quote DTO is separate from the legacy presentation-only CheckoutQuote
until its validation covers ID, revisions, expiry and source provenance. A simple
subtotal equality is insufficient: same total can conceal different lines. Map
verified READY values into existing summary components; tax-addition row receives
A+DA only, with included tax separately labelled if approved. Unknown fees/tax/total
remain pending. Do not feed informational included tax into the existing additive
tax field or relabel a sample quote as live.

Reuse Checkout skeleton/loading/retry surfaces, AnimatedNumber and AppMotion
(200ms, zero duration under reduced motion). Loading/failed/expired/invalidated
requests remove the payable value, not keep an apparently current stale total.
Use server_time/expires_at to schedule conservative expiry presentation and refresh
on resume/network recovery; the server remains authoritative. Address edits/deletes
and Cart mutations trigger invalidation through existing provider dependencies.
No new navigation shell, screen design or scrolling package.

Stage 2 live Place Order is disabled for every state including READY. Online/COD
preview controls must not imply live eligibility or collect payment details.
No checkout invocation clears a Cart, creates an order or reserves inventory.

## 12. Synthetic development fixture strategy

Prepare a later local-only fixture script with explicit synthetic store/offer/user/
address identifiers in the disposable test database; no real merchant overrides.
Do not create this script or seed hosted records now. Monetary values and rational
rates in tests are labelled test constants, never proposed customer charges.

| Synthetic scenario | Configuration intent | Expected result |
|---|---|---|
| FIXTURE_DELIVERY_CONFIRMED | Explicit single approved test PIN and complete tax/fee config | READY only for that mapping |
| FIXTURE_DELIVERY_DENIED | Same policy with explicit denied PIN or absent PIN under completed allowlist | DELIVERY_UNAVAILABLE |
| FIXTURE_DELIVERY_UNKNOWN | No approved policy, including valid-looking Chennai-format PIN | DELIVERY_POLICY_UNAVAILABLE, coverage unknown |
| FIXTURE_DELIVERY_SUSPENDED | Prior mapped PIN with policy suspended | DELIVERY_UNAVAILABLE |
| FIXTURE_FEE_MISSING / ZERO / OVERRIDE | Separate isolated configurations; null, explicit0, or explicit zone/PIN override | Missing blocks; explicit0 accepted; precedence asserted |
| FIXTURE_TAX_PENDING | Complete delivery but unverified goods/delivery tax basis | TAX_CONFIGURATION_INCOMPLETE |
| FIXTURE_THRESHOLD / MINIMUM | Approved test-only thresholds and funding; below/equal/above | Exact paise boundaries |

Select a tiny explicitly approved fixture PIN set later, with a confirmed and
rejected example. No range of Chennai PINs, real store's coverage, GST rate or
courier behaviour is asserted. Hosted fixture insertion requires separate owner
approval and exact-ID cleanup plan; local fixtures are rolled back/disposable.

## 13. Threat assessment

| Threat | Mitigation and verification obligation |
|---|---|
| Cross-user Cart/address or quote ID | auth.uid predicates at every privileged boundary, owner RLS, generic missing/foreign errors; test two real JWTs later |
| Forged store/variant or quote JSON | Derive own store Cart and validated relationships; ignore client body totals; fetch stored quote by owner; no arbitrary catalog row reads |
| Fee/tax manipulation | Approved immutable versions, private configuration writes, complete-basis validation, no defaults from null |
| Search-path/object shadowing or definer escalation | Empty fixed paths, qualified static SQL, no dynamic SQL/expressions, narrow grants; inspect function ownership/default privileges locally |
| Stale Cart, ABA restoration, stale network response | Monotonic revisions/parent triggers + canonical comparisons + Flutter generation/identity guards |
| Stock exhausted after quote | No reservation claim; revalidate on status/use and at future atomic order placement |
| Expired/replayed/superseded quote | Server expiry and CURRENT ownership/dependency check; retries never renew TTL; request-body binding |
| Duplicate requests/unbounded history | Owner/profile serialization, unique request key, one current quote/store, configured issuance cap/window and approved retention |
| Slow queries/deadlocks/config races | Bounded inputs/line count, justified indexes, stable locks, timeout/rollback/backoff; demonstrate actual overlapping sessions |
| Information/PII leakage | Minimal stored address binding, generic errors/correlation IDs, no token/phone/full-address logs or public fixture captures |
| Missing policy/jurisdiction/mandatory charges | Explicit unknown/incomplete states block READY; no “free” or tax-inclusive fallback |
| Trigger bypass/privileged admin edits | Controlled owner access, operational gate-off/verification; do not claim RLS protects against the migration owner |
| Configuration removal/retention | Preserve versions referenced by snapshots until quote retention permits purge; bounded idempotency, no silent admin-delete cascade of components |

The accepted Address Stage 1 delayed-create-after-delete retry limitation remains
a required production fix. Quote storage/revision changes do not fix that defect.

## 14. Verification plan and acceptance gates

All cases below are **planned**, not executed Stage 2 tests.

| Layer / cases | Required assertions |
|---|---|
| Local SQL: policy | Confirmed/denied/unknown/suspended; absent mapping under incomplete vs complete allowlist; valid PIN not sufficient; no GPS inference; cross-policy zone rejected |
| Local SQL: fees | Missing blocks; explicit0 accepted; PIN > zone > base; null inherits; minimum and threshold below/equal/above; missing underlying fee still blocks waiver; unknown funding/mandatory adjustments block |
| Local SQL: tax | Pending basis/classification/jurisdiction/rounding; inclusive/exclusive/exempt per line; mixed Cart; delivery independent; waiver treatment; component reconciliation, paise rounding, no double tax/discount; overflow and wrong currency |
| Local SQL: catalog | Price change against observed baseline requires user review; stock depletion/unknown quantity; inactive/foreign/missing variant; no-option verified offer permits only1 without numeric stock; offer/product/store relationships |
| Local SQL: quote lifecycle | Expiry/server clock, retry same key, different body conflict, supersession, Cart quantity/add/remove/Undo, address edit/delete/recreate, policy/tax/source updates, A→B→A invalidation, no reservations |
| Local SQL: security | Anon/missing UID denied, userA/userB row/RPC/UUID isolation, direct table writes denied, only two private entries executable, helpers denied, fixed paths, malicious/oversized payloads, no owner/fee/stock override |
| Local SQL: concurrency | Independent overlapping sessions with lock-wait evidence for quote vs Cart mutation, address edit/delete, stock/price update, option insert, configuration activation and duplicate requests. Check atomic rollback, no partial snapshot, safe retry/deadlock outcome; never infer overlap from parallel client dispatch |
| Local SQL: multi-store/cleanup | Only selected store quoted/superseded; other Cart unchanged; expiry without purge; retention dependency safety; rollback preserves001–009 and customer data |
| Flutter unit/provider | Typed parsing/range checks, READY-only total, UUID address binding, no null-to-zero conversion, same-total/different-Cart rejection, stale async/account clearing, request retry keys, expiry/resume, errors/Retry/loading |
| Flutter widget/navigation | Existing saved-address and Cart flow, Home Delivery only, live Place Order disabled even READY, preview payment honesty, correct included/added tax labels, 320dp and2x text, reduced motion, no overlap/flicker |
| Future hosted | After separate deployment approval: metadata/ACL/advisors, genuine anon and two authorized JWT accounts, owned snapshot CRUD/status/retries, demonstrated hosted overlap, exact fixture-only cleanup, existing Cart/catalog integrity |
| Later Pixel8 | Under explicitly approved dev configuration and synthetic fixtures; no physical phone. Verify quote pending/READY/expiry/review/resume/Back without redesign |

Proposed conceptual rollback: first disable the future quote gate; retain/export
sensitive quote metadata under approved access/retention. Rehearse removal of
010-owned public/private functions, tables, triggers and additive revision columns
only after inspecting dependencies. Do not remove unrelated008/009 objects or
customer data, replay007 or use a database reset. No executable rollback is supplied
or run in this design task.

## 15. Client decisions, implementation sequence and recommendation

| Decision requiring confirmation | Safe pending behaviour |
|---|---|
| Who configures delivery fees: merchant or MYOON; operator authorization | No customer-config API; policy remains unapproved/inactive |
| Per-store base fee, optional PIN/zone overrides and approved coverage set | Values unset; unknown/missing fee blocks READY |
| Whether minimums are allowed and which threshold basis/amounts apply | Rules inactive until explicit approved policy |
| Free-delivery funding and delivery-tax treatment after waiver | No threshold activation without confirmed treatment/funding |
| COD availability and any fee | Unverified, unavailable; no implicit free COD |
| Each offer's selling-price tax inclusion, verified MRP and classification | Do not relabel reference price or add guessed tax; block READY |
| GST component/jurisdiction verification and informational breakdown | Verified merchant/client tax configuration required; no rate inference |
| Delivery-charge tax basis, rounding/allocation and other mandatory charges | Unconfigured blocks READY; no hidden zero |
| Which synthetic fixture PINs/configurations may be used | Local-only labelled constants later; no real-store blanket coverage |
| Who may approve/publish/suspend store policies and tax versions | Controlled owner-only configuration; suspension supported, never autoactivated |
| Quote TTL (suggested15minutes), limits, retention and privacy handling | Configurable, unset; choose/approve operational bounds before enablement |
| Price-change acknowledgement and future payment/order scope | Reuse explicit Cart refresh; no automatic acceptance or order/payment implementation |

Recommended later sequence: approve this architecture → implement010 locally
with configuration inactive → test owner boundaries/revisions/concurrency and exact
money using synthetic fixtures → add typed Flutter quote adapter behind a default-off
dev gate → verify existing frontend regressions and Pixel8 → present SQL/security
report for hosted approval → only then consider separately authorized deployment/
configuration. Business amounts may remain unset during local implementation;
test-only values never become merchant defaults.

**Recommendation:** the conceptual design is sufficiently defined to start a
separately authorized local implementation and tests, with unknown configurations
remaining blocked. Do not start that work in this task. Tax-policy and commercial
approval are activation/READY prerequisites, not reasons to invent values or block
the architecture deliverable. No production readiness or permission to implement,
migrate, order, pay, reserve inventory or interact with a device is implied.

### Verification performed for this document

Repository/source inspection and documentation validation only; no Stage2 SQL,
Flutter or device execution, no fresh hosted check, and no commit/push. The earlier
reported Stage1 test counts are historical context, not Stage2 results. Supabase
documentation was reviewed for function/schema boundaries; the changelog index
was inspected via a read-only HTTP fetch after the browser rejected its Markdown
content type. No legal tax rate or business policy was verified by that lookup.
