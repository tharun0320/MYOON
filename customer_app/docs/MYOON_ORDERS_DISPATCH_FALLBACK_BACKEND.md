# MYOON Stage 3 — Sprint B Step 7C: Automatic Dispatch Fallback & Notifications Foundation Report

## 1. Executive Summary
- **Step**: Stage 3 Sprint B Step 7C (Automatic Dispatch Fallback, Expiration State Machine, Bounded Scheduler & Notification Outbox).
- **Environment**: Isolated local PostgreSQL 17 test container (`desktop-linux`, no network access, no host volumes, non-root `postgres`).
- **Scope**: Local backend schema additions, automated wave escalation state machine, background cron scheduling worker (`SKIP LOCKED`), durable transactional notification outbox, and device token registry.
- **Hosted Supabase Status**: **ZERO** changes deployed. Proposals 011–017 remain purely local in `supabase/proposals/`.
- **Flutter Status**: Place Order remains disabled in Flutter; no real external FCM credentials configured; Flutter test suite fully passing (133/133 tests).
- **Verification Result**: **100% PASS** across all 12 unit test sections, schema rollback & recovery, post-recovery verification, 9 comprehensive regression suites, 3 concurrency contention races with observed locking, and AI system checks.

---

## 2. Architecture & Database Schema Additions

Proposal file: `supabase/proposals/017_dispatch_fallback_and_notifications.sql`

### 2.1 Table: `public.delivery_admin_escalations`
Stores orders that could not be matched after completing Wave 1 and Wave 2 radii or when encountering unresolvable dispatch failures.
- `id` (uuid, PK, default gen_random_uuid())
- `order_id` (uuid, FK `public.orders(id)` on delete cascade)
- `dispatch_generation` (integer, not null)
- `escalation_reason` (text, not null; e.g. `no_riders_available`, `wave_2_timeout`, `zone_uncovered`)
- `escalated_at` (timestamptz, not null default clock_timestamp())
- `resolution_state` (text, not null default `'pending'`, check in `('pending', 'assigned', 'cancelled', 'manual_override')`)
- `resolved_by` (uuid, FK `auth.users(id)`)
- `resolved_at` (timestamptz)
- `notes` (text)
- `created_at` / `updated_at` (timestamptz)
- **Constraint**: Unique constraint `(order_id, dispatch_generation, resolution_state)` where `resolution_state = 'pending'` prevents duplicate open escalations for the same dispatch generation.

### 2.2 Table: `public.fcm_device_tokens`
Registry for rider, store, customer, and admin push notification device tokens.
- `id` (uuid, PK, default gen_random_uuid())
- `user_id` (uuid, FK `auth.users(id)` on delete cascade, not null)
- `device_token` (text, not null, unique)
- `platform` (text, not null, check in `('android', 'ios', 'web')`)
- `device_info` (jsonb not null default '{}'::jsonb)
- `is_active` (boolean not null default true)
- `last_seen_at` (timestamptz not null default clock_timestamp())
- `created_at` / `updated_at` (timestamptz)

### 2.3 Table: `orders_private.notification_outbox`
Transactional outbox ensuring notifications are queued atomically with order state changes, surviving rollbacks and preventing dual-write discrepancies.
- `id` (uuid, PK, default gen_random_uuid())
- `idempotency_key` (text, unique, not null)
- `order_id` (uuid, FK `public.orders(id)` on delete cascade, not null)
- `recipient_user_id` (uuid, FK `auth.users(id)` on delete cascade, not null)
- `recipient_role` (text, not null, check in `('rider', 'seller', 'customer', 'admin')`)
- `channel` (text, not null, check in `('fcm', 'realtime', 'push_and_realtime')`)
- `realtime_topic` (text)
- `event_type` (text, not null)
- `payload` (jsonb not null default '{}'::jsonb)
- `status` (text not null default `'pending'`, check in `('pending', 'processing', 'delivered', 'failed', 'abandoned')`)
- `retry_count` (integer not null default 0)
- `max_retries` (integer not null default 5)
- `next_attempt_at` (timestamptz not null default clock_timestamp())
- `last_attempt_at` (timestamptz)
- `last_error` (text)
- `created_at` / `updated_at` (timestamptz)

---

## 3. State Machine & Fallback Logic

```
   [ready_for_delivery]
            │
            ▼
    Wave 1 Dispatch (3 km radius, 30s TTL, max 5 riders)
            │
    ┌───────┴────────────────────────┐
    │                                │
    ▼                                ▼
[Claimed]                    [Offers Expired (TTL)]
(Order Assigned)                     │
                                     ▼
                            Wave 2 Dispatch (6 km radius, 30s TTL)
                            (Excludes Wave 1 candidate riders)
                                     │
                             ┌───────┴────────────────────────┐
                             │                                │
                             ▼                                ▼
                         [Claimed]                    [Offers Expired (TTL)]
                     (Order Assigned)                         │
                                                              ▼
                                                   Admin Escalation Created
                                                 (Resolution State: 'pending')
```

