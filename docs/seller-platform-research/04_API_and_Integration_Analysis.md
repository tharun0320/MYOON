# 04 — API and Integration Analysis

Sources are public developer documentation only. No private endpoint was called, no token was obtained, no seller session was observed. IDs refer to [file 11](11_Sources_Evidence_and_Unknowns.md).

## 1. Pattern comparison (VERIFIED from docs)

| Concern | Amazon SP-API | Flipkart Seller API | Shopify Admin API | Myntra Seller API V4 |
|---|---|---|---|---|
| Style | REST, JSON | REST, JSON | GraphQL (REST legacy) | REST, JSON |
| Versioning | Per API, dated (`2021-08-01`, `2026-01-01`); public deprecation table with removal dates (A22) | Path version (`/v2`, `/v3`) mixed per resource (F6) | Quarterly dated versions, ≥ 12 months support, fall-forward (S1) | Path version `/v4` (O4) |
| Auth | OAuth 2.0 via LWA; 1 h access token; long-lived refresh; annual reauth; `client_credentials` for app-level ops (A10–A15) | OAuth 2.0: client credentials for own account, authorization code for third parties (F3) | Authorization code, token exchange, client credentials inside one org; expiring offline tokens (S9–S12) | `access_token` header + `x-partner-store` (O4); flow not read (G8) |
| Sensitive data | Restricted Data Token / restricted roles; PII only for some order states (A16, A18) | Not described in pages read | Scopes; orders > 60 days need extra scope (S13) | Not read |
| Pagination | `NextToken` (G4: exact params unverified) | Not found (G6) | Cursor connections, 250 max (S7) | Not read |
| Rate limiting | Token bucket per operation per seller–app; header "if available"; 429 retryable (A14) | Not found (G6) | Cost-based leaky bucket; throttle reported in response body; REST 429 + `Retry-After` (S3, S4) | Not read |
| Errors | `errors[]` format not verified in pages read (G4) | HTTP status codes only (F4) | `errors[].extensions.code` + per-mutation `userErrors` (S19, S20) | Stable numeric business codes with HTTP status (Y3) |
| Idempotency | Not found | Receivers of notifications must be idempotent (F7) | `@idempotent(key:)`, 24 h, mismatch error (S21) | Duplicate order push must return success (O4); "Duplicate Request" error (Y3) |
| Concurrency control | Not found | Not found | Compare-and-swap on inventory (S20) | Not found |
| Bulk | Feeds + Reports, async documents (A20) | Batch listing calls; FTP option (F8) | Bulk operations with JSONL (S5, S6) | Monthly payment reports (Y3) |
| Push events | SQS / EventBridge; CEL filters; keep a backup poller (A21) | Signed HTTPS push, at-least-once, ordered, by ticket (F7) | HTTPS/EventBridge/Pub/Sub, HMAC, 8 retries / 4 h, unordered (S14–S17) | Myntra calls seller-hosted endpoints (O4) |
| SDKs | Linked, not read | None found | Official libraries (not read) | Postman collection |

### Lessons (PROPOSAL)

1. **Every platform treats events as hints and keeps a reconciliation path** (Amazon backup retrieval, Shopify reconciliation jobs, Flipkart "consume every event"). MIOON's seller portal should do the same: Realtime nudges, then an authoritative RPC read.
2. **Long operations are documents, not requests.** Labels, reports, bulk uploads and statements are jobs with a status and a downloadable file.
3. **Stable, named business errors** (Myntra, Shopify) are what make a seller UI understandable. HTTP status alone (Flipkart) is not enough.
4. **Concurrency control belongs in the write API.** Only Shopify documents it; MIOON should copy it for stock and price edits.

## 2. Credential types explained

| Credential | What it is | Secret? | Where it lives | Example in this research |
|---|---|---|---|---|
| Public API endpoint | A URL anyone may call; it still demands auth | No | Code, docs | `api.flipkart.net/sellers/v3/…` (F3) |
| Public client identifier | Names an app to an OAuth server; shown in browser redirects | No | Browser, config | LWA `client_id` (A11), Shopify `client_id` (S10) |
| Publishable / anon key | A project identifier that lets a browser reach a backend; **all real protection is RLS and function grants** | No (by design) | Browser bundle | MYOON's Supabase publishable key |
| Access token | Short-lived proof that *this caller* may act now | Yes, short-lived | Memory or secure storage on the caller | LWA access token, 1 hour (A15) |
| Refresh token | Long-lived credential that mints new access tokens | Yes, high value | Server-side encrypted store only | LWA refresh token; Amazon advises an encrypted database (A12) |
| OAuth client secret | Proves the *app* is the app during token exchange | Yes | Server-side secret store | LWA `client_secret`; Flipkart app secret (F3) |
| Server-side API secret / service key | Full-privilege key that bypasses user-level checks | Yes, critical | Server-side secret store only; never in a browser | Supabase service-role key; Cashfree secret key |
| Webhook signing secret | Shared key used to sign or verify event payloads | Yes | Both ends, server-side | Shopify app secret for HMAC (S15); Flipkart signature secret (F7) |

