# 06 — Database Architecture

Everything here is a **PROPOSAL** for MIOON. Nothing is claimed about competitor databases (G10).

This is a **delta** on what already exists. The base is:

- Hosted migrations 001–006, 008–010 (profiles, catalog, search, cart, addresses, checkout quotes).
- Local proposals 011–023 (orders, fulfilment, dispatch, COD, hardening, payments). These are byte-frozen in the `orders_stage3_v1` bundle, which is on HOLD for PostgREST 16.x (D1 §6.1).
- S0 proposals 024–030 (privilege hardening, seller roles and onboarding, store configuration, product ownership and moderation, media, seller order read models, admin foundation) (D1 §7).

The new proposals below are numbered **031–038** and apply **after** 030. Nothing here edits a frozen file; every change is additive (expand → migrate → contract).

## 1. Design rules (inherited, plus four additions)

Inherited from MYOON proposals and S0 §7: public `SECURITY INVOKER` wrapper → private `SECURITY DEFINER` engine with `set search_path = ''`; identity only from `auth.uid()`; lock → authorise → mutate; `p_request_id` on every mutation; no client `INSERT/UPDATE/DELETE` grants; integer paise; `timestamptz`; append-only event tables with tamper triggers.

Additions:

1. **Index every foreign key** used in a join or in `ON DELETE` checks, and use **partial indexes** for work queues (`where status = 'placed'`).
2. **RLS policies call `(select auth.uid())`** and definer helpers, so the planner evaluates them once per statement rather than per row.
3. **Money ledgers are append-only with `bigint generated always as identity` keys.** Corrections are new rows, never updates.
4. **Every status column has a `check` constraint and a matching events table.** The allowed transitions live in one private function per machine.

## 2. Entity relationship (existing + new)

Existing entities are shaded in the legend by name only; new ones are marked `NEW`.

```mermaid
erDiagram
  stores ||--o{ store_staff : "has"
  stores ||--o{ product_offers : "sells"
  products ||--o{ product_variants : "has"
  products ||--o{ product_offers : "offered by"
  product_offers ||--o{ offer_variant_stock : "stock per variant"
  stores ||--o{ orders : "receives"
  orders ||--o{ order_items : "contains"
  orders ||--o{ order_status_events : "logs"
  orders ||--o| tax_invoices : "NEW billed by"
  tax_invoices ||--o{ tax_invoice_lines : "NEW"
  tax_invoices ||--o{ credit_notes : "NEW corrected by"
  orders ||--o{ return_requests : "NEW"
  return_requests ||--o{ return_items : "NEW"
  return_requests ||--o{ return_events : "NEW"
  stores ||--o{ seller_ledger_entries : "NEW earns"
  orders ||--o{ seller_ledger_entries : "NEW"
  payout_batches ||--o{ payout_items : "NEW"
  stores ||--o{ payout_items : "NEW paid"
  stores ||--o{ seller_bank_accounts : "NEW"
  stores ||--o{ seller_documents : "NEW"
  stores ||--o{ seller_agreement_acceptances : "NEW"
  agreement_versions ||--o{ seller_agreement_acceptances : "NEW"
  categories ||--o{ category_attributes : "NEW"
  commission_rules }o--|| categories : "NEW applies to"
  stores ||--o{ seller_notifications : "NEW"
  stores ||--o{ export_jobs : "NEW"
  stores ||--o{ seller_daily_metrics : "NEW"
```

## 3. New proposals

### 031 — Order deadlines and store-open check

```sql
alter table public.orders
  add column accept_by   timestamptz,
  add column pack_by     timestamptz,
  add column handover_by timestamptz;

-- Work queue for the sweeper: only placed orders, tiny index.
create index orders_accept_by_open_idx
  on public.orders (accept_by)
  where order_status = 'placed';
```

