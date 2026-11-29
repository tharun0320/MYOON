\set ON_ERROR_STOP on
begin;

-- Verify functions & tables exist before drop
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'order_dispatch_create_wave' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_dispatch_create_wave missing before rollback';
  end if;
  if not exists (select 1 from pg_proc where proname = 'rider_update_presence' and pronamespace = 'public'::regnamespace) then
    raise exception 'rider_update_presence missing before rollback';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'delivery_offers') then
    raise exception 'delivery_offers missing before rollback';
  end if;
end $$;

-- Drop all Proposal 015 functions and tables
drop function if exists public.order_dispatch_create_wave(uuid, integer);
drop function if exists public.rider_update_presence(double precision, double precision, boolean, numeric, numeric, smallint);
drop function if exists public.rider_get_active_offers();
drop function if exists orders_private.create_dispatch_wave(uuid, integer);
drop function if exists orders_private.update_rider_presence(double precision, double precision, boolean, numeric, numeric, smallint);
drop function if exists orders_private.rider_get_active_offers_owned();

drop table if exists public.delivery_offers cascade;
drop table if exists public.rider_presence cascade;
drop table if exists public.delivery_dispatch_config cascade;
drop table if exists public.delivery_zones cascade;

-- Verify objects are gone
do $$
begin
  if exists (select 1 from pg_proc where proname in ('order_dispatch_create_wave', 'rider_update_presence', 'rider_get_active_offers') and pronamespace = 'public'::regnamespace) then
    raise exception 'Proposal 015 public functions still present after drop';
  end if;
  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name in ('delivery_offers', 'rider_presence', 'delivery_dispatch_config', 'delivery_zones')) then
    raise exception 'Proposal 015 tables still present after drop';
  end if;
  raise notice 'PASS: rollback clean and verified';
end $$;

commit;

-- Re-apply Proposal 015
\i /tmp/015_dispatch_foundation.sql

-- Verify recovery
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'order_dispatch_create_wave' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_dispatch_create_wave missing after re-apply';
  end if;
  if not exists (select 1 from pg_proc where proname = 'rider_update_presence' and pronamespace = 'public'::regnamespace) then
    raise exception 'rider_update_presence missing after re-apply';
  end if;
  if not exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'delivery_offers') then
    raise exception 'delivery_offers missing after re-apply';
  end if;
  raise notice 'PASS: proposal 015 recovery verified';
end $$;
