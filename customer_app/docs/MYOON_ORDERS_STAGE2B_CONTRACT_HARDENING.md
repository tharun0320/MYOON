# Orders Stage 2B — Contract Hardening (Local Only)

12 November 2026 (Claude). Repository: `C:/Users/Tharun/customer_app`. Follows
[Stage 2A](MYOON_ORDERS_STAGE2A_PREFLIGHT_INTEGRATION.md).

**Local changes only.** No hosted read or write, no deployment, no real order or
payment, no change to Cashfree, Auth, checkout quotes, Proposals 011–022 or the
`orders_stage3_v1` bundle. `MYOON_ORDERS_BACKEND` stays off by default. Nothing committed.

## 1. Problems confirmed

1. **Online orders would break the whole history.** `OrderApiSnapshot.fromJson` threw
   `FormatException` unless `payment_method == 'cash_on_delivery'`. Proposal 021 widens
   `order_payments.payment_method` to `online_upi | online_card | online_netbanking |
   online_wallet | online_generic`, and `orders_list` returns every order in one page, so
   a single valid online order would turn the customer's entire history into an error.
2. **Refund states had no label.** 021 adds `payment_status` `refund_pending` (set by
   021's cancellation of a collected online order) and `refunded` (set by the payment
   server script after a processed refund). Stage 2A showed both as "Status unavailable".
3. **Order details are not customer-only.** `orders_private.order_details_owned` (012)
   returns an order when `user_id = auth.uid()` **or** `is_store_staff(store_id)` **or**
   `is_admin()`. The payload has no `user_id`, so the app cannot filter. `orders_list`
   is already strictly `user_id = auth.uid()`. Confirmed by local SQL tests: a store-staff
   user and an admin user both receive other customers' orders from `order_details`.

## 2. Modified files

| File | Change |
|---|---|
| `lib/features/orders/domain/models/orders_api_contract.dart` | `CodPaymentState` → `OrderPaymentState` (+ `refundPending`, `refunded`); new `OrderPaymentMethodCode` and `orderPaymentLabel()`; payment method no longer rejects documented online values; both payment fields must be non-empty strings; snapshot exposes `paymentMethodCode` |
| `test/features/orders/supabase_orders_repository_test.dart` | 2 Stage 2A assertions updated (refund label; online no longer fails closed); +13 tests (matrix, undocumented method, malformed fields, mixed list, online details, malformed page, flag default, flag-off no-request) |
| `supabase/proposals/023_customer_order_details.sql` | **new** LOCAL proposal (SHA-256 `7c345c01…0f11`) |
| `supabase/tests/customer_order_details_local_only.sql` | **new** 21-assertion suite |
| `supabase/tests/customer_order_details_run_local_only.ps1` | **new** disposable-container runner |
| `docs/MYOON_ORDERS_STAGE2B_CONTRACT_HARDENING.md` | this report |

`CodPaymentState` had no other references in `lib` or `test`. No UI file changed: the
existing Details card already renders `CheckoutPaymentMethod.online` as "Online Payment"
and shows `paymentStatus` text as supplied.

## 3. Payment parser compatibility matrix

Rows = `payment_method`; columns = `payment_status`. Cell = customer label. Fulfilment
status is never read for these labels and is never changed by them.

| method → UI method | pending_collection | collected | reconciled | voided | refund_pending | refunded | other string |
|---|---|---|---|---|---|---|---|
| `cash_on_delivery` → Cash on Delivery | Pending collection | Collected | Collected | Voided | Refund pending | Refunded | Status unavailable |
| `online_upi` → Online Payment | Payment pending | Paid | Paid | Voided | Refund pending | Refunded | Status unavailable |
| `online_card` → Online Payment | Payment pending | Paid | Paid | Voided | Refund pending | Refunded | Status unavailable |
| `online_netbanking` → Online Payment | Payment pending | Paid | Paid | Voided | Refund pending | Refunded | Status unavailable |
| `online_wallet` → Online Payment | Payment pending | Paid | Paid | Voided | Refund pending | Refunded | Status unavailable |
| `online_generic` → Online Payment | Payment pending | Paid | Paid | Voided | Refund pending | Refunded | Status unavailable |
| other non-empty string → "Payment method not supplied" | Status unavailable | **Status unavailable** | **Status unavailable** | Status unavailable | Status unavailable | Status unavailable | Status unavailable |
| missing / null / non-string / blank | **FormatException → invalid response** (whole page, unchanged strictness) |

Notes:
- "Paid"/"Collected" only appear for a documented method **and** a documented settled
  state. Unknown methods never read as successful.
- COD `refund_pending`/`refunded` are not produced by 021 but are labelled truthfully if
  they ever appear.
- 021 creates online orders directly as `collected` after verified gateway payment;
  `pending_collection` for online is shown as "Payment pending", never "Paid".
- Unchanged strict checks: currency `INR`, fulfilment `home_delivery`, ids, integer
  amounts, items, events, pagination echo, duplicate ids, address fields.

## 4. Customer-only authorization recommendation