**Rule:** anything in the "Yes" rows must never appear in `VITE_*` variables, the browser bundle, logs, error messages, or this repository. The existing bundle scan in `seller_portal` (D4) enforces this for the browser.

## 3. Credentials MIOON needs (PROPOSAL)

MIOON does not need — and must not try to obtain — any competitor's credentials. These are MIOON's own:

| Credential | Purpose | How obtained | Stored in | Rotation |
|---|---|---|---|---|
| Supabase publishable key (per environment) | Browser access to PostgREST, Auth, Storage, Realtime | Supabase dashboard | `VITE_MYOON_SUPABASE_*` env | On compromise; it is public anyway |
| Supabase service-role / secret key | Edge Functions only (media verification, payout jobs, webhooks) | Supabase dashboard | Edge Function secrets | Every 90 days and on staff change |
| Database password | Migrations from CI | Supabase dashboard | CI secret store | 90 days |
| Cashfree app id + secret key (already chosen in proposals 021–022) | Payments, refunds, payouts | Cashfree merchant dashboard after KYC | Edge Function secrets | Per Cashfree policy; on compromise |
| Cashfree webhook secret | Verify payment and payout callbacks | Cashfree dashboard | Edge Function secrets | With the secret key |
| SMS OTP provider key | Seller phone OTP through Supabase Auth's SMS hook | Provider account after DLT template registration (India) | Supabase Auth settings | 180 days |
| Transactional email key | Invitations, statements | Email provider account, domain verified (SPF, DKIM, DMARC) | Edge Function secrets | 180 days |
| GSTIN / bank verification API key | Verify GSTIN and penny-drop bank accounts | Verification provider after business KYC | Edge Function secrets | 180 days |
| Firebase service account | Push notifications (FCM already used, proposal 017) | Firebase console | Edge Function secrets | Yearly, on staff change |
| Sentry DSN | Error reporting | Sentry project | Browser env (DSN is not secret) | Not needed |

Storage: Supabase Edge Function secrets for runtime; the CI provider's encrypted secrets for deploy; a password manager (owner + one backup person) as the source of record. Never commit `.env` files except `.env.example` (already the practice, D4). Log every rotation in a private `SECRETS_ROTATION.md` kept **outside** the repository.

## 4. MIOON's own API: shape

MIOON's API is **PostgreSQL functions exposed through PostgREST** (`supabase.rpc`), a decision already made and implemented in proposals 011–023. This research does not change that. It adds conventions so the RPCs behave like the best public APIs above.

```mermaid
flowchart LR
  B[Seller portal<br/>React SPA] -- JWT --> P[PostgREST]
  P --> W["public.seller_* wrappers<br/>SECURITY INVOKER"]
  W --> E["seller_private engines<br/>SECURITY DEFINER<br/>search_path = ''"]
  E --> T[(Tables with RLS)]
  E -- "insert" --> O[(outbox_events)]
  O --> F[Edge Function workers]
  F --> X[Cashfree / SMS / Email / FCM]
  X -- "signed webhook" --> F
```

## 5. MIOON API conventions

| Convention | Rule | Inspired by |
|---|---|---|
| Naming and versioning | `seller_<noun>_<verb>`. Additive changes only (new optional parameter with a default). A breaking change creates `seller_<noun>_<verb>_v2`; the old one stays until the portal release that stops calling it has been live 30 days | Amazon and Shopify dated versions with overlap (A22, S1) |
| Identity | From `auth.uid()` only. `p_store_id` is a selector checked against `store_staff` | S0 §8.1; Mercur (D1) |
| Idempotency | Every mutation takes `p_request_id uuid`. Stored with a SHA-256 of the canonical parameters. Same id + same parameters → return the original result. Same id + different parameters → error `IDEMPOTENCY_KEY_REUSED` | Shopify (S21); MYOON orders (011) |
| Concurrency | Edits to stock and price take the value the seller *saw* (`p_expected_*`). Mismatch → `STALE_VALUE` with the current value | Shopify `changeFromQuantity` (S20) |
| Errors | `raise exception using errcode = 'P0001', message = '<CODE>', detail = '<json>'`. PostgREST returns `{code, message, details, hint}`. The repository layer maps `message` to a typed error; `details` carries `{field, current}` when relevant | Myntra codes (Y3), Shopify `userErrors` (S20) |
| Pagination | Keyset: `p_cursor text` (opaque, base64 of the last sort key + id), `p_limit int` (max 100). Response `{items, next_cursor}` | Shopify cursors (S7) |
| Money | Integer paise everywhere (already the rule) | — |
| Time | `timestamptz` in UTC; the browser renders in `Asia/Kolkata` | — |
| PII | Read models omit customer phone and street address unless the order is in an active fulfilment state | Amazon PII by order state (A18); S0 §7.6 |
| Rate limiting | Per user and per RPC family in a `seller_private.rate_limits` table for expensive or abusable calls (exports, invitations, OTP-adjacent actions); Supabase Auth's built-in limits for sign-in | Amazon token bucket (A14) |
| Long jobs | `seller_export_create` returns a job id; a worker writes the file; `seller_export_get` returns status and a short-lived signed URL | Amazon reports (A20), Shopify bulk (S5) |

