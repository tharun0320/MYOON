\set ON_ERROR_STOP on
begin;
update public.product_offers set stock_quantity=1 where id='gate-c-010-offer';
insert into public.customer_addresses(id,user_id,recipient_name,contact_mobile,line1,city,state,postal_code,label,is_default)
values('c0110000-0000-4000-8000-000000000008','00000000-0000-0000-0000-00000000ad78','SYNTHETIC second actor','9999999999','TEST ONLY','Chennai','Tamil Nadu','600018','other',true);
insert into public.customer_carts(id,user_id,store_id) values('c0110000-0000-4000-8000-000000000009','00000000-0000-0000-0000-00000000ad78','gate-c-010-store');
insert into public.cart_lines(cart_id,user_id,offer_id,product_id,quantity,observed_price_paise)
values('c0110000-0000-4000-8000-000000000009','00000000-0000-0000-0000-00000000ad78','gate-c-010-offer','gate-c-010-product',1,150000);
create schema atomic_test;
create table atomic_test.work(user_id uuid primary key,qid uuid,request_id uuid default gen_random_uuid());
grant usage on schema atomic_test to authenticated;
grant select on atomic_test.work to authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
insert into atomic_test.work(user_id,qid) values(auth.uid(),(public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid())->>'quote_id')::uuid);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad78',true);
insert into atomic_test.work(user_id,qid) values(auth.uid(),(public.checkout_quote('gate-c-010-store','c0110000-0000-4000-8000-000000000008',gen_random_uuid())->>'quote_id')::uuid);
commit;
