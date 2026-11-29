# 08 — Competitor Comparison

Cells state what is **documented or publicly stated**. "—" means no evidence found (not "absent"). "Seller-only" means it exists per public material but the screen was not seen. Evidence quality: **H** official docs read in detail, **M** official public page, **L** marketing claim or secondary source. Source IDs in [file 11](11_Sources_Evidence_and_Unknowns.md).

Priority for MIOON: **P1** must have for launch · **P2** needed within months of launch · **P3** later · **Skip** do not build.

## 1. Onboarding

| Feature | Amazon.in | Flipkart | Meesho | Shopify | Myntra | Evidence | MIOON behaviour | Priority |
|---|---|---|---|---|---|---|---|---|
| Documents | PAN, GST, bank, phone, email (A2) | GSTIN (except books), bank; "3 documents" (F1) | GSTIN or Enrolment ID/UIN, bank (M1) | n/a | PAN, GSTN, cheque, signature, trademark/NOC (Y1) | M | GSTIN, PAN, bank, store address; brand proof only for branded goods | P1 |
| GST verification | Up to 72 h, certificate fallback (A1) | — | — | n/a | — | M | Automatic check via a GST API, admin fallback with certificate upload | P1 |
| Non-GST sellers | Exempt goods only (A1) | Books only (F1) | Yes (M1) | n/a | No (Y1) | M | **Owner + CA decision** (file 07 §2) | P1 decision |
| Pickup address rule | Must be in GST state; one address (A1) | Seller location (F1) | Pickup address (M1) | n/a | — | M | Same-state validation; one location per store | P1 |
| Approval time | Account in 15 min, GST up to 72 h (A2) | Account <10 min; listings live <2 h (F1) | — | n/a | 15–45 business days with selection (Y1) | M | Target 2 business days; status page with clear next step | P1 |
| Curation | Category approvals (A2) | Open | Open | n/a | Brand selection criteria (Y1) | M | Curated: fashion boutiques only, manual approval | P1 |
| Agreement acceptance | — | — | — | n/a | Commercial Terms Agreement (Y1) | L | Versioned acceptance records | P1 |
| Team roles | Seller-only | Seller-only | — | Staff-bound tokens (S9) | — | L | Owner / manager / staff + capabilities | P1 |

## 2. Catalog

| Feature | Amazon.in | Flipkart | Meesho | Shopify | Myntra | Evidence | MIOON behaviour | Priority |
|---|---|---|---|---|---|---|---|---|
| Shared catalog + offers | Yes; listings API (A19) | "Latch" or new (F1) | — | No (own store) | Listing API (Y2) | H/M | **Exists**: offers on shared products. Add "is it already on MYOON?" search first | P1 |
| Attribute schemas | Product-type JSON Schemas (A19) | — | — | Product options (S24) | Brand tag, sizing (Y1) | H/M | Category attribute table, server-validated | P1 |
| Variants | — | — | — | Up to 2,048 per product (S24) | — | H | Size × colour; cap 100 variants per product | P1 |
| Async validation | Issues after acceptance (A19) | — | — | `userErrors` (S20) | — | H | Sync checks on submit + human moderation | P1 |
| Bulk upload | Excel, JSON feeds (A2, A20) | Batch API, FTP (F8) | — | JSONL bulk (S6) | — | H | CSV template + async job | P3 |
| GTIN/barcode | Required unless exempt (A2) | — | — | — | — | M | **Skip**: boutiques sell unbranded or own-label goods | Skip |
| Photoshoot services | — | Catalog & photoshoot services (F1) | — | — | Imaging specs (Y1) | M | Image guidelines + in-app checks; partner photographers later | P3 |

## 3. Orders and fulfilment

| Feature | Amazon.in | Flipkart | Meesho | Shopify | Myntra | Evidence | MIOON behaviour | Priority |
|---|---|---|---|---|---|---|---|---|
| Fulfilment models | FBA, Easy Ship, Self-Ship, Seller Flex (A3) | FBF, NFBF (F1) | Platform shipping (M1) | Merchant's choice | PPMP, Omni (Y2) | M | One model: boutique packs, MYOON rider collects (exists, 015–019) | P1 |
| Order states | Seller-only | 7 shipment states (F6) | — | — | Order line states, holds (Y3) | H | Existing 7 states + deadlines | P1 |
| Accept / pack / ship deadlines | Late Dispatch Rate metric (A4) | Procurement SLA per listing (F8) | NDD programme (M1) | — | `acceptByTime`, `packByTime`, `shipByTime` (O4) | H | `accept_by`, `pack_by`, auto-cancel | **P1** |
| Labels / invoices | Seller-only | Async labels and invoices (F6) | — | — | Invoice number uniqueness (Y3) | H | Gap-free invoice series; handover code label | P1 |
| Cancellation penalties | Metrics affect eligibility (A3, A4) | Tier affects fees (F2) | 0 penalty (M1) | — | Failed-to-supply charges (Y3) | M | Warnings first; performance score; no fines at launch | P2 |
| Returns | Handled by Amazon for FBA/Easy Ship (A2) | RVP and RTO APIs (F6) | — | — | Return APIs (Y3) | H/M | Customer request → seller inspection → refund; admin arbitration | P2 (Phase 3) |
| Push of new orders | Notifications (A21) | Signed HTTPS push (F7) | — | Webhooks (S14) | Push to seller system (O4) | H | Push notification + Realtime nudge in portal | P1 |

