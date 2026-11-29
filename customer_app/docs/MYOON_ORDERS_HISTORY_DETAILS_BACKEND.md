# MYOON — Sprint B Step 4 Order History & Details Backend

10 November 2026. **PASS for the tested local database contract.**
Hosted Supabase deployment and Flutter live-wiring remain NOT authorized. Place Order remains disabled.

## Executive Summary

Stage 3 Step 4 implements secure, read-only customer order history (`public.orders_list`) and order details (`public.order_details`) APIs in PostgreSQL 17, fully matching the approved MYOON Flutter Orders UI/UX.

All checks passed locally in a disposable Docker PostgreSQL 17 container:
- **574 total PASS notices** across local test suites with zero failures.
- **27 PASS notices** for Proposal 012 order history & details test suite.
- **2 PASS notices** for transactional drop, rollback, and re-application recovery.
- **27 PASS notices** re-verified on the recovered schema.
- **518 PASS notices** across prior regression suites (Orders Foundation: 32, Cart: 82, Address: 105, Quotes: 299).
- **133 Flutter Orders tests** passed; `flutter analyze` reported **0 issues**.

---

## 1. Proposal & Artifacts

- Proposal file: `supabase/proposals/012_order_history_and_details.sql`
  *(Local development proposal; NOT deployed to hosted Supabase)*
- Test suite: `supabase/tests/order_history_local_only.sql`
- Rollback & recovery test: `supabase/tests/order_history_rollback_local_only.sql`
- Test runner: `supabase/tests/order_history_run_local_only.ps1`
- Test logs directory: `artifacts/orders_history/`

Baseline migration hashes (001–009) and proposals 010 (Quotes), 011 (Orders Foundation), and 011b (Atomic COD Order Creation) remain unchanged.

---

## 2. API Contract & Implementation

### 2.1 Public APIs

Both public endpoints are `SECURITY INVOKER` functions granted strictly to the `authenticated` role (`PUBLIC` and `anon` revoked):

1. `public.orders_list(p_limit integer DEFAULT 20, p_offset integer DEFAULT 0) RETURNS jsonb`
   - Returns paginated list of orders owned by `auth.uid()`.
   - Bounds: default limit 20, capped at 100; offset non-negative (`GREATEST(0, p_offset)`).
   - Deterministic sorting: `ORDER BY o.placed_at DESC, o.id DESC`.
   - Zero write locks (`FOR UPDATE` / `LOCK TABLE` omitted; marked `STABLE`).

2. `public.order_details(p_order_id uuid) RETURNS jsonb`
   - Returns single comprehensive order object matching `p_order_id`.
   - Accessible by the order owner (`auth.uid() = user_id`), authorized boutique staff (`orders_private.is_store_staff(store_id)`), or platform admins (`orders_private.is_admin()`).
   - If the order does not exist or caller is unauthorized, returns `{"order": null}` safely without leaking existence.

### 2.2 Response JSON Schemas

#### Orders List Response (`public.orders_list`)
```json
{
  "orders": [
    {
      "id": "e0000001-0000-0000-0000-000000000001",
      "order_reference": "WN-ORD-20261110-0001",
      "store_id": "00000000-0000-0000-0000-000000000001",
      "boutique_name": "T. Nagar Silks",
      "status": "placed",
      "currency": "INR",
      "subtotal_paise": 250000,
      "delivery_fee_paise": 5000,
      "total_tax_paise": 12500,
      "total_payable_paise": 255000,
      "placed_at": "2026-11-10T05:00:00Z",
      "updated_at": "2026-11-10T05:00:00Z",
      "items": [
        {
          "id": "11111111-0000-0000-0000-000000000001",
          "product_id": "00000000-0000-0000-0000-000000000011",
          "variant_id": "00000000-0000-0000-0000-000000000021",
          "product_name": "Kanchipuram Silk Saree",
          "variant_name": "Crimson Red / Free Size",
          "sku": "KSS-RED-FS",
          "size": "Free Size",
          "color": "Crimson Red",
          "quantity": 1,
          "unit_price_paise": 200000,
          "total_price_paise": 200000,
          "thumbnail_url": "https://example.com/saree.jpg"
        }
      ],
      "events": [
        {
          "id": "22222222-0000-0000-0000-000000000001",
          "status": "placed",
          "actor_role": "customer",
          "notes": "Order placed via Cash on Delivery",
          "created_at": "2026-11-10T05:00:00Z"
        }
      ],
      "payment": {
        "id": "33333333-0000-0000-0000-000000000001",
        "payment_method": "cash_on_delivery",
        "status": "pending_collection",
        "amount_paise": 255000
      },
      "delivery_address": {
        "label": "Home",
        "recipient_name": "Customer One",
        "phone": "+919876543210",
        "address_line1": "12 North Usman Rd",
        "address_line2": "Apt 4B",
        "landmark": "Near Panagal Park",
        "city": "Chennai",
        "state": "Tamil Nadu",
        "pincode": "600017"
      },
      "cancellation": {
        "is_cancelled": false,
        "reason": null,
        "actor_role": null,
        "cancelled_at": null,
        "requested": false,
        "request_notes": null,
        "requested_at": null
      },
      "delivery_partner": null
    }
  ],
  "total_count": 5,
  "limit": 20,
  "offset": 0
}
```

