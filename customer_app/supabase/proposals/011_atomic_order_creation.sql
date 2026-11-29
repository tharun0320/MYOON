-- LOCAL PROPOSAL ONLY: Sprint B Step 3, apply after unchanged 010 + 011.
-- No Flutter activation, delivery assignment, collection or status progression.
create table orders_private.cod_permissions (
 store_id text primary key references public.stores(id),
 enabled boolean not null default false
);
alter table orders_private.cod_permissions enable row level security;
revoke all on orders_private.cod_permissions from public,anon,authenticated;
create table orders_private.creation_receipts (
 order_id uuid primary key references public.orders(id),
 quote_snapshot jsonb not null,
 line_snapshots jsonb not null,
 delivery_policy_snapshot jsonb not null,
 tax_profile_snapshot jsonb not null
);
alter table orders_private.creation_receipts enable row level security;
revoke all on orders_private.creation_receipts from public,anon,authenticated;
create trigger creation_receipts_immutable before update or delete on orders_private.creation_receipts
for each row execute function orders_private.prevent_item_tampering();

create function orders_private.create_cod_order(p_quote_id uuid,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); q public.checkout_quotes%rowtype; existing public.orders%rowtype;
 a public.customer_addresses%rowtype; s public.stores%rowtype;
 x record; stock integer; fresh jsonb; checked jsonb; oid uuid:=gen_random_uuid(); n integer;
