-- DISPOSABLE LOCAL DATABASE ONLY. Migrations 001-006, then proposal 008.
\set ON_ERROR_STOP on
\o /dev/null
begin;
create function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', label; end if;
  raise notice 'PASS: %', label;
end $$;
create function pg_temp.rejects(stmt text, code text default '22023') returns boolean
language plpgsql as $$
begin execute stmt; return false;
exception when others then return sqlstate = code;
end $$;
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-000000000ca1','cart-a@local.invalid'),
 ('00000000-0000-0000-0000-000000000cb1','cart-b@local.invalid');
insert into public.stores(id,name,status) values
 ('cart-store-a','LOCAL CART FIXTURE A','approved'),
 ('cart-store-b','LOCAL CART FIXTURE B','approved');
insert into public.products(id,name) values
 ('cart-product','LOCAL CART FIXTURE'),('cart-plain','LOCAL NO VARIANT'),
 ('cart-other','LOCAL OTHER VARIANT');
insert into public.product_offers(id,product_id,store_id,price_paise,in_stock) values
 ('cart-offer-a','cart-product','cart-store-a',10001,true),
 ('cart-offer-b','cart-product','cart-store-b',12001,true),
 ('cart-plain-offer','cart-plain','cart-store-a',12345,true),
 ('cart-other-offer','cart-other','cart-store-a',15000,true);
insert into public.product_variants(id,product_id,size_label) values
 ('cart-size-m','cart-product','M'),('cart-size-l','cart-product','L'),
 ('cart-size-unknown','cart-product','XL'),('cart-other-size','cart-other','S');
insert into public.offer_variant_stock(offer_id,product_id,variant_id,in_stock,stock_quantity,price_paise) values
 ('cart-offer-a','cart-product','cart-size-m',true,10,11001),
 ('cart-offer-a','cart-product','cart-size-l',false,0,null),
 ('cart-offer-a','cart-product','cart-size-unknown',true,null,null),
 ('cart-offer-b','cart-product','cart-size-m',true,3,null);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000ca1',true);