#### Order Details Response (`public.order_details`)
Returns `{"order": <formatted_order_object>}` if found and authorized, or `{"order": null}` otherwise.

---

## 3. Security & Access Control

1. **Anonymous / PUBLIC Access Denial**:
   - `EXECUTE` on `orders_list` and `order_details` is revoked from `PUBLIC` and `anon`. Unauthenticated invocation raises SQLSTATE `42501` (`insufficient_privilege`).

2. **Customer Ownership Isolation**:
   - Customers (`auth.uid()`) can strictly list and view only their own orders (`auth.uid() = o.user_id`).
   - Cross-customer access attempts fail silently with `{"order": null}`, preventing ID enumeration.

3. **Store Staff & Admin Access**:
   - Store employees can view orders belonging to their store (`orders_private.is_store_staff(store_id)`). Access to other store orders is denied (`{"order": null}`).
   - Platform admins (`orders_private.is_admin()`) have global read access for dispute resolution.

4. **Delivery Partner Contact Protection**:
   - Delivery partner personal details (`name`, `phone`, `vehicle_type`, `photo_url`) are masked as `null` during early and terminal stages (`placed`, `confirmed`, `packing`, `delivered`, `cancelled`).
   - Partner contact information is exposed to the customer **ONLY** when:
     - `order.status IN ('ready_for_delivery', 'out_for_delivery')`, AND
     - `delivery_assignments.status = 'assigned'`.
   - If an assignment is revoked, reassigned, or cancelled, contact visibility is revoked instantly.

5. **Search Path Hardening**:
   - All internal functions in `orders_private` specify `SET search_path = ''` to prevent search-path hijacking attacks.

---

## 4. Flutter UI/Domain Compatibility

The JSON schema was compared against existing Flutter domain models in `lib/features/orders/`:
- **`OrderListEntry`**: Matches `order_reference`, `boutique_name`, `status`, `total_payable_paise`, `placed_at`, and primary item thumbnail/name/size/color/quantity.
- **`OrderDetailModel`**: Matches address snapshot, items breakdown, payment status, subtotal, delivery charges, and GST details.
- **`OrderTrackingTimeline`**: Chronological `events` array matches the approved MVP lifecycle (`placed` → `confirmed` → `packing` → `ready_for_delivery` → `out_for_delivery` → `delivered`).
- **`DeliveryPartnerContact`**: Shielded partner payload directly maps to `DeliveryPartnerContact` (name, masked phone, vehicle, avatar).
- **`OrderCancellationSheet`**: `cancellation.requested` and `cancellation.is_cancelled` provide accurate review/cancellation state.

---

## 5. Carried-Forward Deployment Gates

The following items from Sprint B Step 3 and architecture review remain active gates before any hosted migration or live ordering:
1. **Concurrency Throughput (Step 3 `order_create_cod`)**:
   - The atomic creation RPC uses table-level `SHARE ROW EXCLUSIVE` locks to prevent inventory races. While completely correct for MVP volume, a finer-grained row-level locking pattern must be benchmarked before high-concurrency production launch.
2. **Boutique COD Permissions**:
   - `orders_private.cod_permissions` defaults to disabled per store. No orders can be placed for a boutique until explicit COD policy is opted in.
3. **Flutter Live Gateway**:
   - `MYOON_ORDERS_BACKEND` live wiring remains disabled. The customer app continues to run in preview mode.

---

## 6. Recommended Next Step

Proceed to **Sprint B Step 5: Order Cancellation & State Transitions**:
- Implement database RPCs for customer cancellation in early stages (`placed`, `confirmed`).
- Implement review request submission during `packing` stage.
- Implement inventory restoration triggers ensuring no duplicate adjustments.
