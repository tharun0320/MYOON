# API security inventory

Entries are grouped by common actor and authorization contract. SQL function names include declarations from migrations, the final Stage 3 bundle and proposal-only differences. Source grants and guards establish intended source behavior. Effective runtime permissions, edge quotas, versioning and deployment were not verified.

## Data API and Supabase Auth

| Surface | Source / state | Actor, scope and validation |
| --- | --- | --- |
| Supabase Auth login, signup, resend, password recovery, Google, phone verification, refresh and logout | [Flutter SDK adapter](../customer_app/lib/features/auth/data/repositories/supabase_auth_repository.dart) | Anonymous pre-auth challenge or own authenticated session. Constrain redirects and provider limits. AUTH-01 to AUTH-04. |
| Direct profile SELECT and display-name UPDATE | [Profiles migration](../customer_app/supabase/migrations/20261029172036_create_profiles.sql#L20) | Authenticated own row and whitelisted column. DB-01. |
| Direct catalog SELECT | [Catalog](../customer_app/supabase/migrations/20261104060738_home_catalog.sql#L198), [detail tables](../customer_app/supabase/migrations/20261106175528_product_details.sql#L102) | Anon/authenticated publication predicates and grants. Review stock and review columns. CAT-01. |
| Direct address, cart and checkout SELECT | [Migration set](../customer_app/supabase/migrations) | Authenticated own records; command path for writes. DB-01, BUY-01. |
| `get_home`, `store_open_state`, `search_catalog`, `search_suggestions`, `search_stores`, `get_product_details`, `get_product_reviews` | [Migration set](../customer_app/supabase/migrations) | Public catalog bound to published product/store and finite inputs. Instrument expensive geo/search operations and estimate query budgets; test paging/filter limits and stable errors. CAT-01. |
| `create_customer_profile`, `set_profile_updated_at`, `touch_updated_at` | [Migration set](../customer_app/supabase/migrations) | Trigger helpers. No direct application execution in the reviewed source. Inspect runtime ACL and default ACL. DB-02. |
| `cart_get`, `cart_mutate`, `cart_merge_guest`, `cart_validate` | [Cart migration](../customer_app/supabase/migrations/20261107071409_cart.sql#L314) | Authenticated cart owner; transaction and request identity on mutations. Bound quantities, line counts and guest payload. BUY-01. |
| `address_list`, `address_save`, `address_delete`, `address_set_default` | [Address migration](../customer_app/supabase/migrations/20261107135333_customer_addresses.sql#L157) | Authenticated address owner. Keep contact attributes out of errors and logs. DB-01. |
| `checkout_quote`, `checkout_quote_status` | [Checkout migration](../customer_app/supabase/migrations/20261109122703_checkout_quotes.sql#L1331) | Authenticated customer with own cart/address/quote. Server computes snapshot, invalidation and expiry. BUY-01, BUY-02. |
| `review_helpful_counts` and review-vote relation | [Proposal 007](../customer_app/supabase/proposals/007_review_helpful_votes.sql) | Public aggregate for visible reviews; own authenticated vote writes under policies. Validate bounded aggregate input and duplicate vote guard. CAT-01. |

## Proposed and packaged commerce RPC

Source for the following commands is the [Stage 3 bundle](../customer_app/supabase/deployments/orders_stage3_v1/orders_stage3_v1.sql) unless specified. Client grants to `authenticated` still require resource and capability checks inside each function. Confirm only the final definition and grants after all replacement statements.

| RPC | Actor and resource contract | Acceptance |
| --- | --- | --- |
| `order_create_cod`, `order_cancel`, `order_cancel_request` | Customer, own eligible quote/order. Atomic status, cancellation and stock effects. | BUY-02, BUY-03 |
| `orders_list`, `order_details`, plus `customer_order_details` in [proposal 023](../customer_app/supabase/proposals/023_customer_order_details.sql) | Customer-owned read path for history and scoped order views as implemented. Compare seller/rider projections and raw table grants independently. | DB-03 |
| `order_cancellation_review`, `order_cancel_by_seller`, `order_seller_advance_status`, `order_confirm`, `order_pack`, `order_ready_for_delivery` | Store-scoped staff or eligible admin per source. Manager approval and specific staff permissions are target requirements. | SELL-01, BUY-03 |
| `order_dispatch_create_wave`, `order_revoke_delivery` | Scope to store/dispatch-authorized actor and the order/assignment. Guard transitions and service-only internal engine. | SELL-01, RID-01, DB-02 |
| `rider_update_presence`, `rider_get_active_offers`, `order_claim_delivery`, `rider_withdraw_delivery` | Verified active rider, own presence and eligible offer/assignment. Validate timing, location quality, caps and single active ownership. | RID-01 |
| `order_acknowledge_handover`, `rider_confirm_handover`, `order_create_delivery_code`, `order_acknowledge_cod_tendered`, `order_complete_cod_delivery`, `order_report_delivery_exception`, `order_get_cod_completion_result` | Store and assigned rider for handover; owning customer for delivery code and COD attestation; current rider for proof; owned receipt for retry lookup. | RID-01, RID-02 |
| `rider_register_device_token`, `rider_unregister_device_token`, `rider_get_notifications`, `notification_release_device_token`, `notification_claim_device_token` | Bound to active identity and own device/transfer/notification. Rate-limit, minimize payload and retire on sign-out or reassignment as applicable. | RID-03 |
| `dispatch_cron_tick`, `notification_outbox_process` | Dedicated scheduler/worker only in target. Final bundle revokes client grants. | DB-02 |
| `admin_list_dispatch_escalations`, `admin_resolve_dispatch_escalation`, `admin_list_notification_failures`, `admin_retry_notification` | Active admin predicates; target adds narrowly scoped capability, current AAL2 and audit reason. | SELL-01, RID-03 |
| `payment_attempt_create`, `payment_attempt_get`, `payment_refunds_list` | Own quote, payment attempt or refund list. Proposed in [021](../customer_app/supabase/proposals/021_online_payments_foundation.sql) and revised in [022](../customer_app/supabase/proposals/022_online_payments_cashfree_hardening.sql). Provider attach/ingest/reconcile stay private. | PAY-01, PAY-02, DB-02 |

Proposed direct Stage 3 relation reads include order/payment/event/assignment rows, store roles, rider and dispatch data, escalation and device data. Compare final table and column ACLs to the projections in [the database audit](06_Supabase_and_PostgreSQL_Audit.md). No live seller API implementation was located.

## Local payment HTTP harness

Source is [myoon-payment-server.mjs](../customer_app/scripts/payments/myoon-payment-server.mjs#L431), a loopback Node service. No checked-in Supabase Edge Function implementation or gateway deployment contract was found. Route inventory here refers to the harness.

| Route | Source check and required production behavior | Acceptance |
| --- | --- | --- |
| POST `/api/payments/create-order` | JWT and quote-scoped RPC. Send trusted amount and stable request ID to provider. Tight input schema, body cap, per-user create limit and safe retries. | PAY-01, PAY-03 |
| GET `/api/payments/status/:attempt_id` | JWT and owner lookup. Private no-store response and bounded polling. | PAY-01 |
| POST `/api/payments/reconcile-status/:attempt_id` | JWT, own attempt and provider query. Production should enqueue/rate-limit expensive reconciliation. | PAY-01, PAY-02 |
| POST `/api/payments/expire-reservations` | Cron secret when configured, loopback fallback. Dedicated workload identity and exclusive worker scheduling in production. | DB-02, PAY-03 |
| GET `/api/payments/refunds` | JWT and owner refund RPC. Masked fields and bounded pages. | PAY-02 |
| POST `/api/payments/refunds/:attempt_id` | Authenticated owner can execute a pre-existing refund in harness. Separate worker execution and authorization in production. | PAY-02 |
| POST `/api/webhooks/cashfree` | Raw-body HMAC, event recording and gateway verification for payment transitions. Limit bytes before buffering and guarantee monotonic, deduplicated state transitions. | PAY-02, PAY-03 |

For every write, document allowed parameters, actor, tenant relation, state precondition, deduplication scope and retry response. Keep bulk exports, maintenance routes and provider credentials out of browser code. Publish schemas and machine-readable version/error contracts. Deprecate only after client adoption evidence.
