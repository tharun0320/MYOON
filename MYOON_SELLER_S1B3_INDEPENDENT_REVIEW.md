# MYOON Seller Portal — Stage S1B-3 Independent Acceptance Review

**Audit Date:** 2026-11-12  
**Reviewer:** Independent Quality & Security Audit (Codex Reviewer Persona)  
**Scope:** Stage S1B-3 Seller Orders Management (`seller_portal`, `packages/contracts`, proposals `011`–`023`)  
**Audit Mode:** Read-Only Independent Acceptance Audit  
**Recommendation:** **APPROVE (Frontend & Contracts) / HOLD (Production SQL Deployment pending Proposal 029)**

---

## Executive Summary

Stage S1B-3 (Seller Orders Management) was audited against all functional, security, privacy, and architectural requirements outlined in the S0 Master Architecture, S1B-3 Specification, and PostgreSQL proposals 011–023.

The audit verified:
1. **Contract Integrity & Types:** Zero compilation errors, 77/77 passing contracts tests, rigorous branded IDs, and strict separation between deployed, local-only, and proposed RPCs.
2. **Authorization & Multi-Tenancy:** Role-based access control (Owner/Manager vs. Staff), store lifecycle enforcement (Suspended, Pending, Active), and multi-tenant isolation (foreign orders return opaque 404 Not Found, identical to non-existent orders).
3. **Fulfillment & Concurrency:** Strictly validated status transitions (`placed → confirmed → packing → ready_for_delivery`), atomic race condition handling (e.g. concurrent confirms, pack racing cancellation), single-use cancellation review/escalation, and single stock restoration.
4. **Verified Handover:** 5-minute timeout window enforcement, request-ID idempotency and collision prevention, rider confirmation simulation, and clear distinction of payment modes.
5. **Customer Privacy (Zero PII Leakage):** Complete omission of customer recipient names, mobile numbers, and street address lines from contracts, repository responses, and UI components. Delivery area is restricted to city and postal code only.
6. **Regression & Accessibility:** 193/193 unit/integration tests passing, 162/162 Playwright E2E tests passing across 3 viewports (360px, 768px, 1280px), 0 WCAG 2.1 AA violations, 0 bundle leaks across 41 production chunks, and zero regressions across S1A, S1B-1, and S1B-2.

---

## 1. Audit Findings Matrix (PASS / FAIL)