### 3.1 Expiration Processor (`orders_private.expire_stale_offers`)
- Queries `public.delivery_offers` where `status = 'offered'` and `expires_at <= clock_timestamp()`.
- Employs `FOR UPDATE SKIP LOCKED` bounded by `p_batch_size` (default 50).
- Updates offer status to `'expired'` and sets `responded_at = clock_timestamp()`.
- Triggers automatic notification enqueueing (`orders_private.trg_delivery_offer_status_changed`) to push `rider_offer_expired` events to riders.

### 3.2 Wave Escalation State Machine (`orders_private.process_order_dispatch_fallback`)
- Locks the order exclusively: `select * from public.orders where id = p_order_id for update;`.
- Validates terminal states: if status is not `ready_for_delivery`, or active assignment exists (`status = 'assigned'`), exits cleanly without mutation.
- Expired Check: Runs `orders_private.expire_stale_offers(p_order_id, 50)`.
- Active Wave Check: If any offer for current generation remains unexpired, returns `WAITING_FOR_EXPIRY`.
- Wave 1 -> Wave 2 Transition: If only Wave 1 was dispatched and expired, triggers `orders_private.create_dispatch_wave(p_order_id, 2)` expanding radius to 6 km and excluding Wave 1 riders.
- Wave 2 -> Admin Escalation Transition: If Wave 2 has expired or no Wave 2 riders exist, inserts an escalation record into `public.delivery_admin_escalations` and queues notification to store manager and admin.
- Idempotency: Duplicate escalation inserts are prevented by unique constraint and checked before insert.

### 3.3 Scheduler Batch Worker (`orders_private.cron_dispatch_worker`)
- Intended for execution via `pg_cron` (e.g. `select orders_private.cron_dispatch_worker(20);`).
- Authorizes via transaction-scoped configuration flag `orders.internal_caller = 'true'`.
- Runs global `expire_stale_offers(null, 100)`.
- Scans `ready_for_delivery` orders lacking active assignments or pending escalations using `FOR UPDATE OF o SKIP LOCKED` bounded by `p_batch_size`.
- Ensures concurrent cron invocations process distinct partitions of orders without collisions or deadlocks.

### 3.4 Notification Outbox Processor (`orders_private.process_notification_outbox`)
- Selects pending / failed records where `next_attempt_at <= clock_timestamp()` and `retry_count < max_retries` using `FOR UPDATE SKIP LOCKED`.
- Supports simulation mode (`p_simulate_failure`) for testing exponential backoff.
- Exponential backoff schedule: `next_attempt_at = now() + (2 ^ retry_count) * interval '5 seconds'`.
- Transitions records with `retry_count >= max_retries` to `'abandoned'` with clear failure audit logging.

---

## 4. Security, Authorization & RLS Matrix

| Operation / Function | Security Level | Permitted Callers | Enforcement Mechanism |
| :--- | :--- | :--- | :--- |
| `dispatch_cron_tick` | Public RPC (`SECURITY DEFINER`) | `super_admin`, `support_admin` | Validates `admin_users.is_active` |
| `notification_outbox_process` | Public RPC (`SECURITY DEFINER`) | `super_admin` only | Validates `admin_users.role = 'super_admin'` |
| `rider_register_device_token` | Public RPC (`SECURITY DEFINER`) | Active, verified delivery partner | Validates `delivery_partners.is_active` & `auth.uid()` match |
| `rider_unregister_device_token`| Public RPC (`SECURITY DEFINER`) | Token owner | Matches `user_id = auth.uid()` |
| `admin_list_dispatch_escalations`| Public RPC (`SECURITY DEFINER`) | Active admin users | Validates `admin_users.is_active` |
| `admin_resolve_dispatch_escalation`| Public RPC (`SECURITY DEFINER`) | Active admin users | Validates admin and updates resolution state |
| `rider_get_notifications` | Public RPC (`SECURITY DEFINER`) | Authenticated user | Returns notifications where `recipient_user_id = auth.uid()` |
| `order_dispatch_create_wave` | Public RPC (`SECURITY DEFINER`) | Store staff / Admin | Rejects unauthenticated callers (`42501`) |
| `public.delivery_admin_escalations` | RLS Enabled | Admins (all), Store staff (read-only for own boutique) | RLS policies checking `admin_users` and `store_staff` |
| `public.fcm_device_tokens` | RLS Enabled | User (manage own tokens), Admins (read all) | RLS policies checking `user_id = auth.uid()` |
| `orders_private.notification_outbox` | Private Schema | No direct grants to public/anon/authenticated | Schema isolation in `orders_private` |