### Error code catalogue (first set)

| Code | HTTP via PostgREST | Meaning | Portal message |
|---|---|---|---|
| `NOT_AUTHENTICATED` | 401 | No session | "Please sign in again." |
| `NOT_STORE_MEMBER` | 403 | Caller not active staff of the store | "You don't have access to this boutique." |
| `ROLE_FORBIDDEN` | 403 | Role lacks capability | "Ask the store owner to do this." |
| `STORE_NOT_ACTIVE` | 409 | Store suspended or not approved | "Your boutique is paused. See Account status." |
| `VALIDATION_FAILED` | 400 | One or more fields invalid; `details.fields[]` | Per field |
| `STALE_VALUE` | 409 | Concurrency mismatch; `details.current` | "Stock changed to {current}. Check and try again." |
| `IDEMPOTENCY_KEY_REUSED` | 409 | Same key, different input | (bug; report to Sentry) |
| `INVALID_TRANSITION` | 409 | Order or product state does not allow the action | "This order is already {status}." |
| `DEADLINE_PASSED` | 409 | Accept-by passed; order auto-cancelled | "This order was cancelled because it wasn't confirmed in time." |
| `RATE_LIMITED` | 429 | Too many requests; `details.retry_after_s` | "Too many tries. Wait {n} seconds." |

PostgREST maps SQLSTATE to HTTP status: `42501` gives 403, and plain `P0001` gives 400. PostgREST also accepts SQLSTATE values of the form `PT` + status (for example `PT409`, `PT429`) to set the HTTP status directly. That is the intended way to produce the 409 and 429 rows above. Both behaviours are from memory of PostgREST's error documentation and were **not** re-read in this research; verify them against the deployed version (14.18 hosted today, D1 §6.1) before relying on them. The portal must key on `message` (the code), never on the HTTP status alone.

## 6. Sample contracts

All examples are what the portal's repository layer sends and receives. Types are TypeScript notation over JSON.

### 6.1 `seller_context`

```http
POST /rest/v1/rpc/seller_context
Authorization: Bearer <user JWT>
{}
```

```json
{
  "user_id": "5b1f…",
  "memberships": [
    {"store_id": "lakshmi-silks-tnagar", "store_name": "Lakshmi Silks", "role": "owner",
     "store_status": "approved", "capabilities": ["orders.fulfil", "catalog.edit", "finance.view", "team.manage"]}
  ],
  "application": {"id": "a91c…", "status": "approved"},
  "mfa": {"enrolled": true, "aal": "aal2"}
}
```

### 6.2 `seller_orders_list`

```json
// request
{"p_store_id": "lakshmi-silks-tnagar", "p_queue": "to_confirm", "p_cursor": null, "p_limit": 25}
// response
{
  "items": [
    {"order_id": "0c7e…", "order_reference": "MY-20261117-24K7Q", "placed_at": "2026-11-17T09:41:00Z",
     "status": "placed", "accept_by": "2026-11-17T09:56:00Z", "item_count": 2,
     "subtotal_paise": 249900, "payment_method": "online", "customer_first_name": "Priya"}
  ],
  "next_cursor": "eyJ0IjoiMjAyNi0xMS0xN1QwOTo0MTowMFoiLCJpZCI6IjBjN2UifQ"
}
```

Queues: `to_confirm`, `to_pack`, `ready_for_pickup`, `in_transit`, `completed`, `cancelled`, `returns`. Sort: `accept_by` / `pack_by` ascending for the action queues, `placed_at` descending otherwise.

### 6.3 `seller_order_confirm`

