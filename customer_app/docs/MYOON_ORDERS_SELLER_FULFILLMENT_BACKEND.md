# MYOON — Sprint B Step 6 Seller Fulfillment & Status Advancement

10 November 2026. **PASS for the tested local database contract.**
Hosted Supabase deployment and Flutter live-wiring remain NOT authorized. Place Order remains disabled.

## Executive Summary

Stage 3 Step 6 implements secure seller fulfillment and server-validated status advancement in PostgreSQL 17, advancing customer orders through the approved preparation lifecycle:
`placed -> confirmed -> packing -> ready_for_delivery`.

All checks passed locally in a disposable Docker PostgreSQL 17 container:
- **22 PASS notices** for Proposal 014 unit test suite (`seller_fulfillment_local_only.sql`).
- **2 PASS notices** for transactional drop, rollback, and re-application recovery (`seller_fulfillment_rollback_local_only.sql`).
- **22 PASS notices** re-verified on the recovered schema.
- **575 PASS notices** across prior regression suites:
  - Proposal 013 Order Cancellation: 30 PASS notices
  - Proposal 012 Order History & Details: 27 PASS notices
  - Proposal 011 Orders Foundation: 32 PASS notices
  - Migration 008 Cart: 82 PASS notices
  - Migration 009 Customer Addresses: 105 PASS notices
  - Proposal 010 Checkout Quotes: 299 PASS notices
- **Genuine Concurrency Race 1 Verified**: Two simultaneous seller status advancements on the same order (`placed -> confirmed`) executed in overlapping PostgreSQL sessions. Verified via `pg_stat_activity` with `pg_blocking_pids`: Worker 2 blocked on Worker 1's row lock; Worker 1 advanced the order with `SUCCESS`; Worker 2 safely unblocked and returned idempotent `ALREADY_IN_TARGET_STATUS`. Exactly 1 confirmed audit event in the database.
- **Genuine Concurrency Race 2 Verified (Lock Acquisition Order A)**: Seller advances order status (`placed -> confirmed`) while Customer concurrently cancels order. Verified via `pg_stat_activity` with `pg_blocking_pids`: Worker 4 (Customer) blocked on Worker 3's (Seller) row lock; Worker 3 confirmed the order; Worker 4 unblocked and successfully cancelled the confirmed order, restoring inventory and voiding COD payment. Chronological events verified in order.
- **Genuine Concurrency Race 3 Verified (Lock Acquisition Order B)**: Customer cancels order while Seller concurrently advances status (`placed -> confirmed`). Verified via `pg_stat_activity` with `pg_blocking_pids`: Worker 6 (Seller) blocked on Worker 5's (Customer) row lock; Worker 5 cancelled the order; Worker 6 unblocked, detected `order_status = 'cancelled'`, and was cleanly rejected with SQLSTATE `40001` (`Cannot advance cancelled order`).
- **133 Flutter Orders tests** passed; `flutter analyze lib test` reported **0 issues**.
- **AI System checks** passed: 20 skills, 40 frontmatters, and 566 existing local links verified.

---

## 1. Proposal & Artifacts

- **Proposal file**: `supabase/proposals/014_seller_fulfillment.sql`
  *(Local development proposal; NOT deployed to hosted Supabase)*
- **Unit test suite**: `supabase/tests/seller_fulfillment_local_only.sql`
- **Rollback & recovery test**: `supabase/tests/seller_fulfillment_rollback_local_only.sql`
- **Automated test runner**: `supabase/tests/seller_fulfillment_run_local_only.ps1`
- **Test execution logs**: `artifacts/orders_fulfillment/`

Baseline migration hashes (001–009) and proposals 010 (Quotes), 011 (Foundation), 011b (Atomic COD Order Creation), 012 (History & Details), and 013 (Cancellation) remain unchanged and fully functional.

---

## 2. Seller Fulfillment Lifecycle & State Machine

```
                      +-------------------+
                      |      Placed       |
                      +-------------------+
                                |
                                | Seller confirms (order_confirm)
                                v
                      +-------------------+
                      |     Confirmed     |
                      +-------------------+
                                |
                                | Seller starts packing (order_pack)
                                v
                      +-------------------+
                      |      Packing      | <---+ [If customer cancellation requested]
                      +-------------------+     |   - Pending/Escalated: BLOCKS advancement
                                |               |   - Rejected: PERMITS advancement
                                |               +-- - Approved: Moves to Cancelled
                                |
                                | Seller marks ready (order_ready_for_delivery)
                                v
                      +-------------------+
                      | Ready for Deliv.  | ---> Step 7: Ready for dispatch broadcast
                      +-------------------+
```