| Dimension | Scope / Requirement | Audit Outcome | Determination |
|---|---|---|---|
| **1. SQL Contract Accuracy** | Order statuses conform to `011` constraint (`placed`, `confirmed`, `packing`, `ready_for_delivery`, `out_for_delivery`, `delivered`, `cancelled`) | Matches SQL schema precisely | **PASS** |
| | Payment statuses conform to `021` check constraint (`pending_collection`, `collected`, `voided`, `reconciled`, `refund_pending`, `refunded`) | Matches SQL schema precisely | **PASS** |
| | Cancellation states conform to `011`/`013` schema (`pending`, `approved`, `rejected`, `escalated`) | Matches SQL schema precisely | **PASS** |
| | Fulfillment transitions match `020:seller_advance_order_status` (`ADVANCE_FROM` map) | Validated across all transitions | **PASS** |
| | Handover contracts conform to `018:order_acknowledge_handover` with 5-minute expiry | Validated with cached retry and timeout | **PASS** |
| | Request-ID requirements: only `order_acknowledge_handover` enforces `p_request_id`; other RPCs rely on server-state idempotency without inventing phantom client params | Conforms to SQL signatures | **PASS** |
| | Distinguishes deployed (none), local proposals (`013`, `014`, `018`, `020`, `021`), and proposed (`seller_orders_list`, `seller_order_details`) | Clearly documented in `catalog.ts` | **PASS** |
| **2. Order Authorization** | Owner and Manager have full access (queue, detail, advance, cancel, review, handover) | Verified in unit, fixture, and E2E | **PASS** |
| | Staff can view queue/detail, advance status, and acknowledge handover | Verified in unit and E2E | **PASS** |
| | Staff CANNOT cancel orders or review cancellation requests (enforces `42501 unauthorised`) | Verified in fixture and UI action hiding | **PASS** |
| | Suspended store (`devfx-mira-handloom`): can view, advance, and handover to fulfill in-progress orders; cannot cancel or review | Verified in fixture and E2E | **PASS** |
| | Pending store (`devfx-sutra-lane`): all order access refused | Verified in fixture and E2E | **PASS** |
| | Foreign store isolation: direct URL or API access to another store's orders returns opaque 404 (prevents order enumeration) | Verified in fixture and E2E | **PASS** |
| | Customer contact privacy at repository level: response shapes contain 0 customer names, phones, or street addresses | Verified via bundle scan and tests | **PASS** |
| **3. Fulfillment & Cancellation** | 3 concurrent order confirmations: exactly 1 returns `SUCCESS` (1 event written), 2 return `ALREADY_IN_TARGET_STATUS` (0 events written) | Verified via atomic simulation tests | **PASS** |
| | Sequential progression: `placed → confirmed → packing → ready_for_delivery` | Fully verified | **PASS** |
| | Pack racing cancellation: atomic resolution; produces exactly 1 cancellation event; stock restored at most once | Verified in concurrency test | **PASS** |
| | Cancellation after delivery: rejected with `CANCELLATION_NOT_ALLOWED` | Verified in fixture tests | **PASS** |
| | Duplicate cancellation: returns `ALREADY_CANCELLED` with original reason, 0 additional events, 0 duplicate stock restoration | Verified in fixture tests | **PASS** |
| | Duplicate cancellation review: rejected with `REQUEST_ALREADY_DECIDED` | Verified in fixture tests | **PASS** |
| | Duplicate escalation: rejected with `REQUEST_ALREADY_ESCALATED` (prevents duplicate event insertion) | Verified in fixture tests | **PASS** |
| | Cancellation approval vs. packing race: approved cancellation cancels order; packing is blocked | Verified in fixture tests | **PASS** |
| | Unknown-stock cancellation behavior: `null` stock preserved as unknown (not coerced to 0) | Conforms to S1B-2 invariant | **PASS** |
| **4. Handover** | Correct assignment and order validation: order must be `ready_for_delivery`, rider must be `assigned` | Verified in handover tests | **PASS** |
| | Request-ID reuse on same order/assignment returns cached result (`AWAITING_RIDER`) | Verified in handover tests | **PASS** |
| | Different payload with existing request ID throws `HANDOVER_REQUEST_REUSED` | Verified in handover tests | **PASS** |
| | Expired handover requests: after 5 minutes returns `HANDOVER_EXPIRED`; subsequent request with new ID succeeds | Verified in handover tests | **PASS** |
| | Rider confirmation moves order to `out_for_delivery` (simulated via test actor) | Verified in handover tests | **PASS** |
| | Payment mode handling: COD voids pending collection; Online marks refund pending | Verified in fixture tests | **PASS** |
| **5. UI & Data Consistency** | Order status never changes optimistically; always displays server-confirmed state | Verified in stale-confirm test | **PASS** |
| | Server-refused actions trigger automatic reload of latest server order state | Verified in error handling tests | **PASS** |
| | Dashboard order counts update synchronously on mutation | Verified in dashboard sync test | **PASS** |
| | Order list and order details stay in sync | Verified in integration tests | **PASS** |
| | Switching stores clears previous-store order cache completely | Verified in query cache tests | **PASS** |
| | Switching accounts clears previous-account order cache completely | Verified in auth switch tests | **PASS** |
| | Keyset pagination on `(placed_at, id)` with opaque cursor: no skipped or duplicate orders | Verified in pagination tests | **PASS** |
| **6. Customer Privacy** | Synthetic records and contracts omit customer name, phone number, and street address lines 1 & 2 | Verified in contracts & bundle scan | **PASS** |
| | Information distinction: PII is completely stripped from server responses, NOT merely hidden with CSS | Verified in repository layer | **PASS** |
| **7. Regression & A11y** | All existing S1A navigation, S1B-1 products, and S1B-2 inventory suites pass without error | Verified in full regression suite | **PASS** |
| | Automated axe WCAG 2.1 AA audits across all order pages, dialogs, and states | 0 violations across all 3 viewports | **PASS** |
| | Production build and bundle scan: 0 security findings, 0 leaked credentials or contact data | 41 chunks scanned, clean exit | **PASS** |

---

## 2. Defects & Risk Classification

### High Severity Defects (Existing SQL Proposals)

1. **[DEFECT-SQL-HIGH-01] Rider Handover Confirmation Rejects Non-COD Online Payments in SQL Proposal 018**
   - **Location:** `customer_app/supabase/proposals/018_verified_boutique_handover.sql`, lines 106–108:
     ```sql
     if p.payment_method <> 'cash_on_delivery' or p.payment_status <> 'pending_collection' then
         return jsonb_build_object('status','REJECTED','code','PAYMENT_STATE_INVALID');
     end if;
     ```
   - **Impact:** In the existing SQL proposal, any order paid online (even if fully `collected`) will be unconditionally rejected when a delivery partner attempts to confirm handover at the boutique.
   - **Status in S1B-3:** The Seller Portal fixture correctly implements the intended business rule (allowing online orders where `payment_status IN ('collected', 'reconciled')`).
   - **Remediation Required:** Additive migration in Proposal 029/030 updating `confirm_handover` to accept collected online payments.

