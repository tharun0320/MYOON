# 02 — Complete Feature Inventory

Every seller feature area from the brief (A–F). For each feature the table gives: business purpose, user flow and screens, validation and failure cases, competitor evidence, backend responsibilities and data, security, and **MIOON status**.

**MIOON status** uses four values:

| Status | Meaning |
|---|---|
| **UI** | Screen exists in `seller_portal` with fixture data (D4) |
| **DB** | Table or RPC exists in proposals 011–023 (D2) |
| **S0** | Designed in the S0 report proposals 024–030 (D1 §7) |
| **NEW** | Not designed anywhere yet; proposed in this research |

Competitor evidence cites [file 11](11_Sources_Evidence_and_Unknowns.md) IDs. "Seller-only" means the screen is behind login and was not seen (G1); what the platform *does* there is known only from public docs.

---

## A. Seller onboarding

| Feature | Purpose | Flow and screens | Validation and failure cases | Competitor evidence | Backend and data | Security | MIOON status |
|---|---|---|---|---|---|---|---|
| Registration and sign-in | Create an identity the seller controls | Phone or email → OTP → account → onboarding | OTP expired / wrong / too many attempts; number already registered; sign-up abandoned mid-way | Amazon: email + phone (A2); Meesho: phone-first (M1, marketing) | Supabase Auth user + `profiles` row (exists) | OTP rate limits; no account enumeration in error text | **UI** (`/register`, approved design), backend **S0** (S6 adapter) |
| Business and tax details | Establish the legal seller and tax position | Legal name, GSTIN (or exemption path), PAN, taxpayer type | GSTIN format/checksum; PAN–GSTIN mismatch (PAN is characters 3–12 of a GSTIN); GSTIN cancelled or suspended; state code of GSTIN ≠ pickup state | Amazon verifies GST, up to 72 h, certificate fallback (A1); Flipkart GSTIN except books (F1); Meesho Enrolment ID / UIN (M1); Myntra GSTN certificate (Y1) | `store_tax_profiles` exists with `verification_status` (D1 §6.2); verification is an admin task or a GST API call | GSTIN and PAN are business identifiers, not secrets, but PAN of a proprietor is personal data: restrict to owner and admins | **UI** (Business & tax screen), **DB** (table), **S0** (`seller_tax_profile_propose`) |
| KYC and document upload | Prove identity and authority | Upload GST certificate, cancelled cheque, signatory signature, brand authorisation | Wrong file type; file too large (Amazon caps GST certificate at 10 MB, A1); unreadable scan; expired authorisation | Myntra: PAN, GSTN, cancelled cheque, signature, trademark or NOC (Y1) | Private bucket; `seller_documents` table (type, status, reviewer) | Private storage only; signed URLs with short expiry; never public | **NEW** (S0 has media upload for products only) |
| Bank account verification | Pay the right account | Account number, IFSC, holder name → penny-drop or reverse-penny-drop verification → name match | IFSC not found; name mismatch; account closed; NRE account; verification provider timeout | All four Indian platforms require a bank account (A1, F2, M1, Y1) | `seller_bank_accounts` with masked number, verification status, provider reference; full number held by the payment provider where possible | Highest-sensitivity field. Masked display (approved design shows masked + Show/Hide), audit every change, cooling-off before first payout to a changed account | **UI** (Bank & payouts screen, approved), backend **NEW** |
| Store creation | Customer-facing identity | Store name, logo, cover, description, category focus | Duplicate name (Amazon requires unique names, A1); offensive name; image too large | All platforms | `stores` exists (D1 §6.2) | Name and images go through moderation before public | **UI** (Store setup), **DB** |
| Pickup and return address | Where riders collect and returns go | Address + map pin + hours | Pin outside serviceable area; pickup state ≠ GST state (Amazon rule, A1); return address missing | Amazon one pickup address at registration (A1) | `stores.location` (PostGIS), `store_hours`, `location_verified` exist | Address change clears `location_verified` and raises an admin task (S0 §7.3) | **UI** (Location & hours), **DB** |
| Seller agreement | Legal acceptance | Show agreement version → explicit accept | Agreement updated after acceptance → re-accept required | Myntra "Commercial Terms Agreement" (Y1) | `seller_agreement_acceptances (store_id, version, accepted_by, accepted_at, ip_hash)` | Append-only | **NEW** |
| Review and submit | One place to check everything | Summary → submit (native disabled until complete) | Incomplete sections; data changed elsewhere while reviewing | — | `seller_applications.status` | Submit is idempotent | **UI** (approved), **S0** (`seller_applications`) |
| Approval / rejection | Platform decides | Admin queue → approve, reject, request changes → seller notified | Partial approval (e.g. tax verified, bank pending); reapplication after rejection | Myntra 15–45 business days with selection criteria (Y1); Flipkart "<10 minutes" account creation, approval separate (F1) | `seller_applications` + `store_status_events` | Admin action audited (S0 §7.7) | **UI** (Application status), **S0** |
| Re-onboarding and recovery | Get a locked-out or suspended seller back | Suspended store → reason → fix → request reinstatement; lost phone → account recovery | Owner leaves the business; phone number reassigned by telco | — (seller-only) | `store_status_events`; ownership transfer RPC (S0) | Recovery must not bypass MFA; ownership transfer needs admin review | **S0** (ownership transfer), recovery **NEW** |
| Roles and team invitations | Let staff help without owner credentials | Owner invites by email/phone → role → accept → active | Invite expired; invitee already in another store; removing the last owner | Shopify online tokens tied to a staff member (S9) | `store_staff`, `store_staff_invitations` (token hash) | Role checks server-side; tokens hashed | **UI** (Team), **DB** (`store_staff`), **S0** (invitations) |