```json
// request
{"p_order_id": "0c7e…", "p_request_id": "f3d2…", "p_expected_status": "placed"}
// success
{"order_id": "0c7e…", "status": "confirmed", "pack_by": "2026-11-17T10:41:00Z", "event_id": 4471}
// error (PostgREST body)
{"code": "PT409", "message": "DEADLINE_PASSED", "details": "{\"cancelled_at\":\"2026-11-17T09:56:04Z\"}", "hint": null}
```

### 6.4 `seller_stock_set`

```json
// request
{"p_store_id": "lakshmi-silks-tnagar", "p_variant_id": "kanchi-silk-red-m",
 "p_expected_quantity": 4, "p_new_quantity": 7, "p_reason": "restock", "p_request_id": "9a01…"}
// success
{"variant_id": "kanchi-silk-red-m", "quantity": 7, "adjustment_id": "c8b0…"}
// stale
{"code": "PT409", "message": "STALE_VALUE", "details": "{\"field\":\"quantity\",\"current\":3}"}
```

### 6.5 `seller_product_submit`

```json
// request
{"p_product_id": "draft-7f2a", "p_request_id": "11ee…"}
// validation failure
{"code": "P0001", "message": "VALIDATION_FAILED",
 "details": "{\"fields\":[{\"field\":\"images\",\"code\":\"MIN_COUNT\",\"min\":3},{\"field\":\"attributes.fabric\",\"code\":\"REQUIRED\"}]}"}
// success
{"product_id": "draft-7f2a", "moderation_status": "pending_review", "submitted_at": "2026-11-17T10:02:00Z"}
```

### 6.6 `seller_settlement_statement`

```json
// request
{"p_store_id": "lakshmi-silks-tnagar", "p_from": "2026-11-01", "p_to": "2026-11-15", "p_cursor": null, "p_limit": 50}
// response
{
  "opening_balance_paise": 0,
  "entries": [
    {"entry_id": "…", "at": "2026-11-09T12:00:00Z", "type": "order_earning", "order_reference": "MY-20261109-1QZ8",
     "gross_paise": 249900, "commission_paise": -24990, "commission_gst_paise": -4498,
     "tcs_paise": -1250, "tds_paise": -250, "net_paise": 218912, "status": "eligible", "eligible_on": "2026-11-16"},
    {"entry_id": "…", "at": "2026-11-12T08:00:00Z", "type": "return_reversal", "order_reference": "MY-20261109-1QZ8",
     "net_paise": -218912, "status": "applied"}
  ],
  "closing_balance_paise": 0,
  "next_cursor": null
}
```

TCS and TDS lines are placeholders whose rates and bases need CA confirmation (G11).

### 6.7 `seller_export_create` / `seller_export_get`

```json
// create
{"p_store_id": "lakshmi-silks-tnagar", "p_kind": "settlement_csv", "p_params": {"from": "2026-11-01", "to": "2026-11-30"}, "p_request_id": "…"}
→ {"job_id": "e51…", "status": "queued"}
// get
{"p_job_id": "e51…"}
→ {"job_id": "e51…", "status": "ready", "download_url": "https://…/sign/…?token=…", "expires_at": "2026-11-17T10:20:00Z"}
```

## 7. Integration architecture (PROPOSAL)

```mermaid
sequenceDiagram
  participant RPC as seller_private engine
  participant OB as outbox_events
  participant W as Edge worker (cron 1/min)
  participant P as Provider (Cashfree / SMS / FCM)
  RPC->>OB: insert event (same transaction as the change)
  W->>OB: claim batch (FOR UPDATE SKIP LOCKED)
  W->>P: call with idempotency key = event id
  alt success
    W->>OB: mark done
  else retryable failure
    W->>OB: attempts+1, next_attempt_at = now + 2^attempts s (capped)
  else permanent failure
    W->>OB: mark failed, raise admin task
  end
  P-->>W: signed webhook (payment / payout status)
  W->>W: verify signature (constant-time), dedupe on provider event id
  W->>RPC: apply via private function
```

MYOON's proposals already have retry with exponential back-off for notifications (`next_attempt_at = t + 2^(attempts+1)` seconds, 020 line 239). The outbox generalises that pattern; it does not replace it.

**Outbound webhooks for third parties** (a public MIOON seller API, like Flipkart's or Myntra's) are **not** needed until sellers ask to connect their own OMS or accounting software. When that happens: OAuth authorisation code grant, scoped tokens, HMAC-SHA256-signed webhooks with an event id header, at-least-once delivery, retries with back-off, and documented ordering (none guaranteed). That is a Phase 6+ item; see [file 10](10_MIOON_Implementation_Roadmap.md).