---

## 5. Concurrency Race Testing & Contention Evidence

All three required concurrency races passed with genuine database lock contention verified in PostgreSQL 17:

### Race 1: Offer Acceptance vs. Expiration Processor
- **Contention**: Worker 1 locked the order and Rider 1's offer in global mutation order (`order -> offers`), slept 3 seconds, and expired the offer. Worker 2 (Rider 1) concurrently attempted `order_claim_delivery`.
- **Observed Lock**: Worker 2 was confirmed blocked on Worker 1's lock in `pg_stat_activity` (`wait_event_type = 'Lock'`).
- **Resolution**: Worker 1 committed expiration; Worker 2 unblocked, detected `OFFER_INACTIVE`, and rejected the claim cleanly.
- **Integrity**: Zero orphaned assignments, zero double-assignments.

### Race 2: Wave 2 Creation vs. Late Wave 1 Acceptance
- **Contention**: Worker 3 locked the order row, expired Wave 1 offers, slept 3 seconds, and executed `process_order_dispatch_fallback` (creating Wave 2). Worker 4 concurrently attempted to claim a Wave 1 offer.
- **Observed Lock**: Worker 4 was confirmed blocked on Worker 3's order lock in `pg_stat_activity`.
- **Resolution**: Worker 3 committed Wave 2 creation; Worker 4 unblocked and received `OFFER_EXPIRED` / `OFFER_INACTIVE`.
- **Integrity**: Wave 2 offers cleanly generated; stale Wave 1 claim safely rejected.

### Race 3: Concurrent Cron Workers (`SKIP LOCKED`)
- **Contention**: Worker 5 and Worker 6 executed `orders_private.cron_dispatch_worker(20)` simultaneously on eligible orders.
- **Resolution**: `FOR UPDATE SKIP LOCKED` partitioned eligible orders across workers with zero lock collisions and zero deadlocks.

---

## 6. Verification Test Summary

| Test Suite / Script | Assertions / Sections | Result |
| :--- | :--- | :--- |
| `dispatch_fallback_local_only.sql` (Unit Tests) | 12 Test Sections (Auth, Expire, Wave Fallback, Escalation, Outbox, Tokens, etc.) | **PASS** |
| `dispatch_fallback_rollback_local_only.sql` | Schema drop, cleanup, and clean re-application | **PASS** |
| Post-Recovery Re-run | 12 Test Sections re-verified on freshly recovered schema | **PASS** |
| `orders_foundation_local_only.sql` (011) | Foundation regression | **PASS** |
| `order_history_local_only.sql` (012) | Order history & details regression | **PASS** |
| `order_cancellation_local_only.sql` (013) | Cancellation & stock restoration regression | **PASS** |
| `seller_fulfillment_local_only.sql` (014) | Seller fulfillment regression | **PASS** |
| `dispatch_foundation_local_only.sql` (015) | PostGIS dispatch foundation regression | **PASS** |
| `rider_acceptance_local_only.sql` (016) | Rider acceptance & edge tests regression | **PASS** |
| `cart_local_only.sql` | Cart RPCs regression | **PASS** |
| `customer_addresses_local_only.sql` | Address RPCs regression | **PASS** |
| `checkout_quotes_local_only.sql` | Stage 2 Checkout Quotes regression | **PASS** |
| Concurrency Contention Harness (3 Races) | Race 1, Race 2, Race 3 with `pg_stat_activity` blocking | **PASS** |
| `Test-AiSystem.ps1` | 20 skills, 40 frontmatters, 570 links | **PASS** |
| Flutter Orders Unit/Widget Tests | 133 tests across orders feature | **PASS** (133/133) |
| Flutter Static Analysis | `flutter analyze lib test` | **PASS** (0 issues) |

---

## 7. Production Blockers & Secrets Notice
1. **Hosted Migration Deployment**: `017_dispatch_fallback_and_notifications.sql` and preceding proposals 011–016 must NOT be applied to hosted Supabase until Phase B complete signoff is granted.
2. **Push Notification Credentials**: Live Firebase Cloud Messaging (FCM) service account keys must NOT be committed to git or stored in plaintext database tables. FCM dispatch workers will read secrets via Supabase Vault or Edge Function environment variables.
3. **Flutter Place Order**: The customer Flutter application remains in preview mode with simulated checkout and orders; live checkout placement remains disabled.