---

## B. Seller dashboard

| Feature | Purpose | Flow and screens | Failure cases | Competitor evidence | Backend and data | Security | MIOON status |
|---|---|---|---|---|---|---|---|
| Navigation shell | Reach every area in one or two clicks | Left rail (desktop) / bottom bar or drawer (mobile); store switcher for multi-store users | User belongs to no active store; store suspended | All platforms have a mobile seller app (A6, F1) | `seller_context()` RPC (S0) | Menu reflects role, server re-checks | **UI** |
| KPI cards | Today's state at a glance | Orders to confirm, to pack, ready for pickup; today's sales; payouts due | Zero data on day one; partial failure of one card | Amazon "40+ real-time business metrics" (A6); Myntra Partner Insights (Y1) | `seller_dashboard_summary(store, from, to)` (S0 §7.6) | Only the active store's data | **UI**, **S0** |
| Pending actions | Prevent missed deadlines | List sorted by deadline: confirm by, pack by, documents expiring, products rejected | Many actions → paging | Myntra deadlines on each order (O4) | Needs `accept_by`/`pack_by` columns (**NEW**, see D) | — | **NEW** |
| Notifications | Tell sellers what changed | Bell + list; push to phone for new orders | Duplicate push; push to removed staff | Flipkart and Shopify push events (F7, S14) | `seller_notifications`; FCM tokens exist (proposal 017/020) | Notification content must not leak PII to lock screens | Partial **DB** (FCM), seller feed **NEW** |
| Performance summary | Show how the seller is doing | Confirm rate, on-time handover, cancellation rate, return rate | Too little data → show "not enough orders yet" | Amazon Late Dispatch Rate < 2% for incentives (A4) | Nightly rollup table | — | **NEW** (Phase 5) |
| Empty, loading, error states | Never a blank screen | Skeletons; empty state with next step; error with retry | Offline; RPC timeout | — | — | Error text never echoes raw database messages | **UI** (shared `LoadingState`, `States`) |
| Real-time updates | New orders appear without refresh | Supabase Realtime subscription on a seller-safe channel, or polling every 30 s | Realtime disconnect | Shopify webhooks not ordered → reconcile (S17) | Realtime over RLS-protected table, or broadcast from server | Channel must be authorised per store | **NEW** (decision in file 09) |

---

## C. Catalog and product management

