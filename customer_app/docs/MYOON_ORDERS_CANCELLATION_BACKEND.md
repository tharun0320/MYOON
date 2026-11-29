# MYOON — Sprint B Step 5 Order Cancellation Backend

10 November 2026. **PASS for the tested local database contract.**
Hosted Supabase deployment and Flutter live-wiring remain NOT authorized. Place Order remains disabled.

## Executive Summary

Stage 3 Step 5 implements secure customer order cancellation, packing-stage cancellation review, and exactly-once stock restoration in PostgreSQL 17, fully matching the approved MYOON Flutter Orders UI/UX and domain business rules.

All checks passed locally in a disposable Docker PostgreSQL 17 container:
- **30 PASS notices** for Proposal 013 unit test suite (`order_cancellation_local_only.sql`).
- **2 PASS notices** for transactional drop, rollback, and re-application recovery (`order_cancellation_rollback_local_only.sql`).
- **30 PASS notices** re-verified on the recovered schema.
- **518 PASS notices** across prior regression suites (Orders Foundation: 32, Cart: 82, Address: 105, Quotes: 299).
- **Genuine Concurrency Race 1 Verified**: Two simultaneous customer cancellation requests on the same order executed in overlapping PostgreSQL sessions. Verified via `pg_stat_activity` with `pg_blocking_pids`: Worker 2 blocked on Worker 1's row lock; Worker 1 cancelled with `stock_restored = true`; Worker 2 safely unblocked and returned idempotent `ALREADY_CANCELLED` with `stock_restored = false`. Exactly 1 cancellation event and exactly-once stock restoration confirmed in the database.
- **Genuine Concurrency Race 2 Verified**: Simultaneous customer cancellation and seller status advancement to packing in overlapping PostgreSQL sessions. Verified via `pg_stat_activity` with `pg_blocking_pids`: Worker 4 blocked on Worker 3's row lock; Worker 3 cancelled the order; Worker 4 unblocked, detected `order_status = 'cancelled'`, and safely aborted status advancement.
- **133 Flutter Orders tests** passed; `flutter analyze lib test` reported **0 issues**.
- **AI System checks** passed: 20 skills, 40 frontmatters, and 565 existing local links verified.

---

## 1. Proposal & Artifacts

- **Proposal file**: `supabase/proposals/013_order_cancellation.sql`
  *(Local development proposal; NOT deployed to hosted Supabase)*
- **Unit test suite**: `supabase/tests/order_cancellation_local_only.sql`
- **Rollback & recovery test**: `supabase/tests/order_cancellation_rollback_local_only.sql`
- **Automated test runner**: `supabase/tests/order_cancellation_run_local_only.ps1`
- **Test execution logs**: `artifacts/orders_cancellation/`

Baseline migration hashes (001–009) and proposals 010 (Quotes), 011 (Orders Foundation), 011b (Atomic COD Order Creation), and 012 (Order History & Details) remain unchanged and fully functional.

---

## 2. Cancellation Lifecycle & Rules

```
                      +-------------------+
                      |      Placed       | ---> Customer cancels immediately (Stock restored)
                      +-------------------+
                                |
                                v
                      +-------------------+
                      |     Confirmed     | ---> Customer cancels immediately (Stock restored)
                      +-------------------+
                                |
                                v
                      +-------------------+
                      |      Packing      | ---> Customer submits cancellation request
                      +-------------------+        |
                                |                  +---> Seller/Admin Review
                                |                          |-- Approve: Cancelled (Stock restored)
                                |                          |-- Reject: Active in Packing
                                |                          +-- Escalate: Admin decision
                                v
                      +-------------------+
                      | Ready for Deliv.  | ---> Customer cancellation REJECTED
                      +-------------------+
                                |
                                v
                      +-------------------+
                      | Out for Delivery  | ---> Customer cancellation REJECTED
                      +-------------------+
                                |
                                v
                      +-------------------+
                      |     Delivered     | ---> Customer cancellation REJECTED
                      +-------------------+
```

### 2.1 Stage-by-Stage Behavior

1. **`placed` and `confirmed`**:
   - Customer can cancel immediately.
   - Order status transitions to `cancelled`.
   - Cancellation metadata (`cancellation_reason`, `cancellation_actor = 'customer'`, `cancelled_at`) is stamped.
   - Pending COD payment (`order_payments`) is transitioned to `voided`.
   - Inventory for variant and variantless items is restored exactly once.
   - Cancellation audit event is appended to `order_status_events`.

2. **`packing`**:
   - Immediate cancellation is restricted because packing operations are already underway.
   - Customer submits a cancellation request with reason (`order_cancellation_requests`).
   - Order remains active in `packing` stage.
   - Audit event `cancellation_requested` is appended to `order_status_events`.
   - Boutique staff (or MYOON Admin) reviews the request:
     - **`approve`**: Order transitions to `cancelled`, COD payment voided, stock restored exactly once.
     - **`reject`**: Request marked `rejected`; order remains active in `packing`; stock is NOT restored.
     - **`escalate`**: Request marked `escalated` for MYOON Admin intervention.

3. **`ready_for_delivery` and `out_for_delivery`**:
   - Customer cancellation is rejected with `CANNOT_CANCEL_IN_CURRENT_STAGE` (`40001`).
   - Order is committed to transit / delivery assignment.

4. **`delivered`**:
   - Terminal stage. Cancellation is permanently unavailable.

5. **`cancelled` (Idempotency)**:
   - Subsequent customer or seller cancellation calls return `ALREADY_CANCELLED`.
   - Database guards prevent duplicate stock restoration or duplicate event insertion.

6. **Collected COD Payments**:
   - Orders with `payment_status = 'collected'` refuse cancellation to prevent financial discrepancies.

