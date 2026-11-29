# 02 — Platform Comparison (cumulative; Stage 1 edition)

Created in Stage 1, 19 Nov 2026. Each later stage appends its own section. Evidence labels are defined in [00_MASTER_INDEX.md](00_MASTER_INDEX.md). Source IDs (S1-xx) are listed in [21_SOURCES_AND_EVIDENCE.md](21_SOURCES_AND_EVIDENCE.md). Earlier IDs (A*, F*, M*, Y*, O*) come from [seller-platform-research/11](../seller-platform-research/11_Sources_Evidence_and_Unknowns.md) and are reused here, not re-fetched.

**Rule:** a row about Amazon, Flipkart, Shopify, Meesho, Myntra, Swiggy or Zomato describes their **public interface or published writing only**. Their internal services, databases and code are UNKNOWN unless the company published them.

---

## 1. Architecture style

| Platform | Finding | Label | Source |
|---|---|---|---|
| Shopify | Chose to "evolve Shopify into a modular monolith" instead of microservices (Feb 2019) | VERIFIED | S1-10 |
| Shopify | Still a Rails modular monolith in Sep 2020: 2.8 M lines of Ruby, 37 components, boundaries enforced statically by Packwerk; "Total acyclicity is the long term goal" | VERIFIED | S1-11 |
| Shopify | Split out only where justified, e.g. card vaulting is separate because it "processes sensitive data" | VERIFIED | S1-11 |
| Medusa v2 | One Node application made of ~35 **modules**, each owning its own data (`packages/modules/{product,inventory,stock-location,pricing,cart,order,payment,fulfillment,tax,promotion,customer,user,auth,rbac,notification,…}`). Cross-module relations go through declared **module links** (`link-modules/src/definitions/*`, e.g. `product-variant-inventory-item.ts`, `order-payment-collection.ts`), not foreign keys | VERIFIED | S1-01, S1-02 |
| Medusa v2 | Infrastructure is pluggable per module: `event-bus-local` / `event-bus-redis`, `workflow-engine-inmemory` / `workflow-engine-redis`, `cache-inmemory` / `cache-redis`, `locking` | VERIFIED | S1-01 |
| Saleor | One Django application with domain apps (`saleor/{account,checkout,order,payment,warehouse,product,discount,tax,webhook,permission,…}`) and one GraphQL API; extensibility via external **Apps** called by webhooks | VERIFIED | S1-05 |
| Vendure | One NestJS application; TypeORM entities in `packages/core/src/entity/*`; plugins for extension; built-in job queue | VERIFIED | S1-08 |
| Amazon, Flipkart, Meesho, Myntra | Internal architecture | UNKNOWN | — |
| Amazon SP-API | Public API is split into sections (Orders, Listings, Feeds, Reports, Notifications, Finances, Tokens). Domain boundaries can be read from it, but this does not prove internal services | VERIFIED (API) / INFERRED (internals, Low) | A14–A22 |
| Swiggy | Engineering posts describe a logistics platform modelled as tasks, job legs and trips, with city-level batch assignment jobs | INFERRED (Low): seen only in search-result summaries; the posts themselves were blocked | S1-30 |
| Zomato | Engineering post on moving the **billing platform** from TiDB to DynamoDB with dual writes. Not about the order path | INFERRED (Low): search summary only | S1-31 |

**Takeaway for MYOON (PROPOSED):** the two best-documented sources, Shopify's own writing and three open-source commerce engines, all run one deployable application with strict internal module boundaries. They split out a service only for a specific reason, such as sensitive card data or a different scaling profile. Nothing in the evidence argues for microservices at MYOON's size.

## 2. Domain boundaries (reference modules → MYOON)

