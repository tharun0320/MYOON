# MYOON — Final security review of Cart migration 008 (7 Nov 2026)

## Applied to hosted dev (7 Nov 2026, owner approval)
- Applied unchanged (MD5 `c4f7da13…` = reviewed file) as **`20261107071409_cart`**;
  mirrored to `supabase/migrations/20261107071409_cart.sql`; proposal marked applied.
- Hosted verification: 7 private DEFINER functions with `search_path=""`; 4 public
  INVOKER wrappers; no anon/PUBLIC execute; internal helpers not callable; no
  customer DML; retry log inaccessible; RLS on with `cart_lines_read_own`,
  `customer_carts_read_own`.
- Rolled-back smoke test as two real hosted users: A added the fixture tote
  (catalog price ₹899, hydrated product details, `can_checkout=false`); B saw 0
  rows / empty cart. Afterwards: 0 cart rows, 0 retry records, catalog unchanged.
- Advisors: security — INFO "RLS enabled, no policy" on `cart_private.requests`
  (intended deny-all) + existing Auth warning; performance — INFO only (four new
  cart FKs without covering indexes, negligible at dev scale; an index migration
  can follow with approval).
- `supabase/tests/cart_run_local_only.ps1` now loads 008 from
  `supabase/migrations` (expects 7 migrations, 008 in one transaction); rerun on a
  fresh database: 82 + 2 + 82 + 22 = **188 passed, 0 failed**.
- Still required before enabling `MYOON_CART_BACKEND`: hosted sign-in / guest-merge
  acceptance on the emulator, then the phone.

Reviewer: Claude (independent of the implementing session). Review originally
performed before applying. Hosted `wearnow-customer-dev` still has migrations 001–006
(latest `20261106175528_product_details`); 007 not applied or required. No
hosted, production, frozen-screen or git changes. Recommendation: **Safe to
apply** (no changes required), with the operational notes in §7.

## 1. Migration
`supabase/proposals/008_cart.sql` (326 lines), to be applied in one transaction
and mirrored into `supabase/migrations/` with its hosted version. Only creates
objects; alters/drops nothing from 001–006 and writes no catalog rows (verified:
catalog rows byte-identical after all cart activity). Not idempotent by design —
applied once via the versioned migration workflow.

## 2. Tables
| Table | Purpose | Key constraints |
|---|---|---|
| `public.customer_carts` | one cart per user per store | `unique(user_id, store_id)`; FK user → `auth.users` (cascade), store → `stores` (restrict) |
| `public.cart_lines` | offer + optional variant + quantity | quantity 1–10; `unique nulls not distinct (cart_id, offer_id, variant_id)`; FK (offer, product) → `product_offers(id, product_id)`, (variant, product) → `product_variants(id, product_id)`; cart FK carries `user_id` |
| `cart_private.requests` | retry journal: user + request UUID + payload SHA-256 | PK (user_id, request_id); no client privileges or policies |

## 3. Functions
| Function | Mode | Callable by |
|---|---|---|
| `public.cart_get()` | INVOKER, `search_path=''` | authenticated |
| `public.cart_mutate(op, request, offer?, variant?, qty?, store?)` | INVOKER | authenticated |
| `public.cart_merge_guest(request, items)` | INVOKER | authenticated |
| `public.cart_validate(store)` | INVOKER | authenticated |
| `cart_private.snapshot / mutate / merge_guest` | DEFINER, `search_path=''` | authenticated (only via wrappers; schema not API-exposed) |
| `cart_private.lock_owner / item_status / begin_request / apply_line` | DEFINER, `search_path=''` | nobody (owner-internal) |
Every DEFINER entry point derives the user from `auth.uid()` (null → 42501),
takes the caller's `profiles` row lock, and never accepts an owner id. No
DEFINER function exists in the exposed `public` schema. Product hydration uses
the existing INVOKER `get_product_details` under caller RLS.

## 4. RLS
RLS enabled on all three tables. Policies: `customer_carts_read_own`,
`cart_lines_read_own` — SELECT to authenticated where `auth.uid() = user_id`.
`cart_private.requests`: RLS on, no policies, no grants.

## 5. Privileges
Tables: authenticated SELECT only on carts/lines (RLS-filtered); no
INSERT/UPDATE/DELETE/TRUNCATE for anon/authenticated; anon nothing; requests
inaccessible. Functions: EXECUTE revoked from PUBLIC/anon on all cart functions;
authenticated may execute the 4 wrappers + 3 private entry points only. Schema
`cart_private`: USAGE to authenticated only (needed by INVOKER wrappers); not in
the API's exposed schemas. Customers cannot write catalog, prices or stock.