---

## 3. Database Architecture & Contracts

### 3.1 Public RPCs (Security Invoker)

All public endpoints are `SECURITY INVOKER` functions granted strictly to `authenticated` (`PUBLIC` and `anon` revoked):

1. `public.order_cancel(p_order_id uuid, p_reason text) RETURNS jsonb`
   - High-level customer entrypoint.
   - Validates reason (3 to 500 characters).
   - If order is in `placed` or `confirmed`: immediately cancels order, voids COD payment, restores stock.
   - If order is in `packing`: automatically routes to create a review request.
   - If order is already `cancelled`: returns idempotent `ALREADY_CANCELLED`.
   - Rejects unauthenticated callers (`42501`) and unauthorized access to other users' orders (`42501`).

2. `public.order_cancel_request(p_order_id uuid, p_reason text) RETURNS jsonb`
   - Explicit customer entrypoint to request cancellation during `packing`.
   - Submits `order_cancellation_requests` entry and appends `cancellation_requested` event.

3. `public.order_cancellation_review(p_request_id uuid, p_action text, p_review_notes text DEFAULT NULL) RETURNS jsonb`
   - Seller / Admin entrypoint to review packing cancellation requests.
   - `p_action` must be one of `'approve'`, `'reject'`, or `'escalate'`.
   - Enforces boutique staff authorization (`orders_private.is_store_staff`) or platform admin (`orders_private.is_admin`).
   - On `'approve'`, triggers atomic order cancellation and stock restoration.

4. `public.order_cancel_by_seller(p_order_id uuid, p_reason text) RETURNS jsonb`
   - Seller entrypoint to cancel an order for operational reasons (e.g., inventory defect).
   - Permitted only during `placed`, `confirmed`, or `packing`.

### 3.2 Private Engine (`orders_private.apply_order_cancellation`)

Internal engine running with `SECURITY DEFINER`:
1. Acquires row lock: `SELECT * INTO v_ord FROM public.orders WHERE id = p_order_id FOR UPDATE;`
2. Idempotency guard: `IF v_ord.stock_restored THEN ... RETURN;`
3. Checks payment status: Voids pending COD payments; rejects if payment already `collected`.
4. Exactly-once stock restoration:
   - For variant items: restores `offer_variant_stock.stock_quantity` and `product_offers.stock_quantity`.
   - For variantless items: restores `product_offers.stock_quantity`.
5. Revokes any active delivery partner assignments (`assignment_status = 'cancelled'`).
6. Updates order row:
   ```sql
   UPDATE public.orders
   SET order_status = 'cancelled',
       cancellation_reason = p_reason,
       cancellation_actor = p_actor_role,
       cancelled_at = now(),
       stock_restored = true,
       updated_at = now()
   WHERE id = p_order_id;
   ```
7. Appends event to `order_status_events` with actor role, from_status, and to_status (`cancelled`).

---

## 4. Concurrency & Integrity Verification

### 4.1 Race 1: Two Concurrent Cancellation Requests
- **Worker 1**: Customer cancellation on order `c1111111-...`. Acquires exclusive row lock and sleeps for 3 seconds.
- **Worker 2**: Concurrent customer cancellation on the identical order.
- **Observed Behavior**:
  - `pg_stat_activity` verified Worker 2 was in state `wait_event_type = 'Lock'` with `pg_blocking_pids` containing Worker 1's PID.
  - Worker 1 committed: returned `{"status": "CANCELLED", "stock_restored": true}`.
  - Worker 2 unblocked: returned `{"status": "ALREADY_CANCELLED", "stock_restored": false}`.
  - Final assertion: exactly 1 cancellation audit event and single stock increment.

### 4.2 Race 2: Cancellation vs. Status Advancement
- **Worker 3**: Customer cancellation on order `c2222222-...`. Acquires row lock and sleeps for 3 seconds.
- **Worker 4**: Seller transaction attempting to advance order from `placed` to `packing` (`SELECT ... FOR UPDATE`).
- **Observed Behavior**:
  - Worker 4 blocked on Worker 3's row lock in `pg_stat_activity`.
  - Worker 3 completed cancellation.
  - Worker 4 unblocked, evaluated status as `'cancelled'`, and cleanly aborted status advancement returning `'ABORTED_ADVANCEMENT_STATUS_cancelled'`.

---

## 5. Security & Permission Audits

1. **Anonymous / PUBLIC Invocation**:
   - `anon` and `PUBLIC` access revoked from all cancellation functions. Unauthenticated calls raise SQLSTATE `42501`.
2. **Customer Isolation**:
   - Customers cannot cancel or request cancellation for orders owned by other users (`user_id <> auth.uid()`). Raises `42501`.
3. **Store Staff Isolation**:
   - Staff of Boutique B cannot review cancellation requests for Boutique A. Enforced via `orders_private.is_store_staff(order.store_id)`.
4. **Table-Level DML Isolation**:
   - Direct `UPDATE` and `SELECT ... FOR UPDATE` on `public.orders` remains revoked from `authenticated`. All mutations must occur through audited `SECURITY DEFINER` procedures.

---

## 6. Current Boundaries & Next Sprint Step

- **Current State**: Local PostgreSQL 17 cancellation foundation is complete, verified, and passes all regressions.
- **Hosted Supabase**: No tables, RPCs, or migrations have been pushed to hosted Supabase.
- **Flutter App**: The Flutter UI continues to use preview contracts. Real order placement and live cancellation remain disconnected.
- **Next Step**: **Stage 3 Sprint B Step 6 — Seller Fulfillment & Status Advancement Backend** (seller order status transitions: `confirmed`, `packing`, `ready_for_delivery`, `out_for_delivery`, `delivered`, delivery assignment coordination).
