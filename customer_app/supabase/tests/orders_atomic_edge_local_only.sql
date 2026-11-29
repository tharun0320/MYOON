\set ON_ERROR_STOP on
begin;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(sql text,code text) returns boolean language plpgsql as $$begin execute sql;return false;exception when others then return sqlstate=code;end $$;
-- Unknown variantless stock can still produce a 010 READY quote. It must NOT allocate.
update public.product_offers set stock_quantity=null where id='gate-c-010-offer';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
do $$declare q jsonb;begin
 q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
 perform pg_temp.check(q->>'status'='READY','NULL numeric stock reproduces READY boolean-availability loophole');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,%L)',q->>'quote_id',gen_random_uuid()),'22023'),'NULL numeric READY cannot allocate');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_cod(%L,null)',q->>'quote_id'),'22023'),'mandatory request UUID');
 perform pg_temp.check((select count(*) from public.orders)=0,'NULL stock creates no order');
end$$;
reset role;
rollback;

begin;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(sql text,code text) returns boolean language plpgsql as $$begin execute sql;return false;exception when others then return sqlstate=code;end $$;
insert into public.product_variants(id,product_id,size_label,color_name) values('atomic-s-red','gate-c-010-product','S','Red');
insert into public.offer_variant_stock(offer_id,product_id,variant_id,in_stock,stock_quantity,price_paise) values('gate-c-010-offer','gate-c-010-product','atomic-s-red',true,3,150000);
update public.cart_lines set variant_id='atomic-s-red',quantity=2 where user_id='00000000-0000-0000-0000-00000000ad77';
insert into public.stores(id,name,status,is_demo) values('atomic-other-store','SYNTHETIC Other Boutique','approved',true);
insert into public.product_offers(id,product_id,store_id,price_paise,in_stock) values('atomic-other-offer','gate-c-010-product','atomic-other-store',150000,true);
insert into public.customer_carts(id,user_id,store_id) values('c0110000-0000-4000-8000-000000000001','00000000-0000-0000-0000-00000000ad77','atomic-other-store');
insert into public.cart_lines(cart_id,user_id,offer_id,product_id,variant_id,quantity,observed_price_paise) values('c0110000-0000-4000-8000-000000000001','00000000-0000-0000-0000-00000000ad77','atomic-other-offer','gate-c-010-product','atomic-s-red',1,150000);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
do $$declare q jsonb;r jsonb;begin
 q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
 perform pg_temp.check(q->>'status'='READY','variant quantity two READY');
 r:=public.order_create_cod((q->>'quote_id')::uuid,gen_random_uuid());
 perform pg_temp.check(r->>'status'='ORDER_CREATED','variant order created');
 perform pg_temp.check((select quantity=2 and variant_id='atomic-s-red' and variant_size='S' and variant_color='Red' from public.order_items),'variant snapshots retained');
 perform pg_temp.check((select count(*) from public.customer_carts where store_id='atomic-other-store')=1,'other boutique cart retained');
 perform pg_temp.check((select count(*) from public.cart_lines where offer_id='atomic-other-offer' and quantity=1)=1,'other boutique line unchanged');
 perform pg_temp.check((select total_payable_paise from public.orders)=(q->'pricing'->>'total_payable_paise')::bigint,'variant price and fees exact');
 execute 'reset role';
 perform pg_temp.check((select stock_quantity=1 from public.offer_variant_stock where variant_id='atomic-s-red'),'numeric variant stock deducted by quantity');
 perform pg_temp.check((select stock_quantity=10 from public.product_offers where id='gate-c-010-offer'),'parent offer stock not double deducted');
end$$;
reset role;
rollback;