| Concern | Medusa module | Saleor app | Vendure entity group | MYOON today |
|---|---|---|---|---|
| Identity / auth | `auth`, `user`, `customer`, `api-key` | `account`, `auth` | `user`, `administrator`, `customer`, `session`, `authentication-method` | Supabase Auth + `profiles` |
| Permissions | `rbac` (role, policy, role_policy, **role_assignment with scope**) | `permission` (Group with `restricted_access_to_channels`) | `role` (permissions[] × channels[]) | `store_staff`, `admin_users` (unhosted) |
| Seller | none in core (Mercur adds it) | none | `seller` → many `channel` | proposal 025 (prose) |
| Catalog | `product` | `product`, `attribute` | `product`, `product-variant`, `product-option*`, `facet*` | `products`, `product_variants`, images |
| Inventory | `inventory` (item, level, reservation) + `stock-location` | `warehouse` (Stock, Allocation, Reservation) | `stock-level`, `stock-location`, `stock-movement/*` | `offer_variant_stock` |
| Pricing / promotions | `pricing`, `promotion` | `discount` | `promotion` | price on `product_offers` |
| Cart / checkout | `cart` + workflows | `checkout` | `order` (active order) | `customer_carts`, `checkout_quotes` |
| Orders | `order` (incl. returns, claims, exchanges) | `order` | `order`, `order-modification`, `refund` | proposals 011–020, 023 |
| Payments | `payment` (collections, sessions) | `payment` (TransactionItem / TransactionEvent) | `payment`, `payment-method` | proposals 021–022 |
| Fulfilment / delivery | `fulfillment` | `shipping` | `fulfillment`, `shipping-method` | proposals 015–019 |
| Tax | `tax` | `tax` | `tax-rate`, `tax-category` | `hsn_rate_rules`, `store_tax_profiles` |
| Notifications | `notification` | `webhook` + plugins | event bus + plugins | outbox in 017 (unhosted) |
| Audit | `audit` | — | `history-entry` | none |
| Search | `search`, `index` | DB search | DB search | Postgres `search_catalog` |

## 3. Inventory model

| Finding | Label | Source |
|---|---|---|
| Medusa: stock lives on `InventoryLevel(inventory_item, location_id)` with `stocked_quantity`, `reserved_quantity`, `incoming_quantity` and a computed `available_quantity`. Unique on `(inventory_item_id, location_id)` | VERIFIED | `packages/modules/inventory/src/models/inventory-level.ts` (S1-03) |
| Medusa: reservations are rows (`ReservationItem`: line_item_id, location_id, quantity, `allow_backorder`) | VERIFIED | `reservation-item.ts` (S1-03) |
| Medusa: variants carry `manage_inventory` (default true) and `allow_backorder` | VERIFIED | `packages/modules/product/src/models/product-variant.ts` (S1-03) |
| Medusa: a product created without options gets one **"Default variant"** with "Default option" / "Default option value", `is_default: true` | VERIFIED | `packages/admin/dashboard/src/routes/products/product-create/constants.ts:129–146` (S1-04) |
| Saleor: `Stock(warehouse, product_variant)` unique pair, with `quantity` and `quantity_allocated`. Availability = quantity − allocations − unexpired reservations (`reserved_until > now`) | VERIFIED | `saleor/warehouse/models.py:329–353, 527–538` (S1-06) |
| Vendure: `StockLevel(productVariant, stockLocation)` unique, `stockOnHand`. Movements are typed entities: Allocation, Sale, Cancellation, Release, StockAdjustment | VERIFIED | `packages/core/src/entity/stock-level/*`, `stock-movement/*` (S1-09) |
| Shopify: named inventory quantity states; `inventoryAdjustQuantities` takes an `@idempotent` key | VERIFIED | S1-14; earlier S20, S22 |
| **All three engines key stock on the variant, never on the product** | VERIFIED (by the three sources above) | — |

## 4. Permissions model

