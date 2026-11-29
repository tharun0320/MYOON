begin;
update public.product_offers set stock_quantity=1,in_stock=true where id='gate-c-010-offer';
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad78',true);
update atomic_test.work set qid=(public.checkout_quote('gate-c-010-store','c0110000-0000-4000-8000-000000000008',gen_random_uuid())->>'quote_id')::uuid,request_id=gen_random_uuid() where user_id=auth.uid();
commit;
