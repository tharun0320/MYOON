# MYOON Seller Portal — Stage S1B-3: Seller Orders Report

**Stage:** S1B-3 (Seller Orders Management) · **Date:** 2026-11-12 · **Status:** Complete, waiting for owner review
**Design summary:** [MYOON_SELLER_S1B3_ORDERS_DESIGN.md](MYOON_SELLER_S1B3_ORDERS_DESIGN.md), which records the contract ambiguities and how each was resolved against the SQL.

Everything runs on synthetic fixtures:
- No Supabase connection or deployment, and no SQL changes. Proposals 011–023 were read only.
- `customer_app`, `admin_panel` and the recovery copy are untouched.
- Cashfree is not activated.
- Nothing is committed or pushed.

## 1. Deliverables

| # | Deliverable | Where |
|---|---|---|
| 1 | Seller order queue `/s/:storeId/orders` | `seller_portal/src/features/orders/presentation/OrderListPage.tsx` |
| 2 | Order detail `/s/:storeId/orders/:orderId` | `OrderDetailPage.tsx` |
| 3 | Fulfilment actions (confirm, start packing, mark ready) | `OrderDetailPage.tsx` (Next step), `OrderActionDialog.tsx` |
| 4 | Cancellation (seller cancel, request review) and handover | `OrderDetailPage.tsx` (Cancellation request panel), `HandoverPanel.tsx` |
| 5 | Typed order contracts | `packages/contracts/src/domain/seller-orders.ts`, `rpc/seller-orders.ts` |
| 6 | Synthetic fixture repositories | `seller_portal/src/fixtures/orders.ts`, `orders-seed.ts` |
| 7 | Test and build results | Section 5 |
| 8 | Responsive screenshots | `docs/screenshots/s1b3/` (36) |
| 9 | Outstanding backend requirements | Section 6 |
| 10 | This report | — |

## 2. What the seller can do

- **Queue.**
  - Status tabs with server counts (All, New, Confirmed, Packing, Ready for pickup, Out for delivery, Delivered, Cancelled).
  - Search by order reference, a payment filter (cash on delivery / paid online) and a newest/oldest sort.
  - Each order shows its reference, placed time, status, a "Cancel requested" flag, payment method and state, item count and total in paise.
  - Keyset paging on `(placed_at, id)` with an opaque cursor and "Show more orders".
  - A table at 1024 px and wider, cards below that. Loading, empty, filtered-empty and error states.
- **Detail.**
  - Items with size, colour, HSN, quantity, unit price and line total.
  - Totals exactly as the server gives them: subtotal, delivery fee, total payable, and the GST included (CGST/SGST or IGST).
  - Payment method, status, amount and collection time.
  - Delivery area only (city and postal code). No recipient name, phone or address appears, and the page says so.
  - The full status history, and the cancellation outcome where there is one.
- **Actions.** The server returns the list of actions available to the caller (`availableActions`), and the screen shows only those.
  - Confirm, start packing, and mark ready, each with an optional note of up to 500 characters.
  - Cancel order, with a required reason of 3 to 500 characters. The dialog explains what happens to the payment and the stock.
  - Review a customer's cancellation request: approve (cancels the order), reject (keeps it and unblocks packing) or escalate. Escalate is offered only while the request is pending.
  - Acknowledge handover, after which the screen waits for the rider to confirm within 5 minutes.
- **Seller-initiated "request cancellation".** No such RPC exists in the SQL. The seller cancels directly with `order_cancel_by_seller`, and requests come only from customers (design A1).

## 3. Safety and idempotency