**Recommendation: add one read-only RPC, `public.customer_order_details(uuid)` (Proposal
023), and switch the Customer App's details call to it after approval.** It is the
smallest secure change:

- Additive only. `order_details`, `orders_list`, their private definers and
  `format_order` are not redefined, so seller and admin access is not weakened
  (verified: 113 pre-existing function definitions + ACLs fingerprint-identical).
- Same pattern as 012: `SECURITY INVOKER` public wrapper → `SECURITY DEFINER`
  `orders_private.customer_order_details_owned`, `search_path = ''`, `STABLE`, owned by
  `postgres`, `authenticated` execute only, no `anon`/`PUBLIC`.
- Filter is `id = p_order_id and user_id = auth.uid()`; staff/admin roles grant nothing.
  Foreign and missing ids both return `{"order": null}` (no existence oracle).
- Identical payload to `order_details` (asserted by JSON equality), so the Flutter parser
  is unchanged.
- No list RPC needed: `orders_list` is already owner-only (asserted).
- Depends only on 011–020; independent of 021/022. Re-runnable; rollback is two
  `drop function if exists` statements with no data involved.

Alternatives rejected: changing `order_details` (would alter approved 012/016 hashes and
seller/admin tools); filtering in Flutter (payload has no `user_id`); adding `user_id` to
`format_order` (redefines an approved function and exposes ids to staff tools).

**Flutter use after approval (not implemented now, by design):** in
`SupabaseOrdersRepository.getOrder`, call `customer_order_details` instead of
`order_details` with the same `{'p_order_id': <lower-case uuid>}` and the same
`OrdersDetails.fromJson` parsing, id check and error mapping. If 023 is not deployed the
call returns `PGRST202`, which already maps to the explicit unavailable state. This is a
one-identifier change plus a test update; it should ship together with 023, not before.
Until then, details are customer-scoped in practice only because no `store_staff` or
`admin_users` rows exist on hosted.

### Local SQL evidence

Runner `supabase/tests/customer_order_details_run_local_only.ps1`: disposable
`supabase/postgres:17.11.0.006` container, `--network none`, no ports, no mounts, removed
afterwards. Order: 9 baseline migrations → `orders_stage3_v1.sql` (hash-verified = 011–020)
→ 023 ×2 → suite → rollback → 023 → suite. Evidence in `artifacts/stage2b_orders/sql/`.

| Check | Result |
|---|---|
| Bundle, rollback, manifest and 011–020 hashes unchanged | PASS |
| 023 applied twice; existing functions/grants fingerprint unchanged (113 functions); exactly 2 added | PASS |
| Suite after apply | 21/21 |
| Rollback restores exact pre-023 fingerprint; `order_details` still executable | PASS |
| Suite after re-apply | 21/21 |

Suite covers: anon denied; no-subject 42501; `format_order` still not callable; owner
payload = `order_details`; foreign/missing/null → null; staff-who-is-customer sees only
own orders while `order_details` keeps staff access; admin-who-is-customer likewise;
`orders_list` owner-only; empty customer; invoker/definer, STABLE, `search_path`, owner,
grants.

## 5. Test results

| Check | Result |
|---|---|
| `flutter analyze` | No issues |
| Orders suite (`test/features/orders`) | 215/215 |
| Full Flutter suite | **1310/1310** (1298 Stage 2A + 12 net new) — `artifacts/stage2b_orders/full_test.log` |
| Stage 1 catalog (`stores`, `nearby_stores`, `nearby_products`, `search`) | 197/197 |
| Proposal 023 local SQL | 42/42 assertions + 4 structural checks |
| Android build / device | not run (no app-runtime or UI change in this stage) |

Task 3 coverage: COD history/details (matrix + Stage 2A tests); account switch and logout
isolation (Stage 2A provider test, still passing); unknown payment status/method;
offline, unavailable (`PGRST202`) and timeout mapping; flag off by default
(`OrdersBackendConfig.enabled == false`, provider default `EmptyOrdersRepository`); flag
off with a signed-in configured session, account switch and logout → **0 RPC calls**.

## 6. Remaining blockers

1. Hosted PostgREST 14.18; owner gate requires 16.x (Stage 2A). Orders deployment HOLD.
2. Proposal 023 needs owner review and approval; it would deploy after the 011–020 bundle.
3. Flutter switch to `customer_order_details` waits for 023 approval (section 4).
4. 021/022 themselves remain undeployed and on HOLD; the parser is ready but online
   checkout, refunds and Cashfree are untouched.
5. All Stage 2A operational blockers (backup, channel, hosted JWT acceptance, COD
   permissions, staff/rider data, scheduler, FCM, Place Order) are unchanged.

## 7. Safe for future Proposal 021 integration?

**Yes, for reading orders.** Every documented 021 method/status combination parses,
mixed COD/online histories load as one page, refund states are labelled, unknown values
fall back without implying success, and malformed payloads still fail closed. Not covered
(out of scope, separately gated): payment initiation, payment sessions (022
`payment_session_id`), refund requests, and per-instrument UI copy (all online methods
display "Online Payment").

**STOP.** Awaiting review before deploying anything or switching the details RPC.
