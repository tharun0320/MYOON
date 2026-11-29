-- ============================================================================
-- MYOON Orders Stage 3 — Proposal 012 Rollback Test
-- 
-- Verifies that all Proposal 012 RPC functions can be dropped cleanly without
-- damaging baseline tables or earlier proposals. ROLLBACK restores Proposal 012.
-- ============================================================================

\set ON_ERROR_STOP on
\o /dev/null
begin;

-- Drop public RPCs
drop function if exists public.order_details(uuid);
drop function if exists public.orders_list(integer, integer);

-- Drop private functions
drop function if exists orders_private.order_details_owned(uuid);
drop function if exists orders_private.orders_list_owned(integer, integer);
drop function if exists orders_private.format_order(public.orders);

-- Verify Proposal 012 functions are dropped and baseline tables remain intact
do $$
begin
  if to_regprocedure('public.orders_list(integer,integer)') is not null or
     to_regprocedure('public.order_details(uuid)') is not null or
     to_regprocedure('orders_private.orders_list_owned(integer,integer)') is not null or
     to_regprocedure('orders_private.order_details_owned(uuid)') is not null or
     to_regprocedure('orders_private.format_order(public.orders)') is not null then
    raise exception 'FAIL: rollback incomplete';
  end if;

  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'orders') then
    raise exception 'Rollback corrupted orders baseline';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'order_items') then
    raise exception 'Rollback corrupted order_items baseline';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'checkout_quotes') then
    raise exception 'Rollback corrupted checkout_quotes baseline';
  end if;

  raise notice 'PASS: rollback clean and verified';
end $$;

rollback;

-- Verify restoration
do $$
begin
  if to_regprocedure('public.orders_list(integer,integer)') is null or
     to_regprocedure('public.order_details(uuid)') is null or
     to_regprocedure('orders_private.orders_list_owned(integer,integer)') is null or
     to_regprocedure('orders_private.order_details_owned(uuid)') is null or
     to_regprocedure('orders_private.format_order(public.orders)') is null then
    raise exception 'FAIL: recovery incomplete';
  end if;

  raise notice 'PASS: proposal 012 recovery verified';
end $$;