## 6. Business rules, idempotency and concurrency
- One cart per user per store; offer id preserved; store derived from the offer
  (offer moving stores is detected and blocked).
- Null-variant lines merge correctly (`nulls not distinct`); configurable
  products require a variant.
- ≤10 units per line (check + function); ≤50 lines across all stores.
- Unknown variant stock is rejected; option-less products use verified offer
  availability and are limited to 1 unit without a numeric quantity.
- Prices are always the current catalog value; the stored observed price is a
  change-warning baseline only (a bogus client baseline only flags a warning).
- `cart_validate` revalidates stock/price; `can_checkout` is always false; no
  inventory is reserved (catalog unchanged).
- Every mutation, merge and snapshot locks the caller's single `profiles` row:
  per-user serialisation, no deadlock (one lock), no cross-user contention.
- Retries: (user, UUID, payload hash) — identical retry is a no-op; same UUID
  with different data is refused; another user's same UUID is independent.
  A failed call rolls back its journal entry and all partial lines.
- Guest merge is atomic: any invalid line, stock or limit conflict rejects the
  whole merge with nothing applied; the client keeps every guest line (per the
  implementing session's repository tests).

## 7. Remaining risks / operational notes
1. **Catalog hard-deletes are blocked** for products/offers/variants/stores that
   sit in a cart (FK RESTRICT, intentional). The dev fixture cleanup must delete
   matching cart lines first (note added to `data_hosted_dev_product_fixtures.sql`).
2. **Reads take a row lock:** `cart_get`/`cart_validate` must run read-write
   (POST). The Flutter client uses `client.rpc` (POST) — verified; a read-only
   GET fails with 25006. A cart call briefly blocks that user's profile update.
3. Every cart call needs a `profiles` row (created by migration 001's trigger;
   hosted: 2 users, 0 without a profile).
4. Retry journal grows without retention (documented; needs an approved
   archival plan later).
5. Hosted `lock_timeout`/`statement_timeout` are 8 s; a user's own parallel
   calls queue behind the lock — a timeout is safe to retry with the same UUID.

## 8. Local test results (fresh Supabase Postgres 17.11, 7 Nov 2026)
- Project runner (`supabase/tests/cart_run_local_only.ps1`; run via a scratch copy
  with only Windows PowerShell 5.1 compatibility edits — error preference, paths,
  process-handle caching): 001–006 then 008 with `psql -1`; behaviour **82/82**;
  rollback **2/2**; behaviour after rollback recovery **82/82**; concurrency
  **22/22** across 5 real overlapping-session races (50-line limit, 10-unit line,
  identical retry, Undo vs re-add, concurrent merges). **188 passed, 0 failed.**
- Independent probes (this review, with product-details fixtures): **92 passed,
  0 failed** — function modes/search paths, no DEFINER in public, no anon/PUBLIC
  execute, internal helpers uncallable, no table DML or retry-record access,
  anon/no-identity refusal, user isolation (rows, cart_get, remove, clear,
  shared UUIDs), invalid/malicious inputs (SQL-ish/overlong ids, quantities
  0/11/−1, unknown op, merge shape/extra keys/fractional/string/negative/51
  lines), server-side prices, no catalog writes, plus the two notes above.
- Hosted read-only pre-check: no `cart_private`, `customer_carts`, `cart_lines` or
  `cart_*` functions exist; referenced composite keys exist.

## 9. Rollback (manual, after exporting cart data and disabling the Flutter gate)
```sql
begin;
drop function public.cart_validate(text), public.cart_merge_guest(uuid,jsonb),
  public.cart_mutate(text,uuid,text,text,integer,text), public.cart_get();
drop schema cart_private cascade;
drop table public.cart_lines, public.customer_carts;
commit;
```
Rehearsed locally: removes only 008 objects; 001–006 intact; full behaviour
suite passes again after recovery.

## 10. Recommendation
**Safe to apply** to `wearnow-customer-dev` as one migration transaction, then
mirror into `supabase/migrations/`, run security advisors and the hosted
sign-in/merge acceptance before enabling `MYOON_CART_BACKEND`. Requires the
owner's explicit approval.