### 2.1 State Transition Rules

| From Status | Allowed Target Status | Guard Checks | Resulting Audit Event |
| :--- | :--- | :--- | :--- |
| **`placed`** | `confirmed` | Caller must be boutique staff for `order.store_id` | `placed -> confirmed` (actor: `seller`) |
| **`confirmed`** | `packing` | Caller must be boutique staff for `order.store_id` | `confirmed -> packing` (actor: `seller`) |
| **`packing`** | `ready_for_delivery` | Caller must be boutique staff; **NO pending or escalated cancellation requests** | `packing -> ready_for_delivery` (actor: `seller`) |
| **`ready_for_delivery`** | *(Step 7 dispatch)* | N/A (Seller preparation complete) | N/A |
| **Any** | *Skipped Status* (e.g. `placed -> packing`) | Strictly forbidden (Sequence enforced) | **REJECTED `40001`** |
| **Any** | *Backwards Status* (e.g. `packing -> confirmed`) | Strictly forbidden (Append-only progression) | **REJECTED `40001`** |
| **`cancelled`** | Any | Order cancelled; permanently frozen | **REJECTED `40001`** |
| **`delivered`** | Any | Order completed; permanently frozen | **REJECTED `40001`** |

---

## 3. Role Authorization Matrix

| Role | `order_seller_advance_status` | Direct Table `UPDATE` on `orders` | Direct DML on `order_status_events` |
| :--- | :---: | :---: | :---: |
| **Anonymous / `anon`** | REJECTED (`42501`) | REVOKED | REVOKED |
| **Customer (`auth.uid() = order.user_id`)** | REJECTED (`42501`) | REVOKED | REVOKED |
| **Unrelated Customer (`auth.uid() <> order.user_id`)** | REJECTED (`42501`) | REVOKED | REVOKED |
| **Unrelated Boutique Staff (`orders_private.is_store_staff(other_store)`)** | REJECTED (`42501`) | REVOKED | REVOKED |
| **Order Boutique Staff (`orders_private.is_store_staff(order.store_id)`)** | **AUTHORIZED** | REVOKED (must use RPC) | REVOKED (must use RPC) |
| **Platform Admin (`orders_private.is_admin()`)** | **AUTHORIZED** | REVOKED (must use RPC) | REVOKED (must use RPC) |

---

## 4. Seller RPC Contract & Schemas

### 4.1 Primary Public RPC

`public.order_seller_advance_status(p_order_id uuid, p_target_status text, p_notes text DEFAULT NULL) RETURNS jsonb`
- **Security**: `SECURITY INVOKER`, granted strictly to `authenticated`.
- **Identity**: Derived exclusively from `auth.uid()`.
- **Input Parameters**:
  - `p_order_id` (`uuid`, required): Order ID.
  - `p_target_status` (`text`, required): One of `'confirmed'`, `'packing'`, `'ready_for_delivery'`.
  - `p_notes` (`text`, optional): Seller operational notes (max 500 chars).

### 4.2 Convenience RPCs

- `public.order_confirm(p_order_id uuid, p_notes text DEFAULT NULL) RETURNS jsonb`
- `public.order_pack(p_order_id uuid, p_notes text DEFAULT NULL) RETURNS jsonb`
- `public.order_ready_for_delivery(p_order_id uuid, p_notes text DEFAULT NULL) RETURNS jsonb`

### 4.3 Response Payloads

#### Success Response
```json
{
  "status": "SUCCESS",
  "order_id": "f0000001-0000-0000-0000-000000000001",
  "order_reference": "MY-20261110-FUL01",
  "previous_status": "placed",
  "order_status": "confirmed",
  "notes": "Stock verified; order confirmed",
  "updated_at": "2026-11-10T06:21:45.123456Z"
}
```

#### Idempotent Retry Response (No Duplicate Audit Events)
```json
{
  "status": "ALREADY_IN_TARGET_STATUS",
  "order_id": "f0000001-0000-0000-0000-000000000001",
  "order_reference": "MY-20261110-FUL01",
  "previous_status": "confirmed",
  "order_status": "confirmed",
  "message": "Order is already in confirmed status",
  "updated_at": "2026-11-10T06:21:45.123456Z"
}
```

---

## 5. Ready for Delivery Boundary (Step 7 Isolation)