| Feature | Purpose | Flow and screens | Validation and failure cases | Competitor evidence | Backend and data | Security | MIOON status |
|---|---|---|---|---|---|---|---|
| Create product | Add sellable item | Choose: match existing product **or** create new → category → attributes → variants → images → price/stock → submit | Duplicate of an existing product; required attribute missing | Flipkart "latch" vs new (F1); Amazon put/patch (A19) | `seller_product_create_draft` (S0) | Server generates ids | **UI** (Product editor), **S0** |
| Category selection | Drives attributes and tax | Tree or search → leaf category | Category needs approval (Amazon restricted categories, A2) | A2 | `categories` with attribute schema per category | — | Partial (`products.category` text); schema **NEW** |
| Fashion attributes | Searchable, filterable catalog | Size, colour, fabric, fit, pattern, occasion, sleeve, neck, brand | Free-text colours ("navy-ish"); size not in size chart | Myntra needs brand tag details and accurate sizing (Y1); Amazon product-type JSON Schemas (A19) | `products.attributes` (jsonb, exists) validated against a category schema | Validate on server, not only in the form | **DB** (column), validation **NEW** |
| Variants and SKUs | One product, many sizes/colours | Option grid → generate variants → per-variant SKU, price override, stock | Too many variants (Shopify caps at 2,048, S24); duplicate SKU in a store | S24 | `product_variants`, `offer_variant_stock` exist | — | **DB**, **UI** |
| Images | Sell visually | Upload → crop → order → set primary | Wrong type, too large, too small, watermark, text overlay; upload interrupted | Myntra imaging specs (Y1) | Private upload bucket → verify → public bucket (S0 §7.5, §8.4) | Content-sniffing, size limits, EXIF strip | **UI** (Images editor), **S0** |
| Bulk upload | Many products at once | Download template → fill → upload → async validation → error file | Wrong template version; partial success | Amazon Excel and JSON feeds (A2, A20); Shopify bulk JSONL (S6) | Job table + per-row results | File scanned; rows validated individually | **NEW** (Phase 6) |
| Quality checks | Keep catalog trustworthy | Automatic checks on submit → moderation queue | Blurry image; title stuffing; banned words | Amazon issues returned after acceptance (A19) | Checks in submit RPC + admin queue | — | **S0** (submit validation) |
| Approval and moderation | Human gate for new products | Draft → pending review → approved / rejected with reason → resubmit | Edit of approved product needs a change request | Amazon async issues (A19); Flipkart live in <2 h (F1) | `products.moderation_status`, `product_change_requests` (S0 §7.4) | Only moderation RPCs set customer visibility | **UI** (Moderation banner), **S0** |
| Pricing, MRP, discounts | Price legally and competitively | Selling price ≤ MRP; scheduled sale price | Price > MRP is illegal under Legal Metrology rules (verify with counsel, G11); price swing > bound | Flipkart listing API has MRP and price (F8) | `product_offers.price`, `original_price`, constraint `original > price` exists | Bounded change per edit (S0 owner decision) | **UI** (Price modal), **DB** |
| Listing states | Seller knows where each product stands | Draft, pending review, active, inactive (seller off), rejected, suspended (platform) | Out of stock ≠ inactive | — | `moderation_status` + `product_offers.is_active` | — | **S0** |
| Search, filter, sort, paginate | Find products fast | Search by name/SKU; filter by status, category, stock; sort; keyset paging | Large catalogs | Shopify cursor paging (S7) | `seller_products_list` with keyset pagination | Store-scoped | **UI** (list), **S0** |

---

## D. Inventory and orders

