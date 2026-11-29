-- DISPOSABLE LOCAL DATABASE ONLY. Separate committed fixtures for real sessions.
\set ON_ERROR_STOP on
\o /dev/null
insert into auth.users(id,email)
select ('00000000-0000-0000-0000-00000000ccc'||n)::uuid,'cart-race-'||n||'@local.invalid' from generate_series(1,4) n;
insert into public.stores(id,name,status) values
 ('cart-race-store-a','LOCAL RACE A','approved'),('cart-race-store-b','LOCAL RACE B','approved');
insert into public.products(id,name) select 'cart-race-product-'||n,'LOCAL RACE PRODUCT '||n from generate_series(1,55) n;
insert into public.product_offers(id,product_id,store_id,price_paise,in_stock)
select 'cart-race-offer-'||n,'cart-race-product-'||n,
 case when n%2=0 then 'cart-race-store-a' else 'cart-race-store-b' end,10001+n,true from generate_series(1,55) n;
insert into public.product_variants(id,product_id,size_label)
select 'cart-race-variant-'||n,'cart-race-product-'||n,'M' from generate_series(1,55) n;
insert into public.offer_variant_stock(offer_id,product_id,variant_id,in_stock,stock_quantity)
select 'cart-race-offer-'||n,'cart-race-product-'||n,'cart-race-variant-'||n,true,10 from generate_series(1,55) n;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ccc1',false);
select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-'||n,'cart-race-variant-'||n,1) from generate_series(1,49) n;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ccc2',false);
select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-1','cart-race-variant-1',9);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ccc4',false);
select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-'||n,'cart-race-variant-'||n,1) from generate_series(1,48) n;
reset role;
\o
