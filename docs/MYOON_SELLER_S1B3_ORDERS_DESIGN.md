# MYOON Seller Portal — Stage S1B-3 Orders: Design Summary

**Date:** 2026-11-12 · **Status:** Design for the S1B-3 fixture build. No SQL is changed or deployed.

Sources read: S0 report §7.6, §8.1–8.3, T6 and T9; local proposals 011 (both), 012, 013, 014, 018, 020 (latest `seller_advance_order_status`) and 021 (latest `apply_order_cancellation`, payment methods and statuses); `packages/contracts/src/domain/orders.ts` (S1A).

## 1. What the seller portal calls

| Purpose | RPC | Stage | Source |
|---|---|---|---|
| Order queue | `seller_orders_list(p_store_id, p_status, p_payment, p_search, p_sort, p_cursor, p_limit)` | **proposed** (no SQL) | S0 §7.6, Proposal 029 |
| Order detail | `seller_order_details(p_order_id)` | **proposed** (no SQL) | S0 §7.6, Proposal 029 |
| Confirm / pack / ready | `order_confirm`, `order_pack`, `order_ready_for_delivery` (`p_order_id`, `p_notes`) | local proposal, on hold | 014, redefined in 020 |
| Seller cancellation | `order_cancel_by_seller(p_order_id, p_reason)` | local proposal, on hold | 013, core in 021 |
| Review a customer request | `order_cancellation_review(p_request_id, p_decision, p_review_notes)` | local proposal, on hold | 013 |
| Acknowledge handover | `order_acknowledge_handover(p_order_id, p_assignment_id, p_request_id)` | local proposal, on hold | 018 |

No order function is hosted. The existing `order_details` (012) is **not** used, because it returns the recipient's name, mobile number and street address to any staff member (S0 §8.3, T9).

## 2. States, transitions and results (exact SQL)

- **Order statuses:** `placed, confirmed, packing, ready_for_delivery, out_for_delivery, delivered, cancelled`.
- **Event statuses:** the order statuses plus `cancellation_requested`.
- **Seller advance:** strictly `placed→confirmed→packing→ready_for_delivery`.
  - Results: `SUCCESS` and `ALREADY_IN_TARGET_STATUS`. A repeat writes no event.
  - Errors are 55000 with detail `MYOON_BUSINESS:INVALID_TRANSITION | ORDER_CANCELLED | ORDER_DELIVERED | CANCELLATION_PENDING`.
  - An open (pending or escalated) cancellation request blocks advancing.
- **Seller cancellation:** allowed in `placed, confirmed, packing`. The reason must be at least 3 characters.
  - Results: `CANCELLED` and `ALREADY_CANCELLED`.
  - A pending COD payment is voided. A collected COD payment is refused. A collected online payment gets `refund_pending`.
  - Stock is restored once.
- **Request review:** decision `approve | reject | escalate`.
  - Results: `APPROVED_AND_CANCELLED`, `REJECTED` and `ESCALATED`.
  - A request that was already decided is refused (22023).
  - Approval is refused once the order is `ready_for_delivery` or later.
  - Requests are created only by customers, in `packing` (`order_cancel_request`).
- **Handover:** allowed only in `ready_for_delivery`, with an `assigned` rider.
  - Results: `AWAITING_RIDER` (expires after 5 minutes), `ALREADY_PICKED_UP` and `REJECTED`.
  - `REJECTED` codes: `ASSIGNMENT_INACTIVE`, `ORDER_NOT_READY`, `CANCELLATION_PENDING`, `HANDOVER_ALREADY_PENDING`, `HANDOVER_EXPIRED`.
  - The rider's confirmation moves the order to `out_for_delivery`. That is a rider action, not a seller one.

## 3. Ambiguities and how they are resolved

| # | Question | Resolution |
|---|---|---|
| A1 | "Request cancellation" by the seller | No seller *request* RPC exists. A seller cancels directly with `order_cancel_by_seller`. Requests are customer-initiated, and the seller reviews them. The UI says "Cancel order". |
| A2 | Request ids | Only `order_acknowledge_handover` takes `p_request_id` (reused for identical retries; a different order or assignment with the same id → 22023). Advance, cancel and review have no request id; their idempotency is server state (`ALREADY_IN_TARGET_STATUS`, `ALREADY_CANCELLED`, "already decided"). The portal does **not** invent a request-id parameter for them. Adding one is listed as a backend requirement. |
| A3 | Roles | SQL lets any active staff member cancel and review. The fixture enforces the S0 matrix: everyone may view, advance and acknowledge; only owner and manager may cancel and review. This is a backend requirement. |
| A4 | Store status | Orders SQL knows nothing about store status. The fixture follows S0: a suspended store keeps view, advance and handover so it can complete orders already in progress, and loses cancel and review. A draft or pending store has no order access. |
| A5 | Foreign orders | In SQL, mutations raise 42501 for a foreign order but 22023 for an unknown one, which reveals whether an order exists. The fixture answers not-found for both (S0 §8.1 rule 5). This is a backend requirement. |
| A6 | Machine-readable errors | 55000 errors carry `MYOON_BUSINESS:<CODE>`. Several 22023 errors are message-only. The fixture uses proposed codes `REQUEST_ALREADY_DECIDED`, `CANCELLATION_NOT_ALLOWED` and `REASON_TOO_SHORT`, marked proposed. This is a backend requirement. |
| A7 | Re-escalating an escalated request | SQL accepts it and writes another status event. The fixture refuses it (`REQUEST_ALREADY_ESCALATED`, proposed) so no duplicate event is written, and the UI does not offer it. This is a backend requirement. |
| A8 | Personal data | `seller_order_details` (proposed) returns **no** recipient name, phone or street. It returns only the delivery city and postal code, and the rider's display name, never a rider phone. This is stricter than S0 §7.6. Sellers do not deliver, so they do not need contact details. |
| A9 | Stock restored onto unknown stock | SQL does `coalesce(stock, 0) + qty`, which turns "not entered" into a number and conflicts with the S1B-2 rule. The fixture restores only known counts. This is a backend requirement. |
| A10 | Actions the seller may take | `seller_order_details` returns server-computed `availableActions` for the caller, so the browser never decides. The fixture computes them from the status and the S0 matrix. |
| A11 | Rider and customer steps | Rider pickup confirmation and customer cancellation requests are simulated by fixture-only helpers used in tests. They are not seller UI. |

## 4. Frontend rules

- Status changes are never applied optimistically. After any mutation, or any conflict or business refusal, the portal re-reads the order and the queue, and shows the server's answer.
- Buttons are disabled while a request is in flight.
- The queue uses keyset pagination on `(placed_at, id)` with an opaque cursor and "Show more orders". Tab counts come from the server.
- Labels reuse the S1A order labels. Money is integer paise and shown as server-provided totals, never recomputed in the browser.