select pg_temp.check(public.cart_get()->>'line_count' = '0','empty authenticated cart');
select public.cart_mutate('add','10000000-0000-0000-0000-000000000001','cart-offer-a','cart-size-m',2);
select pg_temp.check(public.cart_get()#>>'{lines,0,quantity}' = '2','add variant quantity');
select pg_temp.check(public.cart_get()#>>'{lines,0,unit_price_paise}' = '11001','server variant price authoritative');
select pg_temp.check(public.cart_get()#>>'{lines,0,product_details,offer,id}' = 'cart-offer-a','RLS-safe product details hydration');
select public.cart_mutate('restore',gen_random_uuid(),'cart-offer-a','cart-size-m',5);
select pg_temp.check(public.cart_get()#>>'{lines,0,quantity}'='2','Undo does not increment an already restored line');
select public.cart_mutate('remove',gen_random_uuid(),'cart-offer-a','cart-size-m');
select public.cart_mutate('restore','80000000-0000-0000-0000-000000000001','cart-offer-a','cart-size-m',2);
select public.cart_mutate('restore','80000000-0000-0000-0000-000000000001','cart-offer-a','cart-size-m',2);
select pg_temp.check(public.cart_get()#>>'{lines,0,quantity}'='2','Undo restores an absent line exactly once');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('restore',gen_random_uuid(),'cart-offer-a','cart-size-m',11)$q$),'Undo quantity still strictly bounded');
select public.cart_mutate('add','10000000-0000-0000-0000-000000000001','cart-offer-a','cart-size-m',2);
select pg_temp.check(public.cart_get()#>>'{lines,0,quantity}' = '2','same request retry never adds twice');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add','10000000-0000-0000-0000-000000000001','cart-offer-a','cart-size-m',3)$q$),'request UUID payload mismatch rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-a','cart-size-m',0)$q$),'zero quantity rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-a','cart-size-m',11)$q$),'quantity above ten rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-a',null,1)$q$),'variant required for variant product');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-a','cart-other-size',1)$q$),'variant of different product rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-a','cart-size-l',1)$q$),'out of stock rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-a','cart-size-unknown',1)$q$),'unknown variant quantity rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-offer-b','cart-size-m',4)$q$),'numeric stock enforced');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-other-offer','cart-other-size',1)$q$),'variant not offered by store rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-plain-offer","variant_id":null,"quantity":1},{"offer_id":"cart-plain-offer","quantity":1}]')$q$),'duplicate nonvariant merge uses null-equal identity and stock limit');
select pg_temp.check(public.cart_get()->>'line_count'='1','failed duplicate nonvariant merge leaves no line');
select public.cart_mutate('add',gen_random_uuid(),'cart-plain-offer',null,1);
select pg_temp.check((select count(*)=1 from public.cart_lines where variant_id is null),'nonvariant retains nullable identity');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('add',gen_random_uuid(),'cart-plain-offer',null,1)$q$),'nonnumeric offer stock permits only one unit');
select pg_temp.check(public.cart_get()#>>'{lines,1,stock_quantity}' is null,'no invented numeric stock');
select public.cart_mutate('add',gen_random_uuid(),'cart-offer-b','cart-size-m',1);
select pg_temp.check(public.cart_get()->>'line_count'='3','multiple store carts preserved');
select pg_temp.check(public.cart_validate('cart-store-b')->>'line_count'='1','validation scoped to one store');
select pg_temp.check(public.cart_validate('cart-store-b')->>'can_checkout'='false','checkout remains unavailable');
select pg_temp.check(pg_temp.rejects($q$insert into public.cart_lines(cart_id,user_id,offer_id,product_id,quantity,observed_price_paise) select id,user_id,'cart-plain-offer','cart-plain',1,1 from public.customer_carts limit 1$q$,'42501'),'raw INSERT blocked');
select pg_temp.check(pg_temp.rejects($q$update public.cart_lines set quantity=10$q$,'42501'),'raw UPDATE blocked');
select pg_temp.check(pg_temp.rejects($q$delete from public.cart_lines$q$,'42501'),'raw DELETE blocked');
select pg_temp.check(pg_temp.rejects($q$update public.customer_carts set user_id='00000000-0000-0000-0000-000000000cb1'$q$,'42501'),'cart ownership cannot be reassigned');
select pg_temp.check(pg_temp.rejects($q$select * from cart_private.requests$q$,'42501'),'request history not directly accessible');
select pg_temp.check(pg_temp.rejects($q$select cart_private.apply_line('00000000-0000-0000-0000-000000000cb1','cart-plain-offer',null,1,true)$q$,'42501'),'internal owner-parameter helper not executable');
select pg_temp.check(pg_temp.rejects($q$update public.product_offers set price_paise=1$q$,'42501'),'catalog writes remain denied');
select pg_temp.check(pg_temp.rejects($q$update public.offer_variant_stock set stock_quantity=100$q$,'42501'),'inventory writes remain denied');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000cb1',true);
select pg_temp.check(public.cart_get()->>'line_count'='0','second user RPC isolation');
select pg_temp.check((select count(*)=0 from public.cart_lines),'second user table RLS isolation');
select public.cart_mutate('add','10000000-0000-0000-0000-000000000001','cart-offer-a','cart-size-m',1);
select pg_temp.check(public.cart_get()->>'total_quantity'='1','request IDs scoped per customer');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest('70000000-0000-0000-0000-000000000001','[{"offer_id":"cart-plain-offer","quantity":2}]')$q$),'failed guest request rejected without marker');
select public.cart_merge_guest('70000000-0000-0000-0000-000000000001','[{"offer_id":"cart-plain-offer","quantity":1,"observed_price_paise":1}]');
select pg_temp.check(public.cart_get()#>>'{lines,1,unit_price_paise}'='12345','guest price never overrides current server price');
select pg_temp.check(public.cart_get()#>>'{lines,1,price_changed}'='true','guest observed price retained solely as warning');
select pg_temp.check(public.cart_get()->>'line_count'='2','failed request can recover without poisoned marker');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000ca1',true);
select public.cart_merge_guest('20000000-0000-0000-0000-000000000001',
 '[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1,"observed_price_paise":1},{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1}]');
select pg_temp.check((select quantity=4 from public.cart_lines where offer_id='cart-offer-a'),'duplicate guest lines summed into one');
select public.cart_merge_guest('20000000-0000-0000-0000-000000000001',
 '[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1,"observed_price_paise":1},{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1}]');
select pg_temp.check((select quantity=4 from public.cart_lines where offer_id='cart-offer-a'),'guest merge retry idempotent');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1},{"offer_id":"cart-offer-a","variant_id":"cart-size-l","quantity":1}]')$q$),'merge rejects unavailable item atomically');
select pg_temp.check((select quantity=4 from public.cart_lines where offer_id='cart-offer-a'),'failed merge did not partially increment first item');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":7}]')$q$),'merge enforces aggregate line quantity');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1,"price_paise":1}]')$q$),'untrusted extra commercial fields rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1.5}]')$q$),'fractional guest quantity rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'null')$q$),'JSON null guest payload rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),(select jsonb_agg(jsonb_build_object('offer_id','cart-offer-a','variant_id','cart-size-m','quantity',1)) from generate_series(1,51)))$q$),'guest payload fifty-line input limit enforced');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-offer-a","variant_id":42,"quantity":1}]')$q$),'nontext variant rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_merge_guest(gen_random_uuid(),'[{"offer_id":"cart-offer-a","variant_id":"cart-size-m","quantity":1,"observed_price_paise":-1}]')$q$),'invalid warning price rejected');
reset role;
update public.offer_variant_stock set price_paise=11999 where offer_id='cart-offer-a' and variant_id='cart-size-m';
insert into public.reviews(author_id,product_id,rating,status,body) values
 ('00000000-0000-0000-0000-000000000ca1','cart-product',1,'pending','PRIVATE UNPUBLISHED FIXTURE');