2. **[DEFECT-SQL-HIGH-02] Customer Privacy Leak in Default Orders RLS and Details RPC (Proposals 011 & 012)**
   - **Location:**
     - `011_orders_foundation.sql`: RLS policy `orders_read` grants `SELECT` to all active store staff (`is_store_staff(store_id)`), exposing columns `recipient_name`, `contact_mobile`, `address_line1`, `address_line2`.
     - `012_order_history_and_details.sql`: `order_details` RPC returns recipient name, mobile, and full address.
   - **Impact:** If the Seller Portal were wired to `order_details` or direct table queries, every store employee would have access to full customer contact details and physical addresses, violating customer privacy and platform security guidelines.
   - **Status in S1B-3:** The Seller Portal team correctly bypassed `order_details` and created proposed contracts for `seller_order_details` (Proposal 029), which strips all PII.
   - **Remediation Required:** Deploy Proposal 029 with `seller_order_details` and revoke direct table `SELECT` privileges on sensitive columns for staff.

---

### Medium Severity Defects (Existing SQL Proposals & Backend Gaps)

1. **[DEFECT-SQL-MED-01] Missing Role Checks in Cancellation RPCs (Proposal 013)**
   - **Location:** `013_order_cancellation.sql`: `order_cancel_by_seller` and `order_cancellation_review` only check `is_store_staff(v_store_id)`.
   - **Impact:** In the SQL proposal, standard store staff can cancel orders or review/approve customer cancellations, violating the S0 authorization matrix (which restricts cancellation and review to Owner and Manager).
   - **Status in S1B-3:** Fixture correctly enforces `role IN ('owner', 'manager')` and rejects staff with PostgreSQL error `42501 unauthorised`.
   - **Remediation Required:** Add role check in Proposal 029.

2. **[DEFECT-SQL-MED-02] Duplicate Escalation Event Vulnerability (Proposal 013)**
   - **Location:** `013_order_cancellation.sql`: `review_cancellation_request` allows escalating an already-escalated request repeatedly without throwing an error, appending duplicate rows to `order_status_events`.
   - **Impact:** Pollutes audit trail and order timeline with duplicate events.
   - **Status in S1B-3:** Fixture strictly rejects repeated escalation with `REQUEST_ALREADY_ESCALATED`.
   - **Remediation Required:** Enforce state check in Proposal 029.

3. **[DEFECT-SQL-MED-03] Stock Coalesce Corrupts Unknown Stock State (Proposals 013 & 021)**
   - **Location:** `013_order_cancellation.sql` and `021_online_payments_foundation.sql`: `apply_order_cancellation` executes `coalesce(stock_quantity, 0) + qty`.
   - **Impact:** Converts `null` stock (which signifies untracked/unknown stock per S1B-2) into a concrete integer count upon cancellation, violating inventory domain rules.
   - **Status in S1B-3:** Fixture preserves `null` stock as unknown.
   - **Remediation Required:** Update SQL in Proposal 029 to restore stock only when `stock_quantity IS NOT NULL`.

4. **[DEFECT-SQL-MED-04] Store Lifecycle Ignored in Order RPCs (Proposals 013, 014, 018)**
   - **Location:** SQL proposals check only active membership, not store status (`suspended`, `pending_approval`, `draft`).
   - **Impact:** Suspended or unapproved stores could invoke mutation RPCs directly.
   - **Status in S1B-3:** Fixture blocks unapproved stores entirely and restricts suspended stores to fulfilling in-progress orders (blocking cancellations and new listings).
   - **Remediation Required:** Add store status checks in Proposal 029.

---

### Low Severity Defects & UI Polish Opportunities

1. **[DEFECT-LOW-01] Error Code Format Inconsistency in SQL**
   - **Description:** Proposals 011–018 raise `22023` exceptions with plaintext error messages (e.g. `'ORDER_NOT_FOUND'`), whereas Proposal 020 uses `55000` with structured `MYOON_BUSINESS:<CODE>`.
   - **Remediation:** Standardize all business rule exceptions to `55000` with `MYOON_BUSINESS:` prefixes in Proposal 029.