When an order transitions to `ready_for_delivery`:
1. Preparation is complete and the boutique has boxed the goods.
2. **Zero automatic delivery assignments**: No `delivery_assignments` rows are inserted.
3. **No driver contact exposure**: `order_details` returns `"delivery_partner": null`.
4. **No transit advancement**: Order cannot transition to `out_for_delivery`.
5. **No synthetic/fake driver IDs**: Driver broadcast, claim, assignment, and location tracking remain deferred to Sprint B Step 7.

---

## 6. Concurrency & Integrity Verification

### 6.1 Race 1: Concurrent Seller Advancements
- **Scenario**: Two seller sessions concurrently call `order_seller_advance_status(order_id, 'confirmed')`.
- **Observed Behavior**:
  - Worker 2 blocked on Worker 1's row lock in `pg_stat_activity` (`pg_blocking_pids`).
  - Worker 1 committed with `SUCCESS` (`confirmed`).
  - Worker 2 unblocked, detected order was already in target status, returned idempotent `ALREADY_IN_TARGET_STATUS`.
  - Database asserted exactly 1 `confirmed` audit event.

### 6.2 Race 2: Seller Lock First vs Customer Cancel (Lock Order A)
- **Scenario**: Worker 3 (Seller) advances `placed -> confirmed` and holds lock for 3s. Worker 4 (Customer) concurrently attempts cancellation.
- **Observed Behavior**:
  - Worker 4 blocked on Worker 3's row lock in `pg_stat_activity`.
  - Worker 3 committed with `SUCCESS` (`confirmed`).
  - Worker 4 unblocked; since `confirmed` is eligible for immediate customer cancellation, cancellation succeeded with `CANCELLED`.
  - Database asserted chronological sequence: `placed -> confirmed` (seller), followed by `confirmed -> cancelled` (customer).

### 6.3 Race 3: Customer Lock First vs Seller Advancement (Lock Order B)
- **Scenario**: Worker 5 (Customer) cancels `placed` order and holds lock for 3s. Worker 6 (Seller) concurrently attempts `order_seller_advance_status(order_id, 'confirmed')`.
- **Observed Behavior**:
  - Worker 6 blocked on Worker 5's row lock in `pg_stat_activity`.
  - Worker 5 committed with `CANCELLED`.
  - Worker 6 unblocked, evaluated order status as `'cancelled'`, and was cleanly rejected with `40001` (`Cannot advance cancelled order`).
  - Status remained `'cancelled'`.

---

## 7. Cancellation Request Interactions

- **Pending Packing Cancellation**: Order `f0000001-0000-0000-0000-000000000006` in `packing` with a pending request rejected advancement to `ready_for_delivery` with `40001`.
- **Escalated Packing Cancellation**: Order `f0000001-0000-0000-0000-000000000007` in `packing` with an escalated request rejected advancement to `ready_for_delivery` with `40001`.
- **Rejected Packing Cancellation**: Order `f0000001-0000-0000-0000-000000000008` in `packing` whose request was rejected by boutique staff advanced smoothly to `ready_for_delivery` with `SUCCESS`.
- **Approved Packing Cancellation**: Order `f0000001-0000-0000-0000-000000000009` in `packing` whose request was approved transitioned to `cancelled`; subsequent seller advancement was rejected with `40001`.

---

## 8. Immutability & Financial Invariance

During all seller fulfillment transitions:
- Order total payable (`total_payable_paise`), delivery fees (`delivery_fee_paise`), and taxes (`tax_paise`, `cgst_paise`, `sgst_paise`, `igst_paise`) remain unchanged.
- Recipient name, mobile, address, and boutique snapshots remain unchanged.
- Order items, quantities, and line totals remain unchanged.
- Order payment status in `order_payments` remains `pending_collection`.
- Inventory in `product_offers` and `offer_variant_stock` remains completely untouched during normal preparation.

---

## 9. Current Boundaries & Next Sprint Step

- **Current State**: Local PostgreSQL 17 seller fulfillment foundation is complete, verified, and passes all regressions.
- **Hosted Supabase**: No tables, RPCs, or migrations have been pushed to hosted Supabase.
- **Flutter App**: The Flutter UI continues to use preview contracts. Real order placement and live status changes remain disconnected.
- **Next Step**: **Stage 3 Sprint B Step 7 — Delivery Partner Broadcast, Claiming & Reassignment Backend** (dispatch broadcast, atomic partner claims, mutual partner-order uniqueness, and active delivery contact visibility).
