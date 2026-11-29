-- ============================================================================
-- MYOON Orders: Customer-Only Order Details (Proposal 023)
--
-- STATUS: LOCAL PROPOSAL ONLY. Not a hosted migration. Not applied anywhere.
-- Hosted use requires a separate, explicit owner approval.
--
-- Problem: public.order_details (Proposal 012) returns an order when the caller
-- is its customer OR staff of its store OR an active admin. That is correct for
-- seller/admin tools, but the Customer App must only ever show orders owned by
-- auth.uid(); the payload carries no user_id, so the app cannot filter itself.
--
-- Change: one additive read-only RPC, public.customer_order_details(uuid), with
-- the identical payload ({"order": <format_order> | null}) restricted to
-- user_id = auth.uid(). Nothing existing is altered:
--   * public.order_details / orders_list and their private definers: unchanged
--     (seller and admin authorization are not weakened).
--   * orders_private.format_order: reused, not redefined.
--   * Proposals 011–020 and the orders_stage3_v1 bundle hashes: unchanged.
--
-- Depends on: 011–020 (orders_private schema, public.orders, format_order).
-- Independent of 021/022 (format_order already passes payment fields through).
-- Re-runnable: create or replace only; no table, data or grant on other objects.
-- ============================================================================

do $guard$
begin
  if to_regnamespace('orders_private') is null
     or to_regclass('public.orders') is null
     or to_regprocedure('orders_private.format_order(public.orders)') is null
     or to_regprocedure('public.order_details(uuid)') is null then
    raise exception 'Proposal 023 requires Orders Proposals 011-020 to be applied first';
  end if;
end
$guard$;

-- ----------------------------------------------------------------------------
-- 1. Private definer: owner-only lookup
-- ----------------------------------------------------------------------------
create or replace function orders_private.customer_order_details_owned(
  p_order_id uuid
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_order public.orders%rowtype;
begin
  if v_user is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;

  if p_order_id is null then
    return jsonb_build_object('order', null);
  end if;

  -- Customer ownership only. Store-staff and admin roles grant nothing here.
  select * into v_order
  from public.orders
  where id = p_order_id
    and user_id = v_user;

  -- Foreign and non-existent orders are indistinguishable (no existence oracle).
  if not found then
    return jsonb_build_object('order', null);
  end if;

  return jsonb_build_object('order', orders_private.format_order(v_order));
end;
$$;

revoke all on function orders_private.customer_order_details_owned(uuid) from public, anon, authenticated;
grant execute on function orders_private.customer_order_details_owned(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Public invoker wrapper (same pattern as 012)
-- ----------------------------------------------------------------------------
create or replace function public.customer_order_details(
  p_order_id uuid
) returns jsonb language sql stable security invoker set search_path = '' as $$
  select orders_private.customer_order_details_owned(p_order_id);
$$;

revoke all on function public.customer_order_details(uuid) from public, anon, authenticated;
grant execute on function public.customer_order_details(uuid) to authenticated;

-- Rollback (separate approval; safe at any time, no data involved):
--   drop function if exists public.customer_order_details(uuid);
--   drop function if exists orders_private.customer_order_details_owned(uuid);