2. **[DEFECT-LOW-02] Direct Page Number Jumping Unavailable in Keyset Pagination**
   - **Description:** Order queue utilizes keyset pagination on `(placed_at, id)` with an opaque cursor. Users can paginate forwards and backwards via "Show more", but cannot jump directly to an arbitrary page number (e.g. Page 7).
   - **Assessment:** Acceptable by design for high-throughput transactional order queues; keyset pagination guarantees stability against concurrent inserts.

---

## 3. Exact Verification Commands & Outcomes

### Suite 1: Full Seller Portal & Contracts Verification (`verify:seller`)

```bash
npm run verify:seller
```

- **Execution Details:**
  - **Environment:** Windows PowerShell, Node.js v20+, Vite 5.x
  - **Exit Code:** `0` (Clean Exit)
  - **Contract Tests:**
    - Test Runner: Vitest
    - Result: **77 passed out of 77 tests** (7 files)
    - Test files: `ids.test.ts`, `stores.test.ts`, `products.test.ts`, `inventory.test.ts`, `orders.test.ts`, `seller-orders.test.ts`, `catalog.test.ts`
  - **TypeScript Checks:**
    - Packages: `@myoon/contracts` (`tsc --noEmit`), `@myoon/seller-portal` (`tsc -b --noEmit`)
    - Result: **0 errors**
  - **ESLint:**
    - Flags: `eslint . --max-warnings 0`
    - Result: **0 errors, 0 warnings**
  - **Portal Unit & Component Tests:**
    - Test Runner: Vitest
    - Result: **193 passed out of 193 tests** (14 files)
    - Coverage: Order repository, order queue, order details, handover panel, cancel dialog, action rules, query invalidation, store/account switching cache resets.
  - **Production Build:**
    - Command: `vite build`
    - Output:
      - `dist/index.html`: 0.77 kB
      - `dist/assets/index.js`: 337.66 kB (gzip: 102.37 kB)
      - `dist/assets/OrderListPage.js`: 7.48 kB (gzip: 2.89 kB) — *Lazy route chunk*
      - `dist/assets/OrderDetailPage.js`: 14.69 kB (gzip: 5.11 kB) — *Lazy route chunk*
      - `dist/assets/fixtures.js`: 62.29 kB (gzip: 17.65 kB)
  - **Production Bundle Scanner:**
    - Command: `scan:bundle`
    - Scanned: 41 files against 8 security and privacy rules
    - Result: **0 leaks, 0 exposed credentials, 0 customer contact fields**

---

### Suite 2: Playwright End-to-End & Accessibility Tests

```bash
npm run test:e2e --workspace @myoon/seller-portal
```

- **Execution Details:**
  - **Browser:** Chromium / MS Edge
  - **Workers:** 3 parallel workers
  - **Viewports Tested:**
    - Mobile: 360 × 640 px
    - Tablet: 768 × 1024 px
    - Desktop: 1280 × 800 px
  - **Result:** **162 passed out of 162 tests** (Total duration: 45.4s)
  - **Test Breakdown:**
    - S1A App Foundation & Navigation: 18 tests (6 × 3 viewports)
    - S1B-1 Product Management: 45 tests (15 × 3 viewports)
    - S1B-2 Inventory & Pricing: 36 tests (12 × 3 viewports)
    - S1B-3 Orders Management: 63 tests (21 × 3 viewports)
    - Automated Accessibility (Axe-core): 45 test runs (15 audits × 3 viewports) covering Order Queue, Order Detail, Handover Dialog, Cancellation Review, and Cancel Modal.
    - Violations: **0 WCAG 2.1 Level A/AA violations**.

---

## 4. Missing Tests & Testing Opportunities

While test coverage is comprehensive across unit, integration, and E2E suites, the following non-blocking test scenarios should be scheduled for future phases:

1. **Real-time Event Streaming Simulation:**
   - Test UI reactivity when orders change via background Supabase Realtime / WebSocket events while the seller is actively viewing the queue or details screen.
2. **High-Latency Network Mutation Stress:**
   - Test user interaction under extreme network jitter (e.g. 3000ms delay) to verify UI loading spinners, button disabling, and double-click prevention.
3. **Large Keyset Volume Stress Testing:**
   - Synthetic benchmark of keyset pagination with >10,000 orders in memory to verify DOM virtual rendering performance.
4. **Manual Screen-Reader Verification:**
   - Automated axe-core audits passed 100%, but physical screen-reader verification (NVDA / VoiceOver) for dynamic live announcements (e.g. handover countdown status) should be completed prior to customer app launch.

---

## 5. UI Fixture Implementations vs. Existing SQL Proposals