set local role authenticated;
select pg_temp.check((public.cart_get()#>>'{lines,0,unit_price_paise}')='11999','get revalidates current price');
select pg_temp.check((public.cart_get()#>>'{lines,0,price_changed}')='true','price changes warned');
select pg_temp.check(public.cart_validate('cart-store-a')->>'validation_passed'='false','unaccepted price change blocks cart validation');
select public.cart_mutate('set_quantity',gen_random_uuid(),'cart-offer-a','cart-size-m',4);
select pg_temp.check(public.cart_get()#>>'{lines,0,price_changed}'='true','quantity operation preserves price warning');
select public.cart_mutate('refresh',gen_random_uuid(),'cart-offer-a','cart-size-m');
select pg_temp.check(public.cart_get()#>>'{lines,0,price_changed}'='false','explicit refresh accepts authoritative current price');
select pg_temp.check(public.cart_validate('cart-store-a')->>'validation_passed'='true','explicit price acceptance restores stock and price validation');
select pg_temp.check(public.cart_get()::text not like '%PRIVATE UNPUBLISHED%','definer cannot leak unpublished reviews through details');
reset role;
update public.offer_variant_stock set in_stock=false,stock_quantity=0 where offer_id='cart-offer-a' and variant_id='cart-size-m';
set local role authenticated;
select pg_temp.check(public.cart_get()->>'line_count'='3','out of stock line retained');
select pg_temp.check(public.cart_validate('cart-store-a')->>'validation_passed'='false','unavailable blocks validation');
select pg_temp.check(public.cart_get()#>>'{lines,0,availability}'='OUT_OF_STOCK','clear stock issue returned');
select public.cart_mutate('set_quantity',gen_random_uuid(),'cart-offer-a','cart-size-m',1);
select pg_temp.check((select quantity=1 from public.cart_lines where offer_id='cart-offer-a'),'unavailable line can be reduced');
reset role;
update public.products set is_active=false where id='cart-product';
set local role authenticated;
select pg_temp.check(public.cart_get()#>'{lines,0,product_details}'='null'::jsonb,'hidden product details withheld while line retained');
select pg_temp.check(public.cart_get()->>'line_count'='3','hidden product line retained');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('refresh',gen_random_uuid(),'cart-offer-a','cart-size-m')$q$),'hidden price cannot be accepted by refresh');
select public.cart_mutate('set_quantity',gen_random_uuid(),'cart-offer-b','cart-size-m',1);
select pg_temp.check((select quantity=1 from public.cart_lines where offer_id='cart-offer-b'),'hidden line quantity can be preserved without losing warning baseline');
reset role;
update public.product_offers set store_id='cart-store-b' where id='cart-plain-offer';
insert into public.product_offers(id,product_id,store_id,price_paise,in_stock)
 values('cart-plain-replacement','cart-plain','cart-store-a',99999,true);
set local role authenticated;
select pg_temp.check(public.cart_get()#>>'{lines,2,store_id}'='cart-store-a','moved offer retains original saved store');
select pg_temp.check(public.cart_get()#>>'{lines,2,availability}'='UNAVAILABLE','moved offer becomes unavailable');
select pg_temp.check(public.cart_get()#>'{lines,2,product_details}'='null'::jsonb,'replacement offer is not hydrated into original cart identity');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('set_quantity',gen_random_uuid(),'cart-plain-offer',null,1)$q$),'moved offer cannot duplicate existing line into another store');
select public.cart_mutate('remove',gen_random_uuid(),'cart-offer-a','cart-size-m');
select public.cart_mutate('clear_store',gen_random_uuid(),null,null,null,'cart-store-a');
select pg_temp.check(public.cart_get()->>'line_count'='1','clear affects only requested store');
select pg_temp.check(pg_temp.rejects($q$select public.cart_validate(null)$q$),'validation requires one store');
select pg_temp.check(pg_temp.rejects($q$select public.cart_validate('BAD STORE')$q$),'validation rejects malformed store');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate(null,gen_random_uuid())$q$),'null operation rejected');
select pg_temp.check(pg_temp.rejects($q$select public.cart_mutate('remove',null,'cart-offer-b','cart-size-m')$q$),'null request rejected');
select set_config('request.jwt.claim.sub','',true);
select pg_temp.check(pg_temp.rejects('select public.cart_get()','42501'),'missing identity rejected');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000fff',true);
select pg_temp.check(pg_temp.rejects('select public.cart_get()','42501'),'nonexistent customer profile rejected');
reset role;
set local role anon;
select pg_temp.check(pg_temp.rejects('select public.cart_get()','42501'),'anonymous RPC denied');
select pg_temp.check(pg_temp.rejects('select * from public.cart_lines','42501'),'anonymous table read denied');
reset role;
select pg_temp.check((select bool_and(relrowsecurity) from pg_class where oid in ('public.cart_lines'::regclass,'public.customer_carts'::regclass,'cart_private.requests'::regclass)),'all cart tables have RLS');
select pg_temp.check((select bool_and(proconfig @> array['search_path=""']) from pg_proc where pronamespace='cart_private'::regnamespace),'all private definers have fixed search path');
select pg_temp.check((select not bool_or(prosecdef) from pg_proc where oid in ('public.cart_get()'::regprocedure,'public.cart_mutate(text,uuid,text,text,integer,text)'::regprocedure,'public.cart_merge_guest(uuid,jsonb)'::regprocedure,'public.cart_validate(text)'::regprocedure)),'public product hydration wrappers are security invoker');
rollback;
\o