begin
 if u is null then raise exception 'Sign in required' using errcode='42501'; end if;
 if p_request_id is null or p_quote_id is null then raise exception 'Quote and request UUID required' using errcode='22023'; end if;
 -- Stable lock order BEFORE owner/revision/source row locks. Conservative local
 -- implementation serializes allocation and catalog/config changes, not readers.
 -- Do not compose this RPC after other lock-taking RPCs in one outer transaction.
 lock table public.hsn_rate_rules,public.offer_variant_stock,public.product_offers,
 public.product_tax_classifications,public.product_variants,public.products,
 public.store_delivery_policies,public.store_delivery_zones,public.store_serviceable_pincodes,
 public.store_tax_profiles,public.stores,orders_private.cod_permissions in share row exclusive mode;
 u:=checkout_private.lock_owner();
 select * into existing from public.orders where user_id=u and request_id=p_request_id;
 if found then
   if existing.quote_id<>p_quote_id then raise exception 'Request UUID already bound to a different quote' using errcode='22023'; end if;
   return jsonb_build_object('status','ORDER_CREATED','order_id',existing.id,'order_reference',existing.order_reference,'total_payable_paise',existing.total_payable_paise,'payment_method','cash_on_delivery');
 end if;
 select * into q from public.checkout_quotes where id=p_quote_id and user_id=u for update;
 if not found then raise exception 'Quote unavailable' using errcode='42501'; end if;
 if exists(select 1 from public.orders where quote_id=q.id) then raise exception 'Quote already consumed' using errcode='22023'; end if;
 if q.status<>'READY' or q.superseded_at is not null or q.expires_at<=clock_timestamp() then
   raise exception 'Quote not current and READY' using errcode='22023'; end if;
 if not exists(select 1 from orders_private.cod_permissions where store_id=q.store_id and enabled) then
   raise exception 'COD not configured for this store' using errcode='22023'; end if;
 select * into a from public.customer_addresses where id=q.address_id and user_id=u for share;
 if not found then raise exception 'Address unavailable' using errcode='22023'; end if;
 perform 1 from public.customer_carts where user_id=u and store_id=q.store_id order by id for update;
 perform 1 from public.cart_lines where user_id=u and cart_id in
   (select id from public.customer_carts where user_id=u and store_id=q.store_id) order by id for update;
 checked:=checkout_private.status_owned(q.id);
 if checked->>'status' is distinct from 'READY' then raise exception 'Quote revalidation failed' using errcode='22023'; end if;
 -- Re-evaluate current-date delivery, tax and pricing with 010's actual
 -- implementation. Roll back ONLY its temporary quote issuance in a subtransaction;
 -- PL/pgSQL variables retain the evaluation result after the deliberate exception.
 begin
   fresh:=checkout_private.quote_owned(q.store_id,q.address_id,gen_random_uuid());
   raise exception 'rollback evaluation-only issuance' using errcode='PZ010';
 exception when sqlstate 'PZ010' then null;
 end;
 if fresh->>'status' is distinct from 'READY' or fresh->'pricing' is distinct from q.quote_payload->'pricing'
    or fresh->'lines' is distinct from q.quote_payload->'lines' then
   raise exception 'Quote no longer matches checkout' using errcode='22023'; end if;
 select * into s from public.stores where id=q.store_id;
 -- Defend against internal row/payload inconsistency, not just client tampering.
 for x in select key,value from jsonb_each(fresh->'pricing') loop
   if to_jsonb(q) ? x.key and (to_jsonb(q)->x.key) is distinct from x.value then
     raise exception 'Quote financial snapshot mismatch' using errcode='22023';
   end if;
 end loop;
 if (select jsonb_agg(v order by v::text) from (
       select to_jsonb(l)-'id'-'quote_id'-'created_at' v from public.checkout_quote_lines l where quote_id=q.id) a)
    is distinct from (select jsonb_agg(v order by v::text) from jsonb_array_elements(fresh->'lines') a(v)) then
   raise exception 'Quote line snapshot mismatch' using errcode='22023';
 end if;
 n:=0;
 for x in select * from public.checkout_quote_lines where quote_id=q.id order by offer_id,variant_id nulls first,id loop
   n:=n+1;
   if x.variant_id is null then
     select stock_quantity into stock from public.product_offers where id=x.offer_id and product_id=x.product_id and store_id=q.store_id for update;
   else
     perform 1 from public.product_offers where id=x.offer_id and store_id=q.store_id and product_id=x.product_id for update;
     if not found then raise exception 'Offer unavailable' using errcode='22023'; end if;
     select stock_quantity into stock from public.offer_variant_stock where offer_id=x.offer_id and product_id=x.product_id and variant_id=x.variant_id for update;
   end if;
   if not found or stock is null or stock<x.quantity then raise exception 'Verified numeric inventory required' using errcode='22023'; end if;
 end loop;
 if n=0 or q.expires_at<=clock_timestamp() then raise exception 'Empty or expired quote' using errcode='22023'; end if;
 insert into public.orders(id,order_reference,user_id,store_id,quote_id,request_id,
 store_name,store_address,recipient_name,contact_mobile,address_line1,address_line2,city,state,postal_code,
 subtotal_paise,delivery_fee_paise,tax_paise,cgst_paise,sgst_paise,igst_paise,is_interstate,total_payable_paise)
 values(oid,'MY-'||to_char(clock_timestamp(),'YYYYMMDD')||'-'||upper(substr(replace(oid::text,'-',''),1,8)),u,q.store_id,q.id,p_request_id,
 s.name,s.address,a.recipient_name,a.contact_mobile,a.line1,a.line2,a.city,a.state,a.postal_code,
 q.subtotal_paise,q.delivery_fee_paise,q.tax_included_in_subtotal_paise+q.added_goods_tax_paise+q.delivery_tax_paise,
 q.cgst_paise+q.delivery_cgst_paise,q.sgst_paise+q.delivery_sgst_paise,q.igst_paise+q.delivery_igst_paise,q.is_interstate,q.total_payable_paise);
 insert into orders_private.creation_receipts
 select oid,to_jsonb(q),coalesce((select jsonb_agg(to_jsonb(l) order by offer_id,variant_id nulls first,id) from public.checkout_quote_lines l where quote_id=q.id),'[]'::jsonb),
 (select to_jsonb(p) from public.store_delivery_policies p where id=q.policy_id),
 (select to_jsonb(t) from public.store_tax_profiles t where id=q.tax_profile_id);
 for x in select l.*,p.name,p.image_url,v.size_label,v.color_name from public.checkout_quote_lines l
 join public.products p on p.id=l.product_id left join public.product_variants v on v.id=l.variant_id
 where quote_id=q.id order by offer_id,variant_id nulls first,l.id loop
   insert into public.order_items(order_id,product_id,variant_id,offer_id,product_name,variant_size,variant_color,image_url,hsn_code,
    quantity,unit_price_paise,line_total_paise,tax_paise,cgst_paise,sgst_paise,igst_paise)
   values(oid,x.product_id,x.variant_id,x.offer_id,x.name,x.size_label,x.color_name,x.image_url,x.hsn_code,
    x.quantity,x.unit_price_paise,x.line_total_paise,x.tax_paise,x.cgst_paise,x.sgst_paise,x.igst_paise);
   if x.variant_id is null then
     update public.product_offers set stock_quantity=stock_quantity-x.quantity,in_stock=(stock_quantity-x.quantity>0) where id=x.offer_id and stock_quantity>=x.quantity;
   else
     update public.offer_variant_stock set stock_quantity=stock_quantity-x.quantity,in_stock=(stock_quantity-x.quantity>0) where offer_id=x.offer_id and variant_id=x.variant_id and stock_quantity>=x.quantity;
   end if;
   if not found then raise exception 'Inventory changed' using errcode='40001'; end if;
 end loop;
 insert into public.order_payments(order_id,amount_paise) values(oid,q.total_payable_paise);
 insert into public.order_status_events(order_id,to_status,actor_type,actor_id) values(oid,'placed','customer',u);
 delete from public.cart_lines where user_id=u and cart_id in(select id from public.customer_carts where user_id=u and store_id=q.store_id);
 delete from public.customer_carts where user_id=u and store_id=q.store_id;
 update public.checkout_quotes set superseded_at=clock_timestamp(),reason_code='ORDER_CREATED' where id=q.id;
 return jsonb_build_object('status','ORDER_CREATED','order_id',oid,'order_reference',(select order_reference from public.orders where id=oid),'total_payable_paise',q.total_payable_paise,'payment_method','cash_on_delivery');
end $$;
revoke all on function orders_private.create_cod_order(uuid,uuid) from public,anon,authenticated;
grant execute on function orders_private.create_cod_order(uuid,uuid) to authenticated;
create function public.order_create_cod(p_quote_id uuid,p_request_id uuid) returns jsonb
language sql security invoker set search_path='' as $$
 select orders_private.create_cod_order(p_quote_id,p_request_id);
$$;
revoke all on function public.order_create_cod(uuid,uuid) from public,anon,authenticated;
grant execute on function public.order_create_cod(uuid,uuid) to authenticated;
