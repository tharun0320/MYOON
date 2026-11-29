\set ON_ERROR_STOP on
begin;

-- Verify functions exist before drop
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'order_seller_advance_status' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_seller_advance_status missing before rollback';
  end if;
  if not exists (select 1 from pg_proc where proname = 'seller_advance_order_status' and pronamespace = 'orders_private'::regnamespace) then
    raise exception 'seller_advance_order_status missing before rollback';
  end if;
end $$;

-- Drop all Proposal 014 functions
drop function if exists public.order_seller_advance_status(uuid, text, text);
drop function if exists public.order_confirm(uuid, text);
drop function if exists public.order_pack(uuid, text);
drop function if exists public.order_ready_for_delivery(uuid, text);
drop function if exists orders_private.seller_advance_order_status(uuid, text, text);

-- Verify functions are gone
do $$
begin
  if exists (select 1 from pg_proc where proname in ('order_seller_advance_status', 'order_confirm', 'order_pack', 'order_ready_for_delivery') and pronamespace = 'public'::regnamespace) then
    raise exception 'Proposal 014 public functions still present after drop';
  end if;
  if exists (select 1 from pg_proc where proname in ('seller_advance_order_status') and pronamespace = 'orders_private'::regnamespace) then
    raise exception 'Proposal 014 private functions still present after drop';
  end if;
  raise notice 'PASS: rollback clean and verified';
end $$;

commit;

-- Re-apply Proposal 014
\i /tmp/014_seller_fulfillment.sql

-- Verify recovery
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'order_seller_advance_status' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_seller_advance_status missing after re-apply';
  end if;
  if not exists (select 1 from pg_proc where proname = 'order_confirm' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_confirm missing after re-apply';
  end if;
  if not exists (select 1 from pg_proc where proname = 'order_pack' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_pack missing after re-apply';
  end if;
  if not exists (select 1 from pg_proc where proname = 'order_ready_for_delivery' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_ready_for_delivery missing after re-apply';
  end if;
  if not exists (select 1 from pg_proc where proname = 'seller_advance_order_status' and pronamespace = 'orders_private'::regnamespace) then
    raise exception 'seller_advance_order_status missing after re-apply';
  end if;
  raise notice 'PASS: proposal 014 recovery verified';
end $$;
