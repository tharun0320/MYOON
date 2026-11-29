-- ============================================================================
-- MYOON Checkout Stage 2 — Proposal 010 Rollback Test
-- 
-- Verifies that all Proposal 010 schema objects, tables, functions, and policies
-- can be dropped transactionally without orphaned source triggers. ROLLBACK
-- restores010; this is not a committed teardown/reapply or hosted rollback.
-- ============================================================================

\set ON_ERROR_STOP on
\o /dev/null
begin;

-- Drop RPC functions
drop function if exists public.checkout_quote_status(uuid);
drop function if exists public.checkout_quote(text, uuid, uuid);

-- Drop tables
drop table if exists public.checkout_quote_lines cascade;
drop table if exists public.checkout_quotes cascade;
drop table if exists public.product_tax_classifications cascade;
drop table if exists public.hsn_rate_rules cascade;
drop table if exists public.store_tax_profiles cascade;
drop table if exists public.store_serviceable_pincodes cascade;
drop table if exists public.store_delivery_zones cascade;
drop table if exists public.store_delivery_policies cascade;

-- Drop schema and private helpers
drop schema if exists checkout_private cascade;

-- Verify Proposal 010 objects are gone and baseline tables remain intact
do $$
begin
  if to_regclass('public.checkout_quotes') is not null or to_regnamespace('checkout_private') is not null then
    raise exception 'FAIL: rollback incomplete';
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
  if exists(select 1 from pg_trigger where tgname like 'checkout_revision_%' and not tgisinternal) then
    raise exception 'FAIL: proposal source triggers remain after private schema drop';
  end if;
  raise notice 'PASS: rollback removes all010 source revision triggers';
  raise notice 'PASS: rollback clean and verified';
end $$;

rollback;

do $$
begin
  if to_regclass('public.checkout_quotes') is null or to_regprocedure('public.checkout_quote(text,uuid,uuid)') is null then
    raise exception 'FAIL: recovery incomplete';
  end if;
  if to_regclass('checkout_private.dependency_revisions') is null or
     (select count(*) from pg_trigger where tgname like 'checkout_revision_%' and not tgisinternal)<>14 then
    raise exception 'FAIL: rollback did not restore revision table and14 source triggers';
  end if;
  raise notice 'PASS: rollback restores private revisions and14 source triggers';
  raise notice 'PASS: rollback transaction restored proposal 010';
end $$;