- Backfill: `accept_by = placed_at + interval '15 minutes'` for existing `placed` rows (none in production today).
- `order_create_*` engines set `accept_by`; `order_confirm` sets `pack_by`. Both functions are frozen in the bundle, so this proposal **replaces** them with `create or replace` in a new file — the documented way the bundle is extended (D1 §6.3, "every fix … is a new additive proposal").
- `orders_private.sweep_missed_acceptance()` scheduled by `pg_cron` every minute (see [file 05 §2.4](05_Backend_Architecture.md#24-order-deadlines-new-detail)).
- Adds the `store_open_state()` check to order creation (D1 §6.2 open item).

### 032 — Returns

```sql
create table public.return_requests (
  id            uuid primary key default gen_random_uuid(),
  order_id      uuid not null references public.orders(id),
  store_id      text not null references public.stores(id),
  user_id       uuid not null references auth.users(id),   -- the customer, same name as orders.user_id
  request_id    uuid not null,
  status        text not null default 'requested' check (status in
                ('requested','approved','rejected','pickup_scheduled','picked_up',
                 'received','accepted','refused','refunded','cancelled')),
  reason_code   text not null check (reason_code in
                ('size_issue','damaged','wrong_item','not_as_described','quality','changed_mind')),
  customer_note text check (length(customer_note) <= 1000),
  decision_note text check (length(decision_note) <= 1000),
  refund_paise  bigint check (refund_paise >= 0),
  created_at    timestamptz not null default now(),
  decided_at    timestamptz,
  unique (user_id, request_id)
);
create index return_requests_order_idx on public.return_requests (order_id);
create index return_requests_store_open_idx on public.return_requests (store_id, created_at desc)
  where status in ('requested','approved','pickup_scheduled','picked_up','received');
-- At most one live return per order.
create unique index return_requests_one_live_idx on public.return_requests (order_id)
  where status not in ('rejected','refused','refunded','cancelled');

create table public.return_items (
  return_id     uuid not null references public.return_requests(id),
  order_item_id uuid not null references public.order_items(id),
  quantity      integer not null check (quantity > 0),
  primary key (return_id, order_item_id)
);
create index return_items_order_item_idx on public.return_items (order_item_id);

create table public.return_events (
  id          bigint generated always as identity primary key,
  return_id   uuid not null references public.return_requests(id),
  from_status text,
  to_status   text not null,
  actor_type  text not null check (actor_type in ('customer','seller','rider','admin','system')),
  actor_id    uuid,
  note        text,
  created_at  timestamptz not null default now()
);
create index return_events_return_idx on public.return_events (return_id, id);
```

Return photos go to the private `return-evidence` bucket, path `<store_id>/<return_id>/<n>.jpg`. Return window per category is configuration (owner decision; 7 days after delivery is the competitor norm for payout holds, C1, C3).

### 033 — Tax invoices and credit notes

```sql
-- One gap-free series per store per financial year.
create table finance_private.invoice_series (
  store_id       text not null references public.stores(id),
  financial_year text not null check (financial_year ~ '^[0-9]{4}-[0-9]{2}$'),  -- '2026-27'
  prefix         text not null check (prefix ~ '^[A-Z0-9/-]{1,10}$'),
  next_number    integer not null default 1 check (next_number > 0),
  primary key (store_id, financial_year)
);

create table public.tax_invoices (
  id             uuid primary key default gen_random_uuid(),
  order_id       uuid not null unique references public.orders(id),
  store_id       text not null references public.stores(id),
  invoice_number text not null,
  financial_year text not null,
  issued_at      timestamptz not null default now(),
  seller_gstin   text not null,
  place_of_supply_state_code text not null,
  taxable_paise  bigint not null check (taxable_paise >= 0),
  cgst_paise     bigint not null default 0 check (cgst_paise >= 0),
  sgst_paise     bigint not null default 0 check (sgst_paise >= 0),
  igst_paise     bigint not null default 0 check (igst_paise >= 0),
  total_paise    bigint not null check (total_paise >= 0),
  pdf_path       text,                                -- private bucket, written by worker
  unique (store_id, financial_year, invoice_number)
);
create index tax_invoices_store_idx on public.tax_invoices (store_id, issued_at desc);
```

Numbering: the engine takes `select … from finance_private.invoice_series … for update`, uses `next_number`, increments it, all in the order's "ready" transaction. A row lock on one store's series serialises only that store's invoices, which is acceptable at boutique volumes. Sequences are **not** used because they are not gap-free. Invoices are immutable (tamper trigger); corrections are `credit_notes` with their own series. Whether invoices are issued in the seller's name (marketplace model) and when e-invoicing (IRN) applies are **CA questions** (G11).

### 034 — Finance: commission rules, ledger, payouts, bank accounts

```sql
create table finance_private.commission_rules (
  id              bigint generated always as identity primary key,
  category        text,                      -- null = default rule
  rate_bps        integer not null check (rate_bps between 0 and 5000),   -- 1000 = 10%
  fixed_fee_paise bigint not null default 0 check (fixed_fee_paise >= 0),
  effective_from  timestamptz not null,
  effective_to    timestamptz,
  created_by      uuid not null references auth.users(id),
  created_at      timestamptz not null default now(),
  check (effective_to is null or effective_to > effective_from)
);
-- No overlapping windows per category (needs btree_gist).
-- exclude using gist (coalesce(category,'*') with =, tstzrange(effective_from, effective_to) with &&)

create table public.seller_ledger_entries (
  id            bigint generated always as identity primary key,
  store_id      text not null references public.stores(id),
  order_id      uuid references public.orders(id),
  return_id     uuid references public.return_requests(id),
  payout_item_id bigint,                      -- set via a new entry, never update
  entry_type    text not null check (entry_type in
                ('order_earning','commission','commission_gst','tcs','tds',
                 'return_reversal','adjustment','payout','payout_reversal')),
  amount_paise  bigint not null,              -- signed: + owed to seller, - owed to platform
  eligible_on   date,                         -- hold date for order earnings
  rule_id       bigint references finance_private.commission_rules(id),
  memo          text,
  created_at    timestamptz not null default now(),
  request_id    uuid not null,
  unique (store_id, request_id, entry_type)
);
create index seller_ledger_store_idx on public.seller_ledger_entries (store_id, id);
create index seller_ledger_order_idx on public.seller_ledger_entries (order_id) where order_id is not null;
create index seller_ledger_eligible_idx on public.seller_ledger_entries (eligible_on)
  where entry_type = 'order_earning';

create table public.seller_bank_accounts (
  id                 uuid primary key default gen_random_uuid(),
  store_id           text not null references public.stores(id),
  holder_name        text not null,
  ifsc               text not null check (ifsc ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),
  account_last4      text not null check (account_last4 ~ '^[0-9]{4}$'),
  provider_ref       text,                    -- verification / beneficiary id at the payout provider
  status             text not null default 'pending' check (status in
                     ('pending','verified','name_mismatch','failed','replaced')),
  verified_at        timestamptz,
  payout_allowed_after timestamptz,           -- cooling-off after a change
  created_at         timestamptz not null default now()
);
create unique index seller_bank_one_active_idx on public.seller_bank_accounts (store_id)
  where status in ('pending','verified');

create table finance_private.payout_batches (
  id          bigint generated always as identity primary key,
  run_date    date not null unique,
  status      text not null default 'building' check (status in
              ('building','submitted','completed','partially_failed')),
  created_at  timestamptz not null default now()
);
create table public.payout_items (
  id            bigint generated always as identity primary key,
  batch_id      bigint not null references finance_private.payout_batches(id),
  store_id      text not null references public.stores(id),
  bank_account_id uuid not null references public.seller_bank_accounts(id),
  amount_paise  bigint not null check (amount_paise > 0),
  status        text not null default 'queued' check (status in
                ('queued','processing','paid','failed','reversed')),
  provider_transfer_id text unique,
  utr           text,
  updated_at    timestamptz not null default now(),
  unique (batch_id, store_id)
);
create index payout_items_store_idx on public.payout_items (store_id, id desc);
create index payout_items_bank_idx on public.payout_items (bank_account_id);
```

Relationship to the existing `orders_private.store_settlements` (D3): keep it (frozen), stop writing new business meaning into it, and derive it from ledger entries during transition. Remove the hard-coded `0.10` in 021/022 by having the engines read `commission_rules` (expand), then drop the literal (contract). The full account number is held by the payout provider as a beneficiary; MIOON stores only the last four digits and the provider reference.

### 035 — Seller documents and agreements

```sql
create table public.seller_documents (
  id           uuid primary key default gen_random_uuid(),
  store_id     text not null references public.stores(id),
  doc_type     text not null check (doc_type in
               ('gst_certificate','pan_card','cancelled_cheque','signature','brand_authorisation','trademark_certificate','other')),
  storage_path text not null,                 -- private bucket 'seller-documents'
  sha256       text not null,
  status       text not null default 'uploaded' check (status in ('uploaded','accepted','rejected','expired')),
  expires_on   date,
  reviewed_by  uuid references auth.users(id),
  review_note  text,
  created_at   timestamptz not null default now()
);
create index seller_documents_store_idx on public.seller_documents (store_id, doc_type);

create table public.agreement_versions (
  id           bigint generated always as identity primary key,
  kind         text not null check (kind in ('seller_terms','commercial_terms','privacy')),
  version      text not null,
  content_sha256 text not null,
  effective_from timestamptz not null,
  unique (kind, version)
);
create table public.seller_agreement_acceptances (
  store_id     text not null references public.stores(id),
  agreement_id bigint not null references public.agreement_versions(id),
  accepted_by  uuid not null references auth.users(id),
  accepted_at  timestamptz not null default now(),
  primary key (store_id, agreement_id)
);
create index seller_agreement_acceptances_agreement_idx on public.seller_agreement_acceptances (agreement_id);
```

### 036 — Category attribute schemas

```sql
create table public.categories (
  id         text primary key,                -- 'women/sarees/silk'
  parent_id  text references public.categories(id),
  name       text not null,
  hsn_default text,
  requires_approval boolean not null default false,
  is_active  boolean not null default true
);
create index categories_parent_idx on public.categories (parent_id);

create table public.category_attributes (
  category_id text not null references public.categories(id),
  attr_key    text not null check (attr_key ~ '^[a-z_]{2,40}$'),
  label       text not null,
  value_type  text not null check (value_type in ('enum','text','number','boolean')),
  allowed_values text[],                      -- for enum
  is_required boolean not null default false,
  is_variant_axis boolean not null default false,   -- size, colour
  sort_order  integer not null default 0,
  primary key (category_id, attr_key)
);
```

`products.category` (text, exists) becomes a foreign key to `categories.id` in the contract phase, after existing values are mapped. `products.attributes` (jsonb, exists) is validated by the submit engine against `category_attributes`. Enum values give clean colour and fabric filters on the customer side.

### 037 — Platform plumbing

```sql
create table platform_private.outbox_events (
  id              bigint generated always as identity primary key,
  topic           text not null,              -- 'order.confirmed', 'payout.submit', 'invoice.render'
  aggregate_id    text not null,
  payload         jsonb not null,
  status          text not null default 'pending' check (status in ('pending','processing','done','failed')),
  attempts        integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  last_error      text,
  created_at      timestamptz not null default now()
);
create index outbox_due_idx on platform_private.outbox_events (next_attempt_at)
  where status = 'pending';

create table platform_private.idempotency_records (
  actor_id     uuid not null,
  request_id   uuid not null,
  operation    text not null,
  params_sha256 text not null,
  response     jsonb not null,
  created_at   timestamptz not null default now(),
  primary key (actor_id, request_id)
);

create table platform_private.rate_limits (
  actor_id     uuid not null,
  bucket       text not null,                 -- 'export', 'invite', 'bank_change'
  window_start timestamptz not null,
  count        integer not null default 0,
  primary key (actor_id, bucket, window_start)
);

create table public.export_jobs (
  id          uuid primary key default gen_random_uuid(),
  store_id    text not null references public.stores(id),
  requested_by uuid not null references auth.users(id),
  kind        text not null check (kind in ('settlement_csv','orders_csv','gst_summary_csv','catalog_csv')),
  params      jsonb not null default '{}',
  status      text not null default 'queued' check (status in ('queued','running','ready','failed','expired')),
  storage_path text,
  error       text,
  created_at  timestamptz not null default now(),
  finished_at timestamptz
);
create index export_jobs_store_idx on public.export_jobs (store_id, created_at desc);

create table public.seller_notifications (
  id          bigint generated always as identity primary key,
  store_id    text not null references public.stores(id),
  user_id     uuid references auth.users(id),     -- null = all staff of the store
  kind        text not null,
  title       text not null,
  body        text not null,                      -- no customer PII
  link_path   text,
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);
create index seller_notifications_store_idx on public.seller_notifications (store_id, id desc);
```

### 038 — Performance rollups

`public.seller_daily_metrics (store_id, day, orders_placed, orders_confirmed_in_time, orders_auto_cancelled, seller_cancellations, handovers_on_time, returns_requested, gross_paise, primary key (store_id, day))`, written nightly by `pg_cron` from events. Dashboards read rollups plus today's live counts.

## 4. Row-level security

All new tables: `enable row level security`, **no** client write grants. Reads:

```sql
-- Helper (S0 §7.2) used by every store-scoped read policy.
create policy seller_ledger_read on public.seller_ledger_entries
  for select to authenticated
  using ( seller_private.store_capability(store_id, 'finance.view') );

create policy return_requests_read on public.return_requests
  for select to authenticated
  using ( user_id = (select auth.uid())
          or seller_private.store_capability(store_id, 'orders.fulfil')
          or admin_private.has_admin_capability('orders.view') );
```

`store_capability` is `stable`, `security definer`, `set search_path = ''`, and reads `(select auth.uid())` internally. Finance tables are readable only with `finance.view` (owner and manager by default, not staff), matching the S0 capability matrix (D1 §8.2).

## 5. State machines

```mermaid
stateDiagram-v2
  [*] --> placed
  placed --> confirmed: seller confirms before accept_by
  placed --> cancelled: accept_by passed (system)
  placed --> cancelled: customer / seller cancel
  confirmed --> packing
  packing --> ready_for_delivery: invoice issued
  ready_for_delivery --> out_for_delivery: handover verified
  out_for_delivery --> delivered
  out_for_delivery --> ready_for_delivery: failed attempt, back to boutique (RTO)
  delivered --> [*]
  cancelled --> [*]
```

```mermaid
stateDiagram-v2
  [*] --> requested
  requested --> approved
  requested --> rejected
  approved --> pickup_scheduled
  pickup_scheduled --> picked_up
  picked_up --> received
  received --> accepted: seller inspection passes
  received --> refused: inspection fails (admin can override)
  accepted --> refunded
  requested --> cancelled: customer withdraws
  rejected --> [*]
  refused --> [*]
  refunded --> [*]
  cancelled --> [*]
```

```mermaid
stateDiagram-v2
  [*] --> pending_hold: order delivered, earning entry written
  pending_hold --> eligible: eligible_on reached and no live return
  pending_hold --> reversed: return accepted
  eligible --> in_batch: weekly payout run
  in_batch --> paid: provider confirms (UTR)
  in_batch --> eligible: transfer failed, re-queued
  paid --> [*]
```

Settlement "states" are derived from ledger entries plus payout items, not stored as one mutable column.

## 6. Data retention (PROPOSAL; legal confirmation needed, G11)

| Data | Keep | Then |
|---|---|---|
| Tax invoices, credit notes, ledger, payouts | At least 8 years (GST record-keeping rules; confirm with CA) | Archive to cold storage |
| Orders and order events | Same as invoices | Archive |
| Customer phone and street address on orders | Visible to seller only while active (S0 §7.6); kept for disputes for 180 days after delivery | Null the columns, keep city and pincode |
| Seller documents | While the store is active + the legal retention period | Delete objects, keep metadata |
| Return photos | 1 year after decision | Delete |
| Outbox `done` rows | 30 days | Delete |
| Idempotency records | 30 days | Delete |
| Export files | 24 hours | Delete object; job row kept 90 days |
| Admin audit log | Indefinitely | — |

## 7. Backup and recovery

- **Today:** the hosted project is on the free plan with backups unverified (D1 §6.3). A logical backup (`pg_dump`) before any hosted deployment is already required by S0.
- **Before real sellers:** move to a paid plan with daily backups; enable Point-in-Time Recovery when money starts flowing (Phase 4). Restore drill quarterly into a scratch project; record restore time.
- **Storage buckets** are not covered by database backups: run a weekly copy of the private buckets (documents, invoices) to a second storage location.

## 8. Migration sequence

| Order | Proposal | Depends on | Reversible? |
|---|---|---|---|
| 1 | 024–030 (S0) | `orders_stage3_v1` hosted | Mostly |
| 2 | 037 platform plumbing | none beyond 024 | Yes (new tables) |
| 3 | 035 documents and agreements | 025 | Yes |
| 4 | 036 categories (expand only) | 027 | Yes |
| 5 | 031 deadlines | 011–020 | Columns yes; behaviour change needs a feature flag |
| 6 | 032 returns | 031 | Yes |
| 7 | 033 invoices | 031 | **No once invoices are issued** (legal records) |
| 8 | 034 finance | 033, Cashfree live | **No once ledger has real entries** |
| 9 | 038 rollups | 031, 032 | Yes |
| 10 | Contract steps: FK on `products.category`; remove 10% literal | 034, 036 | Needs care |

Every proposal ships with pgTAP tests in the style S0 recommends (Basejump pattern, D1 §1): RLS denial tests per role, transition tests, idempotency replay tests, and a concurrency test for stock CAS and invoice numbering.
