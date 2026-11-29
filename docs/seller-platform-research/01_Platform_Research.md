# 01 — Platform Research

Each platform is analysed on its own, in the order the brief requested. Source IDs (A3, F7…) are in [file 11](11_Sources_Evidence_and_Unknowns.md). No seller account was used for any platform, so every logged-in screen is out of reach ([gap G1](11_Sources_Evidence_and_Unknowns.md#3-gaps-register)). For each platform the evidence is split into four levels:

| Level | Meaning |
|---|---|
| Public page | Marketing or help page anyone can open |
| Documented | Official developer or help documentation |
| Accessible workflow | A flow we could actually walk through. **None** were walked: walking any of them requires creating an account |
| Seller-only | Needs an authorised seller login. Listed so the gap is explicit |

---

## 1. Amazon Seller Central (India) and Selling Partner API

### 1.1 Onboarding (public pages, VERIFIED)

Order of steps in Amazon's own registration guide (A1):

1. Enter GSTIN, then GST verification (can take up to 72 hours; if it fails, upload the GST REG-06 certificate with annexures, under 10 MB).
2. Store name. Must be unique.
3. Pickup address. Must be in the **GST-registered state**; only one pickup address is supported at registration.
4. Shipping method (Easy Ship, Self-Ship, FBA; Seller Flex appears in fee tables).
5. Bank account.
6. Default tax code.
7. At least one listing.
8. Launch.

Documents (A2): business details, email, phone, PAN and GST. GST is mandatory for taxable goods; a seller with only PAN may list **GST-exempt** products (A1). Some categories need prior approval, and listings need a GTIN/barcode unless an exemption is granted (A2).

**Lesson for MIOON (PROPOSAL):** Amazon lets a seller *finish* registration before verification completes, and gates *selling* (launch) instead. MIOON's approved seven-screen onboarding already separates "submitted" from "approved", which is the same idea. Amazon's rule that the pickup address must be in the GST-registered state is worth copying as a validation: it prevents an inter-state tax mismatch that MIOON's server-side GST engine would otherwise have to reject at checkout.

### 1.2 Fees and payouts (public pages, VERIFIED)

| Item | Amazon.in (A3) |
|---|---|
| Referral fee | Category-based %. Apparel: 0% up to ₹1,000; above ₹1,000, 7% (baby) to 23% (men's T-shirts) |
| Closing fee | Fixed, by price band and fulfilment group; the page announces a 7 Sep 2026 increase without saying which figures it shows |
| Weight handling | From ₹37 per item; chargeable weight is max(actual, L×B×H/5000), in 500 g steps |
| Fees on fees | 18% GST is added on top of Amazon's fees |
| Payout | Every 7 days, eligible 7 days after delivery (A2, A3); faster for higher "STEP" levels |

**Lesson:** the competitor fee structure is *referral % + fixed closing fee + logistics fee, each with GST on top*. A settlement line on MIOON should carry each component separately so a seller can reconcile it, not one netted commission figure (today's `store_settlements` holds a single `platform_commission_paise` — D3).

### 1.3 Seller Central features (public pages)

Listed publicly: single-listing web form and Excel bulk upload (A2), order management (A2), Sponsored Products ads and Brand Registry (A4), seller mobile app (A6), "40+ real-time business metrics" (A6, a testimonial), Seller University with 200+ modules in English and Hindi (A5). Account Health, A-to-z claims, returns management and reports were **not** described on any public page read (gaps G2, G3).

### 1.4 Selling Partner API (documented, VERIFIED)

| Topic | What the docs say | Source |
|---|---|---|
| Authorisation | OAuth 2.0 through Login with Amazon (LWA). Public apps: seller-authorised via website workflow; the OAuth code expires in 5 minutes. Private apps: "self-authorisation" from Seller Central, each click issues a new refresh token without invalidating older ones | A10–A12 |
| Tokens | Access token lasts 1 hour; refresh token is "long-lived"; sellers must reauthorise annually | A11, A15 |
| Grantless calls | `client_credentials` with a scope, for app-level operations (notification destinations, client-secret rotation) | A13 |
| Request headers | `x-amz-access-token`, `x-amz-date`, `host`, mandatory `user-agent`. The connect page's example has no request signing | A15 |
| Rate limits | Token bucket per operation, per seller–app pair, per region. `x-amzn-RateLimit-Limit` header "if available". 429 is retryable with back-off | A14 |
| PII | Restricted Data Token for restricted operations; in Orders v2026-01-01, PII needs a restricted *role* and is shown only for certain order states | A16, A18 |
| Orders | Current API v2026-01-01; v0 deprecated 28 Jan 2026, removed 27 Mar 2027. Orders older than two years are not returned | A17, A22 |
| Listings | `putListingsItem` replaces (omitted attributes may be dropped); `patchListingsItem` is partial. Responses state whether the submission was *accepted* and list blocking issues; later issues appear on read | A19 |
| Bulk | Feeds (`createFeedDocument` → upload → `createFeed` → poll or notification) and Reports (`createReport` → `getReport` → `getReportDocument`). XML and flat-file listing feeds deprecated in favour of JSON | A20 |
| Events | Notifications to Amazon SQS or EventBridge; filters in CEL; Amazon advises a backup retrieval mechanism | A21 |
| Versioning | Date-versioned APIs with a public deprecation table | A22 |

**What the API tells us about the backend (STRONGLY INFERRED):** listings are validated *asynchronously* after acceptance (issues appear later), so catalog moderation is a pipeline, not a synchronous check. Reports and feeds are produced by background jobs and handed over as documents. PII access is gated by both role and order state, which implies authorisation checks that read the order's current status.

**What it does not tell us:** database engines, languages, frontend framework, internal service layout. All UNKNOWN (G10).

---

## 2. Flipkart Seller Hub and Marketplace Seller API

### 2.1 Onboarding (public pages, VERIFIED)

- Account creation "takes less than 10 minutes" and needs "only 3 documents" (F1). The checklist itself is rendered as graphics; the footnotes say GSTIN is needed for all categories except books (F1). The exact three documents are a gap (G5).
- Listing has **two paths** (F1): *match* an existing product and "latch" onto it, or create a *new* product with full details. This is the shared-catalog-plus-offer model; MYOON already has it (`product_offers` per store on a shared `products` row — D1 §6.2).
- Flipkart claims listings can be live "in less than 2 hours" (F1, seller testimonial).

### 2.2 Fulfilment (public pages, VERIFIED)

| | Fulfilment by Flipkart (FBF) | Non-FBF (NFBF) |
|---|---|---|
| Storage | Flipkart warehouse | Seller premises or community warehouse |
| Packing | Flipkart | Seller, before the agent arrives |
| Shipping | Flipkart picks up and delivers | Seller schedules a pickup; a Flipkart agent collects |
| Returns and customer service | Flipkart | Flipkart |
| "FAssured" badge | Yes | Based on a reliability score |

Source: F1. The NFBF model — seller packs, platform picks up — is the closest match to MYOON's boutique handover to a MYOON rider (proposals 015–019, D2).

### 2.3 Fees and payouts (public pages, VERIFIED)

- **0% commission on the whole Fashion category**, and on any product under ₹1,000 (F2).
- A **fixed fee** set by seller tier ("Darwin" tiers: Platinum base − ₹15 up to ₹30; Gold and Silver base; Bronze base + ₹10) (F2).
- Payment cycle starts at pickup; "as fast as 3 days", depending on tier (F2). The sell-online page says "as fast as 7 days" from dispatch (F1); the two pages disagree, so both are recorded.
- Full rate card visible only after login (F2).

### 2.4 Marketplace Seller API (documented, VERIFIED)

| Topic | What the docs say | Source |
|---|---|---|
| Grants | Client credentials for a seller's own ("self-access") app; authorization code for third-party apps | F3 |
| Token endpoint | `api.flipkart.net/oauth-service/oauth/token`, HTTP Basic with app id and secret, `scope=Seller_Api` | F3 |
| Token lifetime | Inconsistent on the page (about 38 to 60 days access; 124 to 180 days refresh). Use the expiry endpoint, not a constant | F3 |
| Credentials | Self-access: Seller Dashboard → Developer Access → Create New Access. Third-party: Partner Dashboard, verified within 72 hours, HTTPS redirect URL required. Dashboard login does not grant API access | F3 |
| Orders | Shipment-centric v3: filter, details, labels, invoices, dispatch, manifest, cancel, self-ship delivery attempts | F6 |
| Shipment states | APPROVED → PACKING_IN_PROGRESS → PACKED → READY_TO_DISPATCH → SHIPPED → DELIVERED, or CANCELLED | F6 |
| Labels | Generated asynchronously: usually 5–10 seconds, up to 30 minutes | F6 |
| Returns | v2 and v3 endpoints; customer returns (RVP) vs courier returns (RTO) | F6 |
| Listings | Create; per-location stock; price, MRP, shipping fee by zone, procurement SLA, HSN code; activate/deactivate per location; single and batch | F8 |
| Errors | Status codes only (200/202, 400/403/404/422, 500/503/599); no shared error-body schema | F4 |
| Notifications | Push to a seller HTTPS endpoint; HMAC-like signature over timestamp + URL + method + secret; **at-least-once**, receiver must be idempotent; events are **ordered** and all must be consumed; set up by support ticket with a security-testing (VAPT) certificate and NDA | F5, F7 |
| Pagination, rate limits | Not found in the pages read | G6 |

**Inferences (STRONGLY INFERRED):** the API models a *shipment* separately from an *order*, so one order can split into several shipments. Labels are background jobs. Per-location stock and activation mean inventory is keyed by (listing, location).

### 2.5 Frontend (observed)

The public seller site (`seller.flipkart.com/sell-online`) renders with React (O1). Analytics: Microsoft Clarity (session replay), Google Analytics and Google Tag Manager, plus ad pixels. Whether the logged-in dashboard uses the same stack is WEAKLY INFERRED only (C16).

---

## 3. Meesho Supplier Panel

### 3.1 Public page (VERIFIED, M1)

| Item | Statement |
|---|---|
| Commission | 0% |
| Penalties | 0 penalty for late dispatch or order cancellation |
| Non-GST sellers | Allowed with an Enrolment ID or UIN; ads unavailable to them |
| Documents | GSTIN (or Enrolment ID / UIN) and bank account |
| Payment | 7-day cycle from the delivery date |
| Reach | 28,000+ pincodes |
| Programmes | Next Day Dispatch (NDD) with a dedicated account manager; Supplier+ rewards for the first 30 days; ₹600 of free catalog visibility |
| Tools | Meesho Ads; "Business Insights" with product and price recommendations |
| Support | 24/7, email `sell@meesho.com` |

### 3.2 What is missing

Returns and RTO charges, catalog quality checks, bulk upload format, claims and any seller API were not reachable (G7). The fetch tool was refused (403); the browser read succeeded (M1, M2), and the page loads a script under `/akam/`, Akamai's bot-management path (C17).

**Lesson for MIOON (PROPOSAL):** Meesho shows that an India-first marketplace can win suppliers on *simplicity and low friction* (non-GST onboarding, no penalties) rather than features. For MIOON, whose sellers are local boutiques, the analogue is a short onboarding and plain-language payouts, which the approved onboarding design already aims at. Whether MIOON can accept non-GST boutiques is a **tax question** for a chartered accountant (G11), not an engineering one.

---

## 4. Shopify Admin

Shopify is a different model: a merchant runs their own store, not a seat on a marketplace. It is included because its developer platform is the best-documented in commerce, and its *API engineering* patterns transfer directly.

| Topic | What the docs say | Source |
|---|---|---|
| Versioning | Quarterly date versions (`2026-10`), each supported at least 12 months; requests to retired versions fall forward; REST Admin API is legacy since 1 Oct 2024 | S1, S2 |
| Rate limits | GraphQL cost-based leaky bucket: restore 100–2,000 points/s by plan; single query capped at 1,000 points; throttle reported in `extensions.cost` with HTTP 200 and code `THROTTLED`; REST 40 req/min with 429 and `Retry-After` | S3, S4, S2 |
| Bulk | `bulkOperationRunQuery` → JSONL file (URL valid 1 week); `bulkOperationRunMutation` with a staged JSONL upload (100 MB, 24 h); up to five concurrent per type from 2026-01 | S5, S6 |
| Pagination | Cursor connections (`first`/`after`, `pageInfo`), max 250 per page, 25,000 object cap | S7, S8 |
| Auth | Authorization code grant; token exchange for embedded apps; offline (background) vs online (per staff member, 24 h) tokens; expiring offline tokens (1 h access / 90 d refresh) required for new public apps; client credentials only inside one organisation | S9–S12 |
| Scopes | `read_`/`write_` pairs; orders older than 60 days need `read_all_orders` | S13 |
| Webhooks | HTTPS, EventBridge or Pub/Sub; HMAC-SHA256 of the raw body with the app secret in `X-Shopify-Hmac-SHA256`; 5-second timeout; 8 retries over 4 hours; dedupe on `X-Shopify-Webhook-Id`; **ordering not guaranteed** — reconcile periodically | S14–S17 |
| Privacy | Mandatory `customers/data_request`, `customers/redact`, `shop/redact` webhooks; complete within 30 days | S18 |
| Errors | Top-level `errors[]` with `extensions.code`; business errors in each mutation's `userErrors {field, message, code}` | S19, S20 |
| Inventory | Named quantities (`available`, `committed`, `reserved`, `on_hand`, `incoming`, `damaged`, `safety_stock`, `quality_control`); `inventorySetQuantities` with **compare-and-swap** `changeFromQuantity` (error `CHANGE_FROM_QUANTITY_STALE`); `@idempotent(key:)` required for inventory mutations from 2026-04, keys kept 24 h | S20–S23 |
| Products | Up to 2,048 variants per product by default; media connection with image, video, 3D | S24 |
| UI | App surfaces use **Polaris**, built on web components; Polaris React can coexist during migration | S25, S26 |

Shopify Admin's own frontend framework is not stated in any source read (C20, UNKNOWN).

**Lessons for MIOON (PROPOSAL):** three patterns transfer with little cost, and MYOON already has two of them:

1. *Compare-and-swap stock updates* — S0 already proposes `seller_stock_set(expected_quantity, new_quantity)`. Shopify's design confirms it.
2. *Idempotency keys* — MYOON already requires `p_request_id` on mutations, and `orders` keeps it permanently under `unique (user_id, request_id)` (D2, 011 lines 91 and 133). That is stronger than Shopify's 24-hour key window. The seller-side idempotency table S0 proposes (`seller_private.catalog_requests`) should follow the same pattern: keep the key with a hash of the request, and reject the same key with a different payload, which is the behaviour Shopify reports as `IDEMPOTENCY_KEY_PARAMETER_MISMATCH` (S21).
3. *Structured field errors* (`userErrors`) — the seller portal's forms need machine-readable field errors from RPCs. See [file 04 §5](04_API_and_Integration_Analysis.md#5-mioon-api-conventions).

---

## 5. Myntra Partner Portal

### 5.1 Public portal (VERIFIED, Y1)

| Item | Statement |
|---|---|
| Who can sell | Brands. Documents: PAN, GSTN certificate, cancelled cheque, authorised signatory signature, and the **trademark certificate or an authorisation letter / NOC** from the brand owner |
| Catalog prerequisites | Brand tag details, accurate sizing, article images meeting Myntra's specifications |
| Selection | Brand needs "sizeable catalog width" and a unique value proposition; onboarding within 15 business days, up to 45 in sale periods |
| Payment | 15-day settlement from delivery |
| OMS | Myntra provides a free order management system |
| Fees | No onboarding fee or deposit; a one-time "growth enablement charge" netted from payouts and returned as ad credits |
| Programmes | Zero-commission construct for digital-first made-in-India D2C brands; "Rising Stars" |
| Services | Partner Insights (reporting dashboards), Partner University, Myntra Ads (product list ads, display, search banners, live), Myntra Studio |
| Fraud warning | Prominent notice about impostors asking sellers for money |

### 5.2 Developer Centre and Seller API V4 (VERIFIED, Y2, Y3, O4)

- Three API families: **Omni and PPMP** (pure-play marketplace: inventory, orders, returns, reconciliation), **Listing Management**, and **B2B for international brands** (Y2).
- The V4 API is split into **Inbound** (seller calls Myntra: authentication, discounts, inventory, order updates, order search and documents, returns, self-serve delisting, OTP, payment reports) and **Outbound** (Myntra calls the seller: order, inventory, return) (Y3).
- Outbound "Create Order" is pushed to a seller-hosted URL and carries `acceptByTime`, `packByTime`, `shipByTime` and `customerPromiseTime`; the seller's endpoint must return success for duplicates (O4).
- Business error codes are explicit and stable: duplicate request, invalid SKU, order already acknowledged, seller mismatch, line on hold, tax data missing, **invoice number already used** (Y3).
- Payment reports by type: sales revenue, non-order deductions, payment-gateway forward and reverse settlements, goodwill recoveries, failed-to-supply charges (Y3).

**Lessons for MIOON (PROPOSAL):**

1. **Per-order deadlines.** Store `accept_by`, `pack_by` and `handover_by` on each order at placement. MYOON's rider offers already expire (proposal 020), but nothing makes a boutique confirm in time (C21). For hyperlocal fashion delivery, an unconfirmed order is the main customer-facing failure.
2. **Stable business error codes** that the seller portal maps to plain-language messages, like `ORDER_ALREADY_CONFIRMED` or `INVOICE_NUMBER_USED`.
3. **Settlement reports by component**, so a seller can see forward settlements, reversals and deductions separately.
4. The fulfilment-model PDF (Y4) and authentication details were not read (G8).

### 5.3 Frontend (observed)

The partner portal renders with React (O3). Script hosts suggest Google reCAPTCHA (C18, WEAKLY INFERRED).

---

## 6. Other platforms considered

The open-source marketplaces (Mercur, Medusa, Vendure, Saleor, Spree, Basejump) were analysed in the S0 report (D1 §1–3) and are not repeated. No further commercial platform added information that the five above did not already cover, so none were added.

## 7. Cross-platform summary

| | Amazon.in | Flipkart | Meesho | Shopify | Myntra |
|---|---|---|---|---|---|
| Model | Open marketplace, shared catalog + offers | Open marketplace, shared catalog + "latch" | Open marketplace, unbranded-friendly | Merchant's own store | Curated, brand-only |
| Fashion commission | 0% ≤ ₹1,000, 7–23% above | 0% for Fashion | 0% | n/a (subscription) | Not public, except zero-commission D2C construct |
| Payout | 7 days after delivery | From 3 days after pickup, tiered | 7 days from delivery | n/a | 15 days from delivery |
| Non-GST sellers | GST-exempt goods only | Books only | Yes (Enrolment ID / UIN) | n/a | No |
| Public API | Yes, extensive | Yes | None found | Yes, extensive | Yes |
| Push events | SQS / EventBridge | HTTPS push, by ticket | — | HTTPS / EventBridge / Pub/Sub | Seller-hosted HTTPS |
| Evidence depth | High (public docs) | Medium | Low | High | Medium |

MIOON is closest to **Myntra in curation** (fashion-only, approved sellers), **Flipkart NFBF in fulfilment** (seller packs, platform collects), and **Meesho in seller profile** (small local businesses). That combination drives the blueprint in [file 09](09_MIOON_Technical_Blueprint.md).