| Finding | Label | Source |
|---|---|---|
| Medusa RBAC: `rbac_policy(key, resource, operation)`, `rbac_role`, `rbac_role_policy`, `rbac_role_assignment(role, reference, reference_id, scope, scope_id)`, unique on role + scope + reference. Assignments are **scoped** | VERIFIED | `packages/modules/rbac/src/models/*` (S1-02) |
| Saleor: permission codes per domain (`order.manage_orders`, `payment.handle_payments`, `account.manage_staff`, `account.impersonate_user`, …). Groups can be restricted to channels | VERIFIED | `saleor/permission/enums.py`, `models.py:443–468` (S1-07) |
| Vendure: `Role { code, permissions[], channels[] }`. A role grants permissions on a set of channels; `Seller` → many `Channel` | VERIFIED | `role.entity.ts`, `seller.entity.ts` (S1-09) |
| Amazon SP-API: access to buyer PII needs specific roles plus a Restricted Data Token, and PII is gated by order status | VERIFIED (API behaviour) | A16, A18 |

**Common pattern:** permission codes, then roles as sets of permissions, then **scoped assignments** of roles to users. This is what MYOON's conflict A needs ([03b](03b_ARCHITECTURE_CONFLICTS.md)).

## 5. Transactions, workflows, events

| Finding | Label | Source |
|---|---|---|
| Medusa `completeCartWorkflow`: acquires a lock on the cart, validates items, payments and shipping, and **compensates** (reverts payment) if a later step fails; documented as idempotent ("will not create duplicate orders"); result retained 3 days | VERIFIED | `packages/core/core-flows/src/cart/workflows/complete-cart.ts:119–138, 354–399` (S1-04) |
| Saleor payments: `TransactionItem` / `TransactionEvent` with `psp_reference` and unique `(app_identifier, idempotency_key)` / `(transaction_id, idempotency_key)` constraints | VERIFIED | `saleor/payment/models.py:31–286` (S1-06) |
| Shopify webhooks: HMAC-SHA256 in `X-Shopify-Hmac-SHA256` over the raw body; duplicates possible (dedupe on `X-Shopify-Webhook-Id`); "doesn't guarantee ordering"; "delivery isn't always guaranteed", so reconcile; 8 retries over 4 h | VERIFIED | S1-13 |
| Stripe: `Idempotency-Key` header; keys may be pruned after 24 h; webhook `Stripe-Signature` HMAC with 5-minute default tolerance; duplicates and out-of-order delivery stated; live retries up to 3 days | VERIFIED | S1-15, S1-16 |
| Amazon SP-API Notifications: delivered to SQS or EventBridge; docs advise backup retrieval through polling | VERIFIED | A21 |
| Flipkart: push notifications "at least once"; signed header; ordered events claimed in best-practices doc | VERIFIED | F5, F7 |
| Rate limiting: Amazon token bucket per seller+app (A14); Shopify leaky bucket with calculated query cost, 1,000-point single-query cap (S1-12) | VERIFIED | A14, S1-12 |

**Takeaway (PROPOSED):** every external event source MYOON will consume (payment provider, SMS, maps) delivers **at least once, unordered, sometimes not at all**. So MYOON needs: signature check over the raw body, a unique event-id table, state-machine transitions that tolerate replays, and a reconciliation job that polls the provider.

## 6. Marketplace money movement (India)

