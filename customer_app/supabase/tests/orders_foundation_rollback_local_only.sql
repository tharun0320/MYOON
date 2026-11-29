-- ============================================================================
-- MYOON Orders Stage 3 — Proposal 011 Rollback Test
-- 
-- Verifies that all Proposal 011 schema objects, tables, triggers, and policies
-- can be dropped transactionally without damaging baseline tables. ROLLBACK
-- restores Proposal 011.
-- ============================================================================

\set ON_ERROR_STOP on
\o /dev/null
begin;

-- Drop tables
drop table if exists public.delivery_assignments cascade;
drop table if exists public.order_cancellation_requests cascade;
drop table if exists public.order_payments cascade;
drop table if exists public.order_status_events cascade;
drop table if exists public.order_items cascade;
drop table if exists public.orders cascade;
drop table if exists public.admin_users cascade;
drop table if exists public.delivery_partners cascade;
drop table if exists public.store_staff cascade;

-- Drop private schema
drop schema if exists orders_private cascade;

-- Verify Proposal 011 objects are removed and baseline tables remain intact
do $$
begin
  if to_regclass('public.orders') is not null or
     to_regclass('public.order_items') is not null or
     to_regclass('public.delivery_assignments') is not null or
     to_regnamespace('orders_private') is not null then
    raise exception 'FAIL: rollback incomplete';
  end if;

  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'checkout_quotes') then
    raise exception 'Rollback corrupted checkout_quotes baseline';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'customer_addresses') then
    raise exception 'Rollback corrupted customer_addresses baseline';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'customer_carts') then
    raise exception 'Rollback corrupted customer_carts baseline';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'stores') then
    raise exception 'Rollback corrupted stores baseline';
  end if;

  raise notice 'PASS: rollback clean and verified';
end $$;

rollback;

-- Verify restoration
do $$
begin
  if to_regclass('public.orders') is null or
     to_regclass('public.order_items') is null or
     to_regclass('public.order_status_events') is null or
     to_regclass('public.order_payments') is null or
     to_regclass('public.order_cancellation_requests') is null or
     to_regclass('public.delivery_assignments') is null or
     to_regclass('public.store_staff') is null or
     to_regclass('public.delivery_partners') is null or
     to_regclass('public.admin_users') is null or
     to_regnamespace('orders_private') is null then
    raise exception 'FAIL: recovery incomplete';
  end if;

  raise notice 'PASS: proposal 011 recovery verified';
end $$;