| Requirement | How it is met |
|---|---|
| Request ids where the contract requires them | Only `order_acknowledge_handover` takes `p_request_id`. The handover panel keeps one id for an identical retry and switches to a new one after any definitive answer. The other RPCs have no request id in the SQL, and the portal does not invent one (A2). |
| Identical retries | A repeated advance returns `ALREADY_IN_TARGET_STATUS` with no event. A repeated cancel returns `ALREADY_CANCELLED` with the original reason. A repeated handover returns the same handover. |
| Conflicting payloads | Handover with the same id but a different order → `HANDOVER_REQUEST_REUSED`. A second review → `REQUEST_ALREADY_DECIDED`. A second escalation → `REQUEST_ALREADY_ESCALATED`. An advance with a different note after the step is done is reported as "already … your note was not saved". |
| No duplicate status events | Tested for concurrent confirms (3 calls give 1 event), repeats, cancel replays and re-escalation. |
| Concurrent actions | Fixture mutations are atomic after the simulated latency, like the SQL row lock. Pack racing cancel gives exactly one cancelled event, and stock is restored at most once. |
| Accurate errors | `orderErrorFromPostgrest` maps 55000 + `MYOON_BUSINESS:<CODE>` to typed `business_rule` errors. The UI has a message for every code. |
| Re-read after conflicts | Every mutation re-reads orders, the dashboard, inventory and products when it settles, whether it succeeded or was refused. |
| No optimistic status | Status is never written to the cache. The screen shows only statuses the server returned. This is tested with a stale confirm after a colleague cancelled. |

## 4. Authorization (presentation hints only; fixture simulates the server)

| Caller | Queue and detail | Advance and handover | Cancel and review |
|---|---|---|---|
| Owner | ✓ | ✓ | ✓ |
| Manager (Kora Threads) | ✓ | ✓ | ✓ |
| Staff | ✓ | ✓ | refused (42501) |
| Suspended store (Mira Handloom) | ✓ | ✓ (finish orders in progress) | refused |
| Store awaiting approval (Sutra Lane) | refused | refused | refused |
| Foreign store or order | not found | not found | not found |
| Account with no store | not found | not found | not found |

Real backend authorization remains undeployed.

## 5. Verification

| Check | Result |
|---|---|
| `npm run verify:seller` | Exit 0 |
| Contracts typecheck + tests | **77/77** (63 before; +14 order contract tests) |
| Portal typecheck, ESLint (0 warnings), Vitest | **193/193** (143 before; +33 fixture order rules, +17 order screens) |
| Vite production fixture build | Main chunk 337.66 kB (102.37 kB gzip). New lazy chunks: order list 7.48 kB, order detail 14.69 kB. The fixtures chunk grew to 62.29 kB. |
| Bundle scan | 41 files, 0 findings |
| Playwright at 360/768/1280: S1A navigation, S1B-1 products, accessibility, S1B-2 inventory and review fixes, S1B-3 orders | **138/138** (46 tests × 3) |
| Accessibility (axe, WCAG 2.1 A/AA) | Included above. New audits cover the queue, request review, cancel dialog, handover waiting state and a cancelled order. |
| Screenshot specs | S1B-3: 36 files in `docs/screenshots/s1b3`. S1A: 34 files regenerated (see 7.1). |
| `npm audit` | Unchanged: 10 moderate (ESLint toolchain), 0 high or critical. |

During development, failures were all test-selector issues: duplicate text, a substring button-name match, and signing in a second persona without signing out first. They were fixed in the tests, and the final runs are clean.

## 6. Outstanding backend requirements

1. **Write Proposal 029.**
   - `seller_orders_list(p_store_id, p_status, p_payment, p_search, p_sort, p_cursor, p_limit)`, keyset on `(placed_at, id)` with status counts.
   - `seller_order_details(p_order_id)` returning no recipient contact data, the cancellation request id and reason, assignment and handover state, and `availableActions`.
   - Then remove the staff branch from the Orders `SELECT` policies (S0 T9). `order_details` (012) gives any staff member the recipient's name, phone and address.
