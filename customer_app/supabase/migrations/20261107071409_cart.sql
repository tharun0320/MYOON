-- Myoon Cart (proposal 008). Applied to wearnow-customer-dev on 7 Nov 2026
-- with owner approval as version 20261107071409 (name: cart), after the
-- security review in docs/MYOON_CART_008_SECURITY_REVIEW.md. The statements
-- below are exactly what was applied (the original proposal header is kept).

-- PROPOSAL ONLY: isolated PostgreSQL 17 verification; NOT applied hosted.
-- Existing migrations 001-006 preserved. Proposal 007 is NOT a dependency.
-- Use one transaction when applying. No inventory reservation/catalog writes.
-- Public wrappers are INVOKER so product_details keeps caller catalog RLS.
-- Private DEFINER helpers are necessary because customers have no cart DML:
-- they enforce identity, ownership, limits and one per-user transaction lock.
-- No caller-supplied owner, price, stock or total determines commercial facts.

create schema cart_private;
revoke all on schema cart_private from public, anon, authenticated;
grant usage on schema cart_private to authenticated;

create table public.customer_carts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  store_id text not null references public.stores(id),
  created_at timestamptz not null default now(),
  unique (user_id,store_id),
  unique (id,user_id)
);
create table public.cart_lines (
  id uuid primary key default gen_random_uuid(),
  cart_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  offer_id text not null,
  product_id text not null,
  variant_id text,
  quantity integer not null check (quantity between 1 and 10),
  -- Warning baseline only. All totals use the current authoritative catalog.
  observed_price_paise bigint not null check (observed_price_paise > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (cart_id,user_id) references public.customer_carts(id,user_id) on delete cascade,
  foreign key (offer_id,product_id) references public.product_offers(id,product_id),
  foreign key (variant_id,product_id) references public.product_variants(id,product_id),
  unique nulls not distinct (cart_id,offer_id,variant_id)
);
create index cart_lines_owner_idx on public.cart_lines(user_id);
create table cart_private.requests (
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  payload_hash text not null,
  created_at timestamptz not null default now(),
  primary key (user_id,request_id)
);
alter table public.customer_carts enable row level security;
alter table public.cart_lines enable row level security;
alter table cart_private.requests enable row level security;
revoke all on public.customer_carts,public.cart_lines,cart_private.requests
  from public,anon,authenticated;
grant select on public.customer_carts,public.cart_lines to authenticated;
create policy customer_carts_read_own on public.customer_carts for select
  to authenticated using ((select auth.uid())=user_id);
create policy cart_lines_read_own on public.cart_lines for select
  to authenticated using ((select auth.uid())=user_id);
-- Requests deliberately have no client policy or table privileges.

create function cart_private.lock_owner() returns uuid
language plpgsql security definer set search_path='' as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Sign in to access your cart' using errcode='42501'; end if;
  -- Same row is locked by EVERY cart mutation, merge and snapshot; serializes
  -- even the first cart creation and all stores for this user. No hash collision.
  perform 1 from public.profiles p where p.id=v_user for update;
  if not found then raise exception 'Customer profile is unavailable' using errcode='42501'; end if;
  return v_user;
end $$;

-- Internal only. Reads catalog as owner, so explicitly repeats visibility checks.
-- Returns no product/review text. Public hydration separately runs under RLS.
create function cart_private.item_status(p_offer text,p_variant text,p_quantity integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare o record; v record; s record; v_issue text; v_state text := 'AVAILABLE';
  v_price bigint; v_original bigint; v_stock integer;
begin
  select x.*,p.is_active as product_active,st.status as store_status into o
    from public.product_offers x join public.products p on p.id=x.product_id
    join public.stores st on st.id=x.store_id where x.id=p_offer;
  if not found then
    return jsonb_build_object('availability','UNAVAILABLE','availability_issue','Offer is no longer available');
  end if;
  v_price := o.price_paise; v_original := o.original_price_paise;
  if not o.is_active or not o.product_active or o.store_status<>'approved' then
    v_state := 'UNAVAILABLE'; v_issue := 'Product or store is no longer available';
    v_price := null; v_original := null;
  elsif p_variant is null then
    if exists(select 1 from public.product_variants x where x.product_id=o.product_id) then
      v_state := 'UNAVAILABLE'; v_issue := 'Select an available product variant';
    elsif not o.in_stock then
      v_state := 'OUT_OF_STOCK'; v_issue := 'This item is out of stock';
    elsif p_quantity>1 then
      v_state := 'UNKNOWN'; v_issue := 'Only one unit is supported until the store verifies a numeric stock quantity';
    end if;
  else
    select x.* into v from public.product_variants x where x.id=p_variant and x.product_id=o.product_id;
    if not found or not v.is_active then
      v_state := 'UNAVAILABLE'; v_issue := 'Selected variant is no longer available';
    else
      select x.* into s from public.offer_variant_stock x
        where x.offer_id=p_offer and x.variant_id=p_variant and x.product_id=o.product_id;
      if not found then
        v_state := 'UNAVAILABLE'; v_issue := 'Selected variant is not offered by this store';
      else
        v_stock := s.stock_quantity;
        if s.price_paise is not null then v_price:=s.price_paise; v_original:=s.original_price_paise; end if;
        if not o.in_stock or not s.in_stock or s.stock_quantity=0 then
          v_state:='OUT_OF_STOCK'; v_issue:='This variant is out of stock';
        elsif s.stock_quantity is null then
          v_state:='UNKNOWN'; v_issue:='The store has not verified a stock quantity for this variant';
        elsif p_quantity>s.stock_quantity then
          v_state:='OUT_OF_STOCK'; v_issue:='Requested quantity exceeds current variant stock';
        end if;
      end if;
    end if;
  end if;
  return jsonb_build_object('product_id',o.product_id,'store_id',o.store_id,
    'unit_price_paise',v_price,'original_price_paise',v_original,'currency',o.currency,
    'stock_quantity',v_stock,'availability',v_state,'availability_issue',v_issue);
end $$;

create function cart_private.begin_request(p_user uuid,p_request uuid,p_payload jsonb)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_hash text := encode(sha256(convert_to(p_payload::text,'UTF8')),'hex'); v_old text;
begin
  if p_request is null then raise exception 'A request UUID is required' using errcode='22023'; end if;
  select r.payload_hash into v_old from cart_private.requests r
    where r.user_id=p_user and r.request_id=p_request;
  if found then
    if v_old<>v_hash then raise exception 'Request UUID was already used for different cart data' using errcode='22023'; end if;
    return false;
  end if;
  insert into cart_private.requests(user_id,request_id,payload_hash) values(p_user,p_request,v_hash);
  return true;
end $$;

create function cart_private.apply_line(p_user uuid,p_offer text,p_variant text,p_quantity integer,
  p_delta boolean,p_observed bigint default null,p_restore boolean default false)
returns void language plpgsql security definer set search_path='' as $$
declare v_cart uuid; v_old integer; v_new integer; v_status jsonb; v_product text; v_store text; v_old_observed bigint; v_old_store text;
begin
  if p_offer is null or char_length(p_offer)>64 or p_offer !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
     or (p_variant is not null and (char_length(p_variant)>64 or p_variant !~ '^[a-z0-9]+(-[a-z0-9]+)*$')) then
    raise exception 'Invalid offer or variant identity' using errcode='22023';
  end if;
  if p_quantity is null or p_quantity not between 1 and 10 then
    raise exception 'Cart quantity must be between 1 and 10' using errcode='22023';
  end if;
  select l.quantity,l.observed_price_paise,c.store_id into v_old,v_old_observed,v_old_store from public.cart_lines l
    join public.customer_carts c on c.id=l.cart_id and c.user_id=l.user_id
    where l.user_id=p_user and l.offer_id=p_offer and l.variant_id is not distinct from p_variant;
  -- Undo restores an absent line; it must not add a second delta when another
  -- device has already re-added it while the local remove/undo was in flight.
  if p_restore and v_old is not null then return; end if;
  v_new:=case when p_delta then coalesce(v_old,0)+p_quantity else p_quantity end;
  if v_new>10 then raise exception 'A cart line may contain at most 10 units' using errcode='22023'; end if;
  v_status:=cart_private.item_status(p_offer,p_variant,v_new);
  if v_old is not null and v_old_store is distinct from v_status->>'store_id' then
    raise exception 'The offer changed stores; remove the saved item before adding it again' using errcode='22023'; end if;
  -- Reductions of existing stale lines remain possible; increases require stock.
  if v_status->>'availability'<>'AVAILABLE' and (v_old is null or v_new>v_old) then
    raise exception '%',v_status->>'availability_issue' using errcode='22023';
  end if;
  v_product:=v_status->>'product_id'; v_store:=v_status->>'store_id';
  if v_old is null and (select count(*) from public.cart_lines l where l.user_id=p_user)>=50 then
    raise exception 'Your saved carts may contain at most 50 distinct items' using errcode='22023';
  end if;
  insert into public.customer_carts(user_id,store_id) values(p_user,v_store)
    on conflict(user_id,store_id) do nothing;
  select c.id into v_cart from public.customer_carts c where c.user_id=p_user and c.store_id=v_store;
  insert into public.cart_lines(cart_id,user_id,offer_id,product_id,variant_id,quantity,observed_price_paise)
    values(v_cart,p_user,p_offer,v_product,p_variant,v_new,
      coalesce(v_old_observed,p_observed,(v_status->>'unit_price_paise')::bigint))
    on conflict(cart_id,offer_id,variant_id) do update set quantity=excluded.quantity,updated_at=now();
end $$;

create function cart_private.mutate(p_operation text,p_request_id uuid,p_offer_id text,
  p_variant_id text,p_quantity integer,p_store_id text)
returns void language plpgsql security definer set search_path='' as $$
declare v_user uuid:=cart_private.lock_owner(); v_status jsonb; v_quantity integer;
begin
  if p_operation is null or p_operation not in ('add','set_quantity','remove','clear_store','refresh','restore') then
    raise exception 'Unknown cart operation' using errcode='22023'; end if;
  if not cart_private.begin_request(v_user,p_request_id,jsonb_build_object('operation',p_operation,
    'offer_id',p_offer_id,'variant_id',p_variant_id,'quantity',p_quantity,'store_id',p_store_id)) then return; end if;
  if p_operation='clear_store' then
    if p_store_id is null or char_length(p_store_id)>64 or p_store_id !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
       or p_offer_id is not null or p_variant_id is not null or p_quantity is not null then
      raise exception 'Clear requires only a valid store identity' using errcode='22023'; end if;
    delete from public.customer_carts c where c.user_id=v_user and c.store_id=p_store_id;
  else
    if p_store_id is not null then raise exception 'Store is determined by the offer' using errcode='22023'; end if;
    if p_operation in ('remove','refresh') then
      if p_offer_id is null or char_length(p_offer_id)>64 or p_offer_id !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
        or p_quantity is not null or (p_variant_id is not null and (char_length(p_variant_id)>64
        or p_variant_id !~ '^[a-z0-9]+(-[a-z0-9]+)*$')) then
        raise exception 'Remove or refresh requires only a valid offer and optional variant' using errcode='22023'; end if;
      if p_operation='remove' then
        delete from public.cart_lines l where l.user_id=v_user and l.offer_id=p_offer_id
          and l.variant_id is not distinct from p_variant_id;
      else
        select l.quantity into v_quantity from public.cart_lines l where l.user_id=v_user
          and l.offer_id=p_offer_id and l.variant_id is not distinct from p_variant_id;
        if found then
          v_status:=cart_private.item_status(p_offer_id,p_variant_id,v_quantity);
          if v_status->>'unit_price_paise' is null then
            raise exception '%',v_status->>'availability_issue' using errcode='22023'; end if;
          update public.cart_lines l set observed_price_paise=(v_status->>'unit_price_paise')::bigint,updated_at=now()
            where l.user_id=v_user and l.offer_id=p_offer_id and l.variant_id is not distinct from p_variant_id;
        end if;
      end if;
    else
      perform cart_private.apply_line(v_user,p_offer_id,p_variant_id,p_quantity,p_operation='add',null,p_operation='restore');
    end if;
  end if;
end $$;

create function cart_private.merge_guest(p_request_id uuid,p_items jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare v_user uuid:=cart_private.lock_owner(); x jsonb; v_observed bigint;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' then
    raise exception 'Guest cart must be an array' using errcode='22023'; end if;
  if jsonb_array_length(p_items)>50 then raise exception 'Guest cart may contain at most 50 lines' using errcode='22023'; end if;
  if not cart_private.begin_request(v_user,p_request_id,jsonb_build_object('operation','merge_guest','items',p_items)) then return; end if;
  for x in select value from jsonb_array_elements(p_items) loop
    if jsonb_typeof(x)<>'object' or x - array['offer_id','variant_id','quantity','observed_price_paise'] <> '{}'::jsonb
      or jsonb_typeof(x->'offer_id') is distinct from 'string'
      or jsonb_typeof(x->'quantity') is distinct from 'number'
      or x->>'quantity' !~ '^[0-9]{1,2}$'
      or (x ? 'variant_id' and jsonb_typeof(x->'variant_id') not in ('string','null')) then
      raise exception 'Invalid guest cart line; expected offer_id, optional variant_id, and integer quantity' using errcode='22023'; end if;
    v_observed:=null;
    if x ? 'observed_price_paise' and jsonb_typeof(x->'observed_price_paise')<>'null' then
      if jsonb_typeof(x->'observed_price_paise')<>'number' or x->>'observed_price_paise' !~ '^[0-9]{1,15}$'
        or (x->>'observed_price_paise')::bigint<1 then
        raise exception 'Invalid observed price warning baseline' using errcode='22023'; end if;
      v_observed:=(x->>'observed_price_paise')::bigint;
    end if;
    perform cart_private.apply_line(v_user,x->>'offer_id',x->>'variant_id',(x->>'quantity')::integer,true,v_observed);
  end loop;
  -- Any exception rolls back the request marker AND ALL prior guest lines.
end $$;

create function cart_private.snapshot(p_store_id text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=cart_private.lock_owner(); v_lines jsonb;
begin
  if p_store_id is not null and (char_length(p_store_id)>64 or p_store_id !~ '^[a-z0-9]+(-[a-z0-9]+)*$') then
    raise exception 'Invalid store identity' using errcode='22023'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('offer_id',l.offer_id,'product_id',l.product_id,
    'store_id',c.store_id,'variant_id',l.variant_id,'quantity',l.quantity,
    'observed_price_paise',l.observed_price_paise,
    'price_changed',(s.value->>'unit_price_paise')::bigint is distinct from l.observed_price_paise)
    || s.value order by l.created_at,l.offer_id,l.variant_id nulls first),'[]'::jsonb)
    into v_lines from public.cart_lines l join public.customer_carts c on c.id=l.cart_id and c.user_id=l.user_id
    cross join lateral (select cart_private.item_status(l.offer_id,l.variant_id,l.quantity) as value) raw
    cross join lateral (select case when raw.value->>'store_id' is distinct from c.store_id
      then raw.value || jsonb_build_object('store_id',c.store_id,'availability','UNAVAILABLE',
        'availability_issue','This offer is no longer available at the saved store',
        'unit_price_paise',null,'original_price_paise',null,'stock_quantity',null)
      else raw.value end as value) s
    where l.user_id=v_user and (p_store_id is null or c.store_id=p_store_id);
  return jsonb_build_object('lines',v_lines,'line_count',jsonb_array_length(v_lines),
    'total_quantity',coalesce((select sum((x->>'quantity')::integer) from jsonb_array_elements(v_lines) x),0),
    'validation_passed',jsonb_array_length(v_lines)>0 and not exists(select 1 from jsonb_array_elements(v_lines) x
      where x->>'availability'<>'AVAILABLE' or (x->>'price_changed')::boolean),'can_checkout',false);
end $$;

create function public.cart_get() returns jsonb
language plpgsql security invoker set search_path='' as $$
declare result jsonb:=cart_private.snapshot(); v_lines jsonb;
begin
  select coalesce(jsonb_agg(x || jsonb_build_object('product_details',case
    when details.value#>>'{offer,id}'=x->>'offer_id'
      and details.value#>>'{offer,storeId}'=x->>'store_id' then details.value end)
    order by n),'[]'::jsonb) into v_lines
    from jsonb_array_elements(result->'lines') with ordinality a(x,n)
    cross join lateral (select public.get_product_details(x->>'product_id',x->>'store_id') as value) details;
  return jsonb_set(result,'{lines}',v_lines);
end $$;
create function public.cart_mutate(p_operation text,p_request_id uuid,p_offer_id text default null,
  p_variant_id text default null,p_quantity integer default null,p_store_id text default null)
returns jsonb language plpgsql security invoker set search_path='' as $$
begin
  perform cart_private.mutate(p_operation,p_request_id,p_offer_id,p_variant_id,p_quantity,p_store_id);
  return public.cart_get();
end $$;
create function public.cart_merge_guest(p_request_id uuid,p_items jsonb)
returns jsonb language plpgsql security invoker set search_path='' as $$
begin
  perform cart_private.merge_guest(p_request_id,p_items);
  return public.cart_get() || jsonb_build_object('merged',true);
end $$;
create function public.cart_validate(p_store_id text)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare result jsonb; v_lines jsonb;
begin
  if p_store_id is null then raise exception 'Select one store for cart validation' using errcode='22023'; end if;
  -- Hydrate with caller privileges, then filter; snapshot already revalidates stock.
  result:=public.cart_get();
  select coalesce(jsonb_agg(x order by n),'[]'::jsonb) into v_lines
    from jsonb_array_elements(result->'lines') with ordinality a(x,n) where x->>'store_id'=p_store_id;
  result:=cart_private.snapshot(p_store_id);
  return jsonb_set(result,'{lines}',v_lines);
end $$;

-- Every helper's default PUBLIC grant is removed, including internal-only ones.
revoke all on all functions in schema cart_private from public,anon,authenticated;
grant execute on function cart_private.snapshot(text),
  cart_private.mutate(text,uuid,text,text,integer,text),cart_private.merge_guest(uuid,jsonb)
  to authenticated;
revoke all on function public.cart_get(),public.cart_mutate(text,uuid,text,text,integer,text),
  public.cart_merge_guest(uuid,jsonb),public.cart_validate(text) from public,anon,authenticated;
grant execute on function public.cart_get(),public.cart_mutate(text,uuid,text,text,integer,text),
  public.cart_merge_guest(uuid,jsonb),public.cart_validate(text) to authenticated;

-- Manual rollback AFTER exporting cart data and disabling the Flutter live gate:
-- drop function public.cart_validate(text),public.cart_merge_guest(uuid,jsonb),
--   public.cart_mutate(text,uuid,text,text,integer,text),public.cart_get();
-- drop schema cart_private cascade; -- exclusively proposal008-owned objects
-- drop table public.cart_lines,public.customer_carts;
-- No 001-006 object is dropped/altered. Request log retention is indefinite until
-- an approved archival strategy preserves retry safety; never TTL-delete blindly.
-- Offer/variant/store FK RESTRICT preserves stale cart lines on soft-deactivation
-- and blocks silent destruction on admin hard-delete; explicit cleanup is required.
