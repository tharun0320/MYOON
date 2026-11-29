\set ON_ERROR_STOP on
begin;

-- Verify functions exist before drop
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'order_cancel' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_cancel missing before rollback';
  end if;
  if not exists (select 1 from pg_proc where proname = 'order_cancellation_review' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_cancellation_review missing before rollback';
  end if;
end $$;

-- Drop all Proposal 013 functions
drop function if exists public.order_cancel(uuid, text);
drop function if exists public.order_cancel_request(uuid, text);
drop function if exists public.order_cancellation_review(uuid, text, text);
drop function if exists public.order_cancel_by_seller(uuid, text);
drop function if exists orders_private.seller_cancel_order(uuid, text);
drop function if exists orders_private.review_cancellation_request(uuid, text, text);
drop function if exists orders_private.customer_cancel_order(uuid, text);
drop function if exists orders_private.apply_order_cancellation(uuid, text, uuid, text);

-- Verify functions are gone
do $$
begin
  if exists (select 1 from pg_proc where proname in ('order_cancel', 'order_cancel_request', 'order_cancellation_review', 'order_cancel_by_seller') and pronamespace = 'public'::regnamespace) then
    raise exception 'Proposal 013 public functions still present after drop';
  end if;
  if exists (select 1 from pg_proc where proname in ('customer_cancel_order', 'review_cancellation_request', 'seller_cancel_order', 'apply_order_cancellation') and pronamespace = 'orders_private'::regnamespace) then
    raise exception 'Proposal 013 private functions still present after drop';
  end if;
  raise notice 'PASS: rollback clean and verified';
end $$;

commit;

-- Re-apply Proposal 013
\i /tmp/013_order_cancellation.sql

-- Verify recovery
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'order_cancel' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_cancel missing after re-apply';
  end if;
  if not exists (select 1 from pg_proc where proname = 'order_cancellation_review' and pronamespace = 'public'::regnamespace) then
    raise exception 'order_cancellation_review missing after re-apply';
  end if;
  raise notice 'PASS: proposal 013 recovery verified';
end $$;