2. **Role check:** `order_cancel_by_seller` and `order_cancellation_review` accept any active staff member. Add the S0 `orders.cancel_and_review` check (owner and manager only).
3. **Store status:** refuse cancel and review for suspended stores, and give draft and pending stores no order access.
4. **Foreign orders:** mutations raise 42501 for a foreign order but 22023 for an unknown one. Return one not-found response for both.
5. **Machine-readable codes:** add `MYOON_BUSINESS:` details for `REQUEST_ALREADY_DECIDED`, `CANCELLATION_NOT_ALLOWED`, `PAYMENT_ALREADY_COLLECTED`, `REASON_TOO_SHORT` and `HANDOVER_REQUEST_REUSED`. These currently raise 22023 with a message only.
6. **Re-escalation:** `review_cancellation_request` accepts escalating an escalated request and writes a duplicate event. Refuse it with `REQUEST_ALREADY_ESCALATED`.
7. **Request ids:** consider `p_request_id` for cancel and review, so a retry can be told apart from a conflicting second intent. Advance is already naturally idempotent.
8. **Unknown stock:** `apply_order_cancellation` does `coalesce(stock, 0) + qty`, which turns "not entered" stock into a number. That conflicts with the S1B-2 rule; the fixture leaves unknown stock unknown.
9. **Online-paid handovers:** `confirm_handover` (018) accepts only cash on delivery with `pending_collection`, so online-paid orders can never be picked up (`PAYMENT_STATE_INVALID`). This must be fixed before online payments go live.
10. **Hosting:** `orders_stage3_v1` stays on hold until hosted PostgREST is 16.x (S0 report).
11. **Not in this stage:** new-order notifications or polling, and admin escalation handling.

## 7. Changes

### 7.1 Changes to earlier stages (intentional)

- **Seed data:** `fixtures/data.ts` no longer has the old `FIXTURE_ORDERS` list. Orders live in `orders-seed.ts`: 26 synthetic orders, 22 of them at Indigo Loom.
- **Dashboard:** it reads the same order store, so order actions show up there. Its order references now link to the detail page. Its note now says "Customer contact details are not shown to sellers".
- **S1A tests:**
  - `app.test.tsx`: the dashboard's waiting count went from 6 to 11 because of the larger seed.
  - The orders-placeholder test now checks the real page's "written but not deployed" notice.
  - `fixtures.test.ts`: the personal-data check now scans the order seed and all order records.
- **Removed:** the orders placeholder in `features/placeholders.tsx`.
- **Cache refresh:** `FixtureBanner` now refreshes `orders` when the data state changes.
- **S1A screenshots:** regenerated. The file `04-orders-placeholder` keeps its S1A name but now shows the real orders page.

### 7.2 New and changed files

- **Contracts:**
  - `domain/ids.ts` (order item, event, cancellation request, assignment and handover ids)
  - `domain/seller-orders.ts` (new)
  - `rpc/seller-orders.ts` (new)
  - `rpc/catalog.ts` (`seller_order_details` added as proposed; `order_details` notes it exposes contact data)
  - `index.ts`, `README.md`
  - `test/seller-orders.test.ts` (new)
- **Portal:**
  - `features/orders/domain/order-repository.ts`
  - `features/orders/order-queries.ts`
  - In `features/orders/presentation/`: `OrderListPage.tsx`, `OrderDetailPage.tsx`, `HandoverPanel.tsx`, `OrderActionDialog.tsx`, `OrdersFixtureNote.tsx`, `order-labels.ts` and `orders.test.tsx`
  - In `fixtures/`: `orders.ts`, `orders-seed.ts` and `orders.test.ts`
  - Wiring: `fixtures/index.ts` (order backend, `orderActors` for simulated customer, rider and dispatch steps, dashboard), `app/repositories.ts`, `app/not-configured-repositories.ts`, `app/routes.tsx`, `app/lazy-routes.tsx`
  - `shared/lib/query-keys.ts`, `shared/styles/orders.css`, `main.tsx`
- **End-to-end:** `e2e/orders.spec.ts` (new), `e2e/screenshots-orders.spec.ts` (new), `e2e/a11y.spec.ts` (order audits added).

## 8. Remaining risks

- **Fixture state:** it lives in memory and resets on reload, so browser tests navigate in-app after the first page load.
- **Handover expiry:** shown from the last read. The page does not count down live.
- **Status tabs:** they are toggle buttons with `aria-pressed`, not ARIA tabs, because they filter a list rather than switch panels.
- **Items table:** at 1280 px it collapses into labelled rows, because the detail page's main column is under the table's 640 px container breakpoint.
- **Not yet done:** no manual screen-reader pass.
- **Online payments:** shown as synthetic data only; Cashfree is not active.

**STOP after S1B-3. Waiting for owner review before any further stage.**