| Feature / Behavior | Existing SQL Proposals (`011`–`021`) | S1B-3 UI & Synthetic Fixture Implementation | Architectural Assessment |
|---|---|---|---|
| **Orders Queue Query** | No dedicated seller RPC exists. Direct `orders` table access would leak customer PII. | Implements proposed `seller_orders_list` contract with keyset pagination, status filters, and zero PII. | Correct approach; preserves data privacy. |
| **Order Details Query** | `order_details` (Proposal 012) returns customer name, mobile phone, and street address. | Implements proposed `seller_order_details` contract; strips PII; provides `availableActions`. | Essential privacy guardrail. |
| **Online Paid Handover** | `confirm_handover` (018) hard-rejects non-COD payments (`PAYMENT_STATE_INVALID`). | Allows handover confirmation for collected online payments. | Fixture has the correct business logic; SQL has a bug. |
| **Cancellation Roles** | Any staff member can cancel or review (`013`). | Restricts cancel and review to Owner and Manager (`42501` for staff). | Follows S0 security matrix. |
| **Duplicate Escalation** | `013` allows repeated escalation, appending duplicate events. | Rejects with `REQUEST_ALREADY_ESCALATED`. | Prevents database bloat and event pollution. |
| **Unknown Stock Restoration** | Coalesces `null` to 0, converting unknown stock to tracked stock. | Restores quantity only if stock is explicitly tracked. | Adheres to S1B-2 inventory invariants. |
| **Store Lifecycle** | No checks on store status. | Blocks unapproved stores; limits suspended stores to in-progress fulfillments. | Prevents rogue seller operations. |
| **Foreign Order Queries** | SQL mutations raise 42501 for foreign orders vs 22023 for non-existent orders. | Returns identical 404 Not Found for both. | Prevents order enumeration attacks. |

---

## 6. Backend Blockers Requiring Additive Proposal 029

Before Stage S1B-3 can be deployed to hosted Supabase, the following additive PostgreSQL migration (Proposal 029) must be authored and reviewed:

1. **`seller_orders_list` RPC:**
   - Parameters: `p_store_id uuid`, `p_status order_status default null`, `p_payment text default null`, `p_search text default null`, `p_sort text default 'newest'`, `p_cursor jsonb default null`, `p_limit int default 20`.
   - Security: Must enforce `is_store_staff(p_store_id)`.
   - Behavior: Keyset pagination on `(placed_at, id)`. Returns aggregated status counts and sanitized order summaries (no customer name, mobile, or street address).
2. **`seller_order_details` RPC:**
   - Parameters: `p_order_id uuid`.
   - Security: Must enforce caller's active store membership. Foreign order IDs must return generic `ORDER_NOT_FOUND` (404), not permission denied (42501).
   - Behavior: Returns order header, item breakdowns (size, color, HSN, price, tax), payment status, status history, active cancellation request, handover state, and computed `availableActions`. Omit all customer contact PII; return delivery city and postal code only.
3. **Handover Fix (`018_verified_boutique_handover.sql` Patch):**
   - Update `confirm_handover` to accept online orders where `payment_status IN ('collected', 'reconciled')` in addition to pending COD orders.
4. **Cancellation Security & Data Integrity Patch (`013_order_cancellation.sql`):**
   - Add role check: require `store_memberships.role IN ('owner', 'manager')` for `order_cancel_by_seller` and `order_cancellation_review`.
   - Add check in `review_cancellation_request`: reject if request status is already `'escalated'` with code `REQUEST_ALREADY_ESCALATED`.
   - Add check in `apply_order_cancellation`: restore stock only where `stock_quantity IS NOT NULL`.
5. **Database RLS Policy Adjustment:**
   - Revoke direct `SELECT` on table `orders` for general store staff to prevent bypassing sanitized RPCs.

---

## 7. Final Recommendation & Sign-Off

### Recommendation: **APPROVE (Stage S1B-3 Frontend & Contracts)**

- The Seller Portal Stage S1B-3 frontend and `@myoon/contracts` packages are **approved for owner acceptance**.
- The implementation strictly satisfies all functional requirements, security boundaries, customer privacy constraints, and responsive design goals.
- All 193 portal tests and 162 Playwright E2E tests pass with zero regressions and zero accessibility violations.
- Production deployment to Supabase remains on **HOLD** pending authoring and deployment of backend Proposal 029 as documented above.

**Audit Completed By:** Independent Quality & Security Audit (Codex Reviewer Persona)  
**Deliverable File:** `C:\Users\Tharun\MYOON\MYOON_SELLER_S1B3_INDEPENDENT_REVIEW.md`