| Finding | Label | Source |
|---|---|---|
| Stripe Connect: destination charges and separate-charges-and-transfers put the charge on the platform; refunds and disputes debit the platform balance; `on_behalf_of` changes the business of record | VERIFIED | S1-17 |
| Razorpay Route: transfers to linked accounts via Orders, Payments or Direct; "Put on Hold" settlement option; transfer statuses include `reversed`; refunds can reverse transfers | VERIFIED | S1-18 |
| Razorpay Route FAQ cites "RBI Payment Aggregator guidelines issued in September 2025": eligibility by turnover and "Payer-Payee Transparency"; Route discontinued for denied accounts from 1 Jan 2026 | VERIFIED (provider's statement; RBI text not read) | S1-18 |
| Razorpay webhooks: `X-Razorpay-Signature` HMAC-SHA256 over raw body; duplicates (use `x-razorpay-event-id`); unordered; retries for 24 h | VERIFIED | S1-19 |
| Cashfree: Easy Split via `order_splits` (`vendor_id`, amount or percentage); vendor settlement webhooks; "One Escrow" listed for marketplace settlements | VERIFIED | S1-20, S1-21 |
| Cashfree webhooks: `x-webhook-timestamp` + `x-webhook-signature`, HMAC-SHA256 Base64 over timestamp + raw body; at-least-once; retries at 2, 10 and 30 min. **Docs are inconsistent about a "." separator.** Test against the provider tool | VERIFIED (with noted inconsistency) | S1-21 |
| Cashfree Orders API: `x-api-version` (YYYY-MM-DD) required; optional `x-idempotency-key` | VERIFIED | S1-20 |
| Whether MYOON qualifies for split-settlement products under the 2025 PA rules | UNKNOWN; owner decision OD-05, Stage 8 | — |

## 7. Supabase platform facts used in Stage 1 (accessed 19 Nov 2026)

| Fact | Label | Source |
|---|---|---|
| Queues (pgmq): "delivered exactly once to a consumer within a customizable visibility window"; archive supported | VERIFIED | S1-40 |
| Cron: jobs "from every second to once a year"; recommend ≤ 8 concurrent jobs and ≤ 10 min per run; can invoke Edge Functions over HTTP | VERIFIED | S1-41 |
| Edge Functions: 2 s CPU per request, 256 MB, wall clock 150 s (Free) / 400 s (paid); secrets via `supabase secrets set` | VERIFIED | S1-42 |
| Realtime quotas: concurrent connections 200 Free / 500 Pro / 10,000 Pro-no-cap/Team; messages/s 100 / 500 / 2,500 | VERIFIED | S1-43 |
| Data API: keep internal tables in non-exposed schemas; `api`-style schema as the surface; RLS on every exposed table; platform default is moving to **revoke automatic grants** | VERIFIED | S1-44 |
| Keys: `sb_publishable_…` safe in clients; `sb_secret_…` bypasses RLS and is refused in browsers (401); **legacy `anon` / `service_role` keys deprecated by end of 2026** | VERIFIED | S1-45 |
| Vault: libsodium authenticated encryption; anyone who can read `vault.decrypted_secrets` reads the secrets | VERIFIED | S1-46 |
| Pricing: Free $0 (paused after 1 week inactive, no backups, 2 projects); Pro from $25 with $10 compute credit; Team from $599; PITR $100/month per 7 days; branching $0.01344/branch-hour | VERIFIED | S1-47 |
| Compute: Micro ~$10 (1 GB), Small ~$15 (2 GB), Medium ~$60 (4 GB), Large ~$110 (8 GB, 2 dedicated vCPU) per month | VERIFIED | S1-48 |
| Backups: Pro daily × 7 days, Team × 14; PITR RPO ~2 min; Storage objects **not** in backups; restore to a new project first | VERIFIED | S1-49 |
| Pooling: Supavisor transaction mode on 6543 (no prepared statements or session state), session mode on 5432 | VERIFIED | S1-50 |
| Environments: "You need a *new* project for staging"; CI via GitHub Actions + `supabase db push` | VERIFIED | S1-51 |
| Read-replica pricing | UNKNOWN (page not fetched) | — |

## 8. Gaps carried forward

| Gap | Why it matters | Planned stage |
|---|---|---|
| Swiggy / Zomato posts not readable (fetch blocked; built-in browser site not approved) | Delivery assignment design | Stage 9: ask the owner to allow `bytes.swiggy.com` in the built-in browser, or rely on academic papers using public datasets |
| Meesho / Myntra engineering blogs (403) | Low; seller-side facts already exist (M1, Y1–Y4) | Not needed for Stage 1 |
| Amazon docs re-fetch (host `developer-docs.amazon` redirect) | Earlier 9–30 Sep 2026 fetches (A10–A22) reused | Re-verify in Stage 8 if needed |