| Feature | Purpose | Flow and screens | Validation and failure cases | Competitor evidence | Backend and data | Security | MIOON status |
|---|---|---|---|---|---|---|---|
| Stock tracking | Never sell what is not there | Per-variant stock; set or adjust; history | Concurrent edits from two staff | Shopify named quantities + compare-and-swap (S20, S22) | `offer_variant_stock`; `inventory_adjustments` ledger (S0) | Only staff of the store | **UI** (Stock modal, history), **S0** |
| Reservations | Hold stock during checkout | Reserve at quote/order → release on timeout or cancel | Reservation leak | Shopify `reserved`, `committed` (S22) | Reservations with TTL exist (D1 §6.3) | — | **DB** |
| Low-stock alerts | Restock before selling out | Threshold per variant → dashboard + notification | Alert storm | — | Threshold column + nightly or trigger-based check | — | **NEW** (Phase 5) |
| Order lifecycle | Move an order from placed to delivered | Placed → confirmed → packing → ready → out for delivery → delivered / cancelled | Illegal transition; double click | Flipkart shipment states (F6) | `orders`, `order_status_events`, state machine (D2) | Lock before authorise before mutate | **UI**, **DB** |
| Accept / reject with deadline | Customer gets a fast answer | New order → confirm or reject within `accept_by` → auto-cancel and refund if missed | Boutique closed; staff asleep | Myntra `acceptByTime`, `packByTime`, `shipByTime` (O4) | **NEW** columns + a scheduled sweep | Auto-cancel is a system actor in the event log | **NEW** |
| Packing and invoice | Legal tax invoice per order | Pack → generate invoice (sequential number per store per financial year) → print | Invoice number reuse (Myntra error 2068, Y3); missing HSN | Flipkart invoices endpoint (F6) | **NEW** `tax_invoices` with gap-free numbering | Invoices immutable once issued; corrections via credit note | **NEW** |
| Shipping labels | Identify parcel at handover | Print label with order code + QR | Label generation slow (Flipkart up to 30 min, F6) | F6 | For MYOON riders: a handover code, already in proposal 018 | — | **DB** (handover), label print **NEW** (small) |
| Pickup scheduling | Rider arrives when parcel is ready | "Ready for pickup" triggers dispatch wave | No rider available | Flipkart NFBF pickup (F1) | Dispatch proposals 015–017 | — | **DB** |
| Shipment tracking | Seller sees where the parcel is | Timeline from events | — | Shopify / Flipkart events | `order_status_events`, delivery assignments | Rider location never shown to seller beyond status | **DB**, read model **S0** |
| Cancellation | Customer or seller cancels | Request → review → refund | Cancel after handover | Meesho "0 penalty" for cancellations (M1) | `order_cancellation_requests`, cancel RPCs (D2) | — | **DB**, **UI** |
| Returns | Customer sends back | Request with reason + photos → seller or platform approves → pickup → quality check at boutique → refund or reject | Damaged return; wrong item returned; window expired | Flipkart RVP vs RTO (F6); Myntra return APIs (Y3) | **NEW** `return_requests`, `return_items`, `return_events` | Photos private; decisions audited | **NEW** (Phase 3) |
| Refunds | Return money | Triggered by cancel/return → gateway refund → status | Gateway failure; partial refund | — | `payment_refunds` exists (021) | Only server triggers refunds | **DB** |
| Failed delivery and RTO | Parcel comes back undelivered | Attempt failed → reattempt or return to boutique → restock | Customer unreachable; COD refused | Flipkart self-ship delivery attempts and RTO (F6) | Delivery proposals handle attempts (019); RTO-to-boutique flow **NEW** | — | Partial |
| History and audit | Who did what, when | Order timeline in the detail page | — | — | `order_status_events` append-only (D2) | Tamper triggers exist | **DB**, **UI** |
| Overselling protection | Two customers cannot buy the last item | Locked decrement at order creation | Race between checkout and seller stock edit | Shopify CAS (S20) | Ordered row locks exist (D1 §6.3) + CAS on seller edits (S0) | — | **DB**, **S0** |

---

## E. Financial operations