## 4. Finance

| Feature | Amazon.in | Flipkart | Meesho | Shopify | Myntra | Evidence | MIOON behaviour | Priority |
|---|---|---|---|---|---|---|---|---|
| Commission (fashion) | 0% ≤ ₹1,000; 7–23% above (A3) | 0% (F2) | 0% (M1) | Subscription | Zero for some D2C (Y1) | M | **Owner decision.** Today 10% hard-coded (D3). Make it a versioned rule | P1 |
| Fixed / closing fee | By price band (A3) | By seller tier (F2) | — | — | Growth enablement charge (Y1) | M | None at launch | Skip (for now) |
| Logistics fee | Weight-based (A3) | Local/zonal/national (F1, F8) | "Lowest cost shipping" (M1) | — | — | M | Delivery fee already paid by customer (D3) | — |
| Payout timing | 7 d after delivery (A2) | From 3 d after pickup, tiered (F2) | 7 d from delivery (M1) | n/a | 15 d from delivery (Y1) | M | Weekly run; earnings eligible 7 days after delivery (after return window) | P1 (Phase 4) |
| Statement components | — | — | — | — | Typed payment reports (Y3) | H | Ledger with entry types; CSV export | P1 (Phase 4) |
| Seller tiers | STEP levels (A3) | Darwin tiers (F2) | — | — | — | M | **Skip** until 1,000+ sellers | Skip |

## 5. Growth and support

| Feature | Amazon.in | Flipkart | Meesho | Shopify | Myntra | Evidence | MIOON behaviour | Priority |
|---|---|---|---|---|---|---|---|---|
| Ads | Sponsored Products (A4) | Flipkart Ads (F1) | Meesho Ads (M1) | — | Myntra Ads (Y1) | M | Not until customer traffic justifies an auction | Skip (now) |
| Insights | 40+ metrics (A6) | Price and product recommendations (F1) | Business Insights (M1) | — | Partner Insights (Y1) | L/M | Simple daily rollups; no recommendations engine | P2 |
| Education | Seller University, EN + HI (A5) | Learning Center (F1) | Learning Hub (M1) | — | Partner University (Y1) | M | Short in-app guides; video later | P2 |
| Support | Seller support (A6) | One-click support (F1) | 24/7, email (M1) | — | — | L | In-app ticket + WhatsApp contact | P2 |
| Mobile app | Yes (A6) | Yes (F1) | — | — | — | M | Responsive web first; PWA install prompt; native later if needed | P1 (responsive) |
| Public API | Extensive (A10–A22) | Yes (F3–F8) | None found | Extensive (S1–S24) | Yes (Y2, Y3) | H | Not until sellers ask | P3 |

## 6. Ideas worth adapting

1. **Per-order deadlines with automatic cancellation** (Myntra, Amazon metrics). Biggest customer-experience lever for hyperlocal delivery.
2. **"Is it already listed?" before "create new"** (Flipkart latch). MYOON's data model already supports it.
3. **Compare-and-swap stock edits and idempotency keys** (Shopify). MYOON is half-way there.
4. **Named, stable business error codes** (Myntra, Shopify). Makes the portal's error messages accurate.
5. **Statements by component and documents as async jobs** (Myntra payment reports, Amazon reports).
6. **Pickup state = GST state validation** (Amazon). Cheap; prevents tax mismatches.
7. **Fraud warning on seller pages** (Myntra).
8. **Low-friction onboarding for small sellers** (Meesho). Keep MIOON's seven screens short and forgiving.

## 7. Enterprise complexity to avoid

| Avoid | Why it exists elsewhere | Why MIOON does not need it |
|---|---|---|
| Multiple fulfilment models (FBA, warehousing) | National logistics networks | MIOON is hyperlocal with its own riders |
| Seller tiers changing fees and payout speed | Millions of sellers; incentive design | Too few sellers for tiers to mean anything |
| Advertising auctions | Large traffic to monetise | No inventory of attention yet |
| Public seller API, OAuth app ecosystem, notification destinations | Third-party integrators | Boutiques use the portal directly |
| Feeds in multiple formats (XML, flat file, JSON) | Legacy integrations | One CSV format for bulk, later |
| GTIN requirement | Branded catalog deduplication | Boutique goods are mostly unbranded |
| Region and marketplace dimensions on every call | Global presence | India-only |
| Separate shipment entity per order | Split shipments from many warehouses | One boutique, one parcel per order |
