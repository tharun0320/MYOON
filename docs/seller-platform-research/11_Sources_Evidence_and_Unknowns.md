# 11 — Sources, Evidence and Unknowns

All sources accessed **17 November 2026** unless stated. Labels (VERIFIED, STRONGLY INFERRED, WEAKLY INFERRED, UNKNOWN, PROPOSAL) are defined in [README](README.md#evidence-labels-used-in-every-file).

How each source was read:

- **fetch** — read through a page-fetch tool (static HTML, no JavaScript).
- **browser** — opened in the Claude desktop built-in browser (JavaScript rendered), public pages only, not signed in.
- **gh** — read through the GitHub API.
- **disk** — a MYOON file on this PC.

Short quotes are under 15 words. Everything else is paraphrase.

## 1. Source register

### REA

| ID | Source | Read by | Used for |
|---|---|---|---|
| R1 | https://github.com/morluto/rea — README, `mcp.json`, `.agents/skills/reverse-engineer-anything/SKILL.md` | gh | Tool capabilities, prerequisites (Node versions), setup command |

### Amazon (India seller pages and Selling Partner API)

The SP-API docs host `developer-docs.amazon.com` now 301-redirects to `developer-docs.amazon` (Amazon's brand top-level domain). Page "updated" dates are shown where the page gave one.

| ID | Source | Read by | Notes |
|---|---|---|---|
| A1 | https://sell.amazon.in/sell-online/seller-registration-guide | fetch | Registration steps, GST verification, pickup address rule |
| A2 | https://sell.amazon.in/sell-online/faq | fetch | Documents, category approval, barcode/GTIN, payment eligibility |
| A3 | https://sell.amazon.in/fees-and-pricing | fetch | Referral, closing, weight-handling fees; fulfilment channel table; 7-day payments |
| A4 | https://sell.amazon.in/grow-your-business | fetch | Sponsored Products, Brand Registry, Late Dispatch Rate < 2% |
| A5 | https://sell.amazon.in/learn/seller-university | fetch | Seller education |
| A6 | https://sell.amazon.in/ | fetch | Seller app, "40+ real-time business metrics" (testimonial) |
| A7 | https://sell.amazon.in/sell-online/how-to-sell | fetch | **404** — nothing used |
| A10 | https://developer-docs.amazon/sp-api/docs/authorizing-selling-partner-api-applications (2026-09-09) | fetch | Public apps, annual reauthorisation |
| A11 | https://developer-docs.amazon/sp-api/docs/website-authorization-workflow (2026-09-09) | fetch | OAuth code 5-minute expiry, token endpoint |
| A12 | https://developer-docs.amazon/sp-api/docs/self-authorization (2026-09-09) | fetch | Private apps, multiple refresh tokens, token storage advice |
| A13 | https://developer-docs.amazon/sp-api/docs/grantless-operations (2026-09-09) | fetch | Client-credentials scopes, secret rotation operation |
| A14 | https://developer-docs.amazon/sp-api/docs/usage-plans-and-rate-limits (2026-09-09) | fetch | Token bucket, `x-amzn-RateLimit-Limit`, 429 |
| A15 | https://developer-docs.amazon/sp-api/docs/connecting-to-the-selling-partner-api (2026-09-09) | fetch | 1-hour access token; required headers |
| A16 | https://developer-docs.amazon/sp-api/docs/tokens-api ; …/authorization-with-the-restricted-data-token (2026-09-09) | fetch | Restricted Data Token |
| A17 | https://developer-docs.amazon/sp-api/docs/orders-api (2026-09-09) | fetch | Orders v2026-01-01, 2-year window |
| A18 | https://developer-docs.amazon/sp-api/docs/access-orders-pii (2026-09-30) | fetch | PII gated by role and order status |
| A19 | https://developer-docs.amazon/sp-api/docs/listings-items-api (2026-09-09) | fetch | put/patch semantics, issues, JSON listings feed |
| A20 | https://developer-docs.amazon/sp-api/docs/feeds-api ; …/reports-api (2026-09-09) | fetch | Async document flows |
| A21 | https://developer-docs.amazon/sp-api/docs/notifications-api (2026-09-09) | fetch | SQS / EventBridge destinations, CEL filters, backup retrieval advice |
| A22 | https://developer-docs.amazon/sp-api/docs/sp-api-deprecations (2026-09-09) | fetch | Orders v0, Finances v0, notification-type removals |

### Flipkart

| ID | Source | Read by | Notes |
|---|---|---|---|
| F1 | https://seller.flipkart.com/sell-online | browser | Onboarding steps, FBF vs NFBF, listing "latch", payments, Seller Hub app |
| F2 | https://seller.flipkart.com/fees-and-commission | browser | Tiered fixed fee, 0% fashion commission, payment after pickup |
| F3 | https://seller.flipkart.com/api-docs/FMSAPI.html | fetch | OAuth grants, token endpoint, credentials, base URL |
| F4 | https://seller.flipkart.com/api-docs/errors.html | fetch | HTTP status codes |
| F5 | https://seller.flipkart.com/api-docs/best_practices.html | fetch | Token reuse, ordered events, sandbox mention |
| F6 | https://seller.flipkart.com/api-docs/order-api-docs/OMAPIOverview.html | fetch | Shipment endpoints, states, async labels |
| F7 | https://seller.flipkart.com/api-docs/order-api-docs/NotifIntro.html | fetch | Push notifications, signature, at-least-once |
| F8 | https://seller.flipkart.com/api-docs/listing-api-docs/LMAPIOverview.html | fetch | Listing, price, stock, per-location activation |

### Meesho

| ID | Source | Read by | Notes |
|---|---|---|---|
| M1 | https://supplier.meesho.com/ | browser | 0% commission, 0 penalty, non-GST sellers (Enrolment ID / UIN), 7-day payment from delivery, ads gated on regular GSTIN |
| M2 | https://supplier.meesho.com/ | fetch | **403** for the fetch tool; the browser read (M1) succeeded |

### Myntra

| ID | Source | Read by | Notes |
|---|---|---|---|
| Y1 | https://partners.myntrainfo.com/ | browser | Documents, trademark/authorisation, 15-day settlement from delivery, free OMS, growth enablement charge |
| Y2 | https://mmip.myntrainfo.com/ (Myntra Developer Centre) | browser | Three API families: Omni & PPMP, Listing Management, B2B for international brands |
| Y3 | https://documenter.getpostman.com/view/34879541/2sA3JNbLQG ("Myntra Seller API V4") | browser | Inbound/outbound API split, status codes, order push with deadlines, payment reports |
| Y4 | https://myntrascmuistatic.myntassets.com/partner-assets/partners/Sell_V1.pdf | fetch | **Failed: over 10 MB.** Not downloaded (would need owner approval). Fulfilment-model details remain a gap |
| Y5 | Third-party guides from a web search (payu.in, increff.com, unicommerce.com, ginesys.in, others) | search snippets | **Secondary only.** Used only where Y1 agrees |
| Y6 | https://www.myntra.com/sell-on-myntra | browser | A shopping search page with no seller content; `partners.myntra.com` does not resolve |

### Shopify

| ID | Source |
|---|---|
| S1 | https://shopify.dev/docs/api/usage/versioning |
| S2 | https://shopify.dev/docs/api/admin-rest |
| S3 | https://shopify.dev/docs/apps/build/apis/graphql-admin/rate-limits |
| S4 | https://shopify.dev/docs/api/usage/response-codes |
| S5 | https://shopify.dev/docs/apps/build/apis/graphql-admin/bulk-operations/queries |
| S6 | https://shopify.dev/docs/apps/build/apis/graphql-admin/bulk-operations/imports |
| S7 | https://shopify.dev/docs/api/usage/pagination-graphql |
| S8 | https://shopify.dev/docs/api/usage/limits |
| S9 | https://shopify.dev/docs/apps/build/authentication-authorization/access-tokens |
| S10 | https://shopify.dev/docs/apps/build/authentication-authorization/authenticate-standalone-apps |
| S11 | https://shopify.dev/docs/apps/build/authentication-authorization/client-credentials-grant |
| S12 | https://shopify.dev/docs/apps/build/authentication-authorization/id-tokens |
| S13 | https://shopify.dev/docs/api/usage/access-scopes |
| S14 | https://shopify.dev/docs/apps/build/webhooks/subscribe |
| S15 | https://shopify.dev/docs/apps/build/webhooks/verify-deliveries |
| S16 | https://shopify.dev/docs/apps/build/webhooks/delivery-structure |
| S17 | https://shopify.dev/docs/apps/build/webhooks |
| S18 | https://shopify.dev/docs/apps/build/compliance/privacy-law-compliance |
| S19 | https://shopify.dev/docs/api/admin-graphql (error handling) |
| S20 | https://shopify.dev/docs/api/admin-graphql/latest/mutations/inventorySetQuantities |
| S21 | https://shopify.dev/docs/apps/build/apis/graphql-admin/implementing-idempotency |
| S22 | https://shopify.dev/docs/apps/build/inventory-management-apps/manage-quantities-states |
| S23 | https://shopify.dev/docs/api/admin-graphql/latest/objects/InventoryLevel |
| S24 | https://shopify.dev/docs/api/admin-graphql/latest/objects/Product (partly summarised by the fetch tool) |
| S25 | https://shopify.dev/docs/api/polaris |
| S26 | https://shopify.dev/docs/apps/build/app-home/migrate-from-polaris-react |
| S27 | https://shopify.engineering/upgrading-checkout-blocks-app-to-polaris-web-components (16 Jul 2026) |

All Shopify sources were read by fetch.

### Direct observations (browser, public pages, not signed in)

| ID | What was checked | Result |
|---|---|---|
| O1 | `seller.flipkart.com/sell-online`: DOM properties and script hosts | React internals present on DOM nodes (`__reactFiber`, `__reactProps`, `_reactRootContainer`). Script hosts: Microsoft Clarity, Google Analytics, Google Tag Manager, Facebook, Quora pixel, `static-assets-web.flixcart.com`. No `__NEXT_DATA__` |
| O2 | `supplier.meesho.com`: same checks | No React, Vue or Angular markers on the first 400 nodes. Main bundle path `/client/supplier-panel-cms/latest/assets/main.<hash>.js`. A script under `/akam/13/…`. Google Tag Manager, Facebook, Google Ads |
| O3 | `partners.myntrainfo.com`: same checks | React internals present (same markers as O1). Scripts from `myntraspectrum.myntassets.com`, Google Tag Manager, `gstatic.com` and `google.com` |
| O4 | Myntra Seller API V4 public Postman docs | Base URL `api-integration.myntra.com/partner/v4/…`; `access_token` and `x-partner-store` headers; seller-hosted `POST /storefront/v4/order/:sellerorderId`, which is idempotent on duplicates |

### MYOON (disk)

| ID | Source |
|---|---|
| D1 | `docs/MYOON_SELLER_ADMIN_ARCHITECTURE_RESEARCH.md` (S0 report, 12 Nov 2026) |
| D2 | `customer_app/supabase/proposals/011`–`023` |
| D3 | `customer_app/supabase/proposals/021_online_payments_foundation.sql` lines 210–225 (`orders_private.store_settlements`) and line 922 (hard-coded 10% commission; repeated in 022 line 491) |
| D4 | `seller_portal/package.json`, `seller_portal/README.md`, `seller_portal/src/**` |

## 2. Claim register (major conclusions)

| # | Claim | Label | Evidence |
|---|---|---|---|
| C1 | Amazon.in pays sellers every 7 days, eligible 7 days after delivery, for new "Standard" STEP-level sellers | VERIFIED | A2, A3 |
| C2 | Flipkart pays "as fast as 3 days" after pickup; the schedule depends on seller tier | VERIFIED | F2 |
| C3 | Meesho pays on a 7-day cycle from the delivery date | VERIFIED | M1 |
| C4 | Myntra settles 15 days from delivery | VERIFIED | Y1 |
| C5 | Flipkart charges 0% commission on the whole Fashion category; its fixed fee depends on seller tier | VERIFIED | F2 |
| C6 | Amazon.in apparel referral fee is 0% up to ₹1,000 and 15–23% above, varying by sub-category | VERIFIED (rates may change; the page announces revisions) | A3 |
| C7 | Meesho charges 0% commission and no penalty for late dispatch or cancellation | VERIFIED (marketing claim) | M1 |
| C8 | Non-GST selling: Amazon allows it only for GST-exempt goods (with PAN); Meesho accepts an Enrolment ID / UIN; Flipkart requires GSTIN except for books | VERIFIED | A1, M1, F1 |
| C9 | Myntra requires a trademark certificate or a brand-owner authorisation / NOC | VERIFIED | Y1 |
| C10 | Myntra pushes orders to the seller's system carrying accept-by, pack-by, ship-by and customer-promise times | VERIFIED | Y3/O4 |
| C11 | Flipkart notifications are at-least-once, ordered, and require idempotent receivers; set up through a support ticket | VERIFIED | F5, F7 |
| C12 | Shopify webhooks are not ordered; it retries 8 times over 4 hours; dedupe on `X-Shopify-Webhook-Id` | VERIFIED | S15, S16, S17 |
| C13 | Shopify inventory writes support compare-and-swap (`changeFromQuantity`) and idempotency keys tracked for 24 hours | VERIFIED | S20, S21 |
| C14 | Amazon exposes buyer PII only to approved roles and only for certain order states | VERIFIED | A18 |
| C15 | The Flipkart and Myntra public seller marketing sites use React | VERIFIED (public marketing pages only) | O1, O3 |
| C16 | The logged-in Flipkart Seller Hub uses the same stack as its marketing site | WEAKLY INFERRED | O1 only; the dashboard was not seen |
| C17 | Meesho's public seller page uses Akamai bot management | STRONGLY INFERRED | O2 (`/akam/` script path is Akamai's convention) |
| C18 | Myntra's partner portal uses Google reCAPTCHA | WEAKLY INFERRED | O3 (`gstatic.com` + `google.com` scripts) |
| C19 | Shopify app surfaces use Polaris web components | VERIFIED | S25 |
| C20 | Shopify Admin's own frontend framework | UNKNOWN | Not found in S25–S27 |
| C21 | MYOON has no returns tables, no invoice generation, no seller accept-by deadline, and a hard-coded 10% commission | VERIFIED | D2, D3 (text search of proposals 011–023) |
| C22 | MYOON's per-store offer on a shared product matches Flipkart's "latch onto existing listing" and Amazon's offer model | STRONGLY INFERRED | F1, A19, D1 §6.3 |

## 3. Gaps register

| # | Gap | Why | How to close it |
|---|---|---|---|
| G1 | Every logged-in seller screen on Amazon, Flipkart, Meesho and Myntra | No seller accounts | Owner (or a team member) opens their own authorised account and records screenshots or a HAR of chosen screens; analyse with REA (see README setup) |
| G2 | Amazon Seller Central dashboard, Account Health thresholds (ODR, cancellation rate) | Behind login; public pages show only "Late Dispatch Rate < 2%" | Seller University content after sign-up |
| G3 | Amazon returns windows for apparel; A-to-z claim flow | Not on fetched public pages | Amazon.in customer help pages (not read) |
| G4 | SP-API Finances API v2024 transaction model; Orders `searchOrders` parameters; Reports processing statuses; RDT expiry | Pages were stubs or not fetched | Read the API reference pages on `developer-docs.amazon` |
| G5 | Flipkart registration document checklist (shown as graphics), settlement detail, return/RTO charges, tier criteria | Rendered as images or behind login | Flipkart Seller Learning Center after sign-up |
| G6 | Flipkart API pagination and rate limits | Reference page not read (OMAPIRef) | Read https://seller.flipkart.com/api-docs/order-api-docs/OMAPIRef.html |
| G7 | Meesho returns, RTO, claims, catalog QC, bulk upload format, any public API | Only the landing page was readable; Learning Hub not read | Meesho Learning Hub |
| G8 | Myntra fulfilment models (PPMP, Omni, SJIT) in detail; Myntra API authentication flow | PDF over 10 MB; Authentication section not expanded | Owner approves download of Y4; expand the Authentication section of Y3 |
| G9 | Frontend stacks of all logged-in seller panels | No access | G1 |
| G10 | Backend technology of every competitor | Never observable from outside; claims would be guesses | Treat as permanently UNKNOWN unless a company publishes it |
| G11 | Current GST e-commerce operator obligations (TCS under section 52 CGST Act, income-tax TDS under section 194-O, e-invoicing thresholds, place-of-supply rules for intra-state hyperlocal sales) | Legal, changes by notification, not researched in primary sources here | Chartered accountant review **before** settlement code is written (see file 07) |
| G12 | Payment aggregator rules for split settlements and nodal/escrow handling | RBI rules; provider-specific | Confirm with Cashfree (the chosen gateway, per D2) and a payments lawyer |