| Feature | Purpose | Flow and screens | Validation and failure cases | Competitor evidence | Backend and data | Security | MIOON status |
|---|---|---|---|---|---|---|---|
| Commission | Platform revenue | Rate per category, versioned, shown before listing | Rate change mid-order → use the rate at order time | Amazon category %, Flipkart 0% fashion + tiered fixed fee, Meesho 0% (A3, F2, M1) | **NEW** `commission_rules` (versioned); today hard-coded 10% (D3) | Only finance admins change rules; audited | **DB** (hard-coded), **NEW** |
| GST on fees | Platform invoices its fees with GST | Monthly fee invoice to seller | — | Amazon adds 18% GST on fees (A3) | **NEW** platform fee invoices | — | **NEW** |
| Tax invoices (customer) | Legal requirement on sale | See D: packing | — | — | **NEW** `tax_invoices` | — | **NEW** |
| TCS / TDS | Statutory deductions by e-commerce operator | Deducted at settlement, shown on statement, certificates issued | Rates change by notification | Not on public pages read | **NEW** columns on settlement lines — **needs CA validation (G11)** | — | **NEW** |
| Settlement calculation | What the seller earns per order | Order delivered → return window closes → settlement line created | Return after settlement → clawback | Amazon 7 d after delivery, Meesho 7 d from delivery, Myntra 15 d from delivery (C1–C4) | `store_settlements` per order exists (D3); needs components and a hold date | — | **DB** (basic), redesign **NEW** |
| Payouts | Move money to bank | Weekly payout run batches eligible lines → gateway transfer → UTR shown | Transfer fails; bank changed recently | Flipkart tier-dependent (F2) | **NEW** `payout_batches` | Payout only to verified account; cooling-off after bank change | **NEW** |
| Reconciliation | Every rupee explained | Statement: orders, refunds, fees, deductions, payout | Gateway report disagrees with ledger | Myntra payment report types (Y3) | **NEW** ledger (`seller_ledger_entries`) | Read-only to sellers | **NEW** |
| Reports | Download for accountants | Monthly statement CSV/PDF; GST reports | Large exports → async job | Amazon Reports API (A20); Shopify bulk (S5) | Export jobs → private storage → signed URL | Signed URL expiry; store-scoped | **NEW** (Phase 4) |
| Disputes | Seller contests a deduction | Raise dispute on a ledger line → admin reviews → adjustment | — | `store_settlements.settlement_status` has `disputed` (D3) | `settlement_disputes` | Audited | **NEW** |

---

## F. Growth, support and management

| Feature | Purpose | Competitor evidence | MIOON approach | Status |
|---|---|---|---|---|
| Promotions and coupons | Drive sales | Amazon coupons and deals (A5 topic list); Myntra discounts API (Y3) | Seller-funded discount on own offers only; platform coupons stay admin-only. Phase 6 | **NEW** (S0 marked "not V1") |
| Advertising | Paid visibility | Sponsored Products (A4), Flipkart Ads (F1), Meesho Ads (M1), Myntra Ads (Y1) | Not before there is enough traffic to auction. Phase 6+ at the earliest | Deferred |
| Product analytics | Which products sell | Myntra Partner Insights (Y1); Meesho Business Insights (M1) | Views → add-to-cart → orders per product, from a nightly rollup | **NEW** (Phase 6) |
| Ratings and reviews | Trust | Review tables and helpful votes exist on the customer side (proposal 007, not hosted) | Seller can read and reply once; cannot delete | Partial |
| Customer support | Resolve issues | Amazon Seller Support, Flipkart "one click", Meesho 24/7 (A6, F1, M1) | In-app "Get help" with category → ticket in admin panel; WhatsApp link later | **NEW** (Phase 5) |
| Seller performance and account health | Hold sellers to standards | Amazon Late Dispatch < 2% (A4); Flipkart tiers and reliability score (F1, F2) | Four metrics: confirm-in-time, on-time handover, seller cancellation, return rate. Warnings before penalties | **NEW** (Phase 5) |
| Compliance warnings | Tell sellers what must change | Myntra fraud notice (Y1) | Banners for expiring documents, rejected products, suspended store | **NEW** |
| Notification preferences | Control noise | — | Per-channel toggles for non-critical events; order events cannot be disabled | **NEW** |
| Settings and permissions | Owner controls the store | Shopify staff-bound tokens (S9) | Role matrix (S0 §8.2) | **UI** (Team), **S0** |

---

## Coverage summary

| Area | Features | Already UI or DB | Designed in S0 | New in this research |
|---|---|---|---|---|
| A Onboarding | 11 | 8 | 6 | 4 (documents, bank verification, agreements, recovery) |
| B Dashboard | 7 | 3 | 2 | 4 (pending actions, notifications feed, performance, realtime) |
| C Catalog | 11 | 7 | 6 | 3 (category schema, attribute validation, bulk upload) |
| D Inventory and orders | 15 | 11 | 3 | 5 (deadlines, invoices, labels, returns, RTO-to-boutique) |
| E Financial | 9 | 2 | 0 | 9 |
| F Growth | 9 | 2 | 1 | 7 |

The largest uncovered area is **E — financial operations**, followed by **returns**. Both are where competitor evidence is strongest, and both carry legal requirements ([file 07](07_Security_and_Infrastructure.md#2-legal-and-compliance-needs-professional-validation)).
