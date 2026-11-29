-- LOCAL-ONLY synthetic Gate C fixture. No legal tax/merchant assertions.
-- Run only through the verified new network-none Docker container, never hosted.
\set ON_ERROR_STOP on
\o /dev/null
begin;
do $$ begin
  if current_setting('listen_addresses')<>'' or
     exists(select 1 from auth.users where email not like '%@local.invalid') then
    raise exception 'Not the isolated synthetic test environment';
  end if;
end $$;
select set_config('myoon.gate_c.owner','00000000-0000-0000-0000-00000000ad77',true);
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-00000000ad77','gate-c-a@local.invalid'),
 ('00000000-0000-0000-0000-00000000ad78','gate-c-b@local.invalid');
insert into public.profiles(id,display_name) values
 ('00000000-0000-0000-0000-00000000ad77','SYNTHETIC Gate C A'),
 ('00000000-0000-0000-0000-00000000ad78','SYNTHETIC Gate C B') on conflict(id) do nothing;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;
raise notice 'PASS: %',label;end $$;
create function pg_temp.denied(stmt text) returns boolean language plpgsql as $$
begin execute stmt;return false;exception when insufficient_privilege then return true;end $$;
insert into public.stores(id,name,category_label,address,status,is_demo,is_verified,description)
values('gate-c-010-store','SYNTHETIC CHECKOUT TEST - NOT A BUSINESS','TEST ONLY',
       'TEST ONLY','approved',true,false,'Not a merchant; hidden Gate C arithmetic fixture.');
insert into public.products(id,name,description,is_active,is_featured,is_demo)
values('gate-c-010-product','SYNTHETIC CHECKOUT TEST PRODUCT','Not merchant inventory.',true,false,true);
insert into public.product_offers(id,product_id,store_id,price_paise,currency,in_stock,is_active)
values('gate-c-010-offer','gate-c-010-product','gate-c-010-store',150000,'INR',true,true);
insert into public.store_delivery_policies
  (id,store_id,revision,is_current,status,coverage_mode,base_fee_paise,min_order_paise,
   free_delivery_threshold_paise,quote_validity_seconds,approval_notes)
values('c0100000-0000-4000-8000-000000000001','gate-c-010-store',1,true,'ACTIVE',
       'EXPLICIT_PIN_ALLOWLIST',10000,50000,300000,60,
       'SYNTHETIC arithmetic only; not verified delivery coverage.');
insert into public.store_serviceable_pincodes
  (policy_id,postal_code,destination_state_code,is_active)
values('c0100000-0000-4000-8000-000000000001','600018','33',true);
insert into public.store_tax_profiles
  (id,store_id,revision,is_current,legal_name,gstin,gst_registered,seller_state_code,
   taxpayer_type,tax_model,delivery_tax_rate_basis_points,tax_invoice_eligible,
   verification_status,verification_source)
values('c0100000-0000-4000-8000-000000000002','gate-c-010-store',1,true,
       'SYNTHETIC ARITHMETIC TEST - NOT A REGISTERED SELLER','33AABCM1234F1Z4',true,'33',
       'regular','inclusive',1800,false,'verified',
       'TEST ONLY: checksum-shaped identifier; registration NOT verified.');
insert into public.hsn_rate_rules
  (id,hsn_code,description,min_piece_price_paise,max_piece_price_paise,rate_basis_points,
   effective_from,verification_status,source_notification)
values('c0100000-0000-4000-8000-000000000003','99999999',
       'SYNTHETIC arithmetic namespace, NOT statutory HSN',0,null,500,current_date,
       'verified','TEST ASSUMPTION ONLY - no statutory notification asserted');
insert into public.product_tax_classifications
  (id,product_id,variant_id,hsn_code,is_exempt,verification_status)
values('c0100000-0000-4000-8000-000000000004','gate-c-010-product',null,
       '99999999',false,'verified');
insert into public.customer_addresses
  (id,user_id,recipient_name,contact_mobile,line1,line2,city,state,postal_code,label,is_default)
values('c0100000-0000-4000-8000-000000000008',current_setting('myoon.gate_c.owner')::uuid,
       'MYOON GATE C SYNTHETIC TEST','9999999999','TEST ONLY - 1 Example Lane',
       'TEST ONLY - isolated Gate C','Chennai','Tamil Nadu','600018','other',true);
insert into public.customer_carts(id,user_id,store_id)
values('c0100000-0000-4000-8000-000000000009',current_setting('myoon.gate_c.owner')::uuid,'gate-c-010-store');
insert into public.cart_lines
  (id,cart_id,user_id,offer_id,product_id,variant_id,quantity,observed_price_paise)
values('c0100000-0000-4000-8000-000000000010','c0100000-0000-4000-8000-000000000009',
       current_setting('myoon.gate_c.owner')::uuid,'gate-c-010-offer','gate-c-010-product',null,1,150000);

do $$
declare q jsonb;r jsonb;qid uuid;req uuid:=gen_random_uuid();rejected_quantity boolean:=false;
begin
  set local role authenticated;
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
  q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',req);
  qid:=(q->>'quote_id')::uuid;
  perform pg_temp.check(q->>'status'='READY','minimal variantless READY');
  perform pg_temp.check((q->'pricing'->>'subtotal_paise')::bigint=150000,'minimal subtotal 150000');
  perform pg_temp.check((q->'pricing'->>'total_payable_paise')::bigint=160000,'minimal payable 160000');
  perform pg_temp.check((q->'pricing'->>'tax_included_in_subtotal_paise')::bigint=7143,'minimal included goods tax 7143');
  perform pg_temp.check((q->'pricing'->>'cgst_paise')::bigint=3572 and (q->'pricing'->>'sgst_paise')::bigint=3571,'minimal CGST SGST split');
  perform pg_temp.check((q->'pricing'->>'delivery_tax_paise')::bigint=1525,'minimal included delivery tax');
  perform pg_temp.check((q->'pricing'->>'total_tax_informational_paise')::bigint=8668,'minimal informational tax without double addition');
  perform pg_temp.check((q->'lines'->0->>'variant_id') is null,'NULL variant supported');
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',req);
  -- Replays intentionally refresh server_time; retained quote/price/TTL must match.
  perform pg_temp.check((r-'server_time')=(q-'server_time'),
    'retry retains identical quote payload except refreshed server clock');
  perform pg_temp.check((select count(*) from public.checkout_quotes where request_id=req)=1,'retry persists one quote only');
  perform pg_temp.check((select count(*) from public.checkout_quote_lines where quote_id=qid)=1,'retry persists one quote line only');
  perform pg_temp.check((select count(*) from public.checkout_quotes where id=qid)=1,'owner reads quote through RLS');
  perform pg_temp.check(pg_temp.denied('update public.product_offers set price_paise=1 where id=''gate-c-010-offer'''),'customer cannot alter prices');
  perform pg_temp.check(pg_temp.denied('update public.store_delivery_policies set base_fee_paise=0'),'customer cannot alter delivery config');
  perform pg_temp.check(pg_temp.denied('select checkout_private.calculate_line_tax(1,1,500,''inclusive'',false)'),'customer cannot execute private tax helper');
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad78',true);
  perform pg_temp.check((select count(*) from public.checkout_quotes where id=qid)=0,'second local actor cannot read quote');
  perform pg_temp.check((select count(*) from public.checkout_quote_lines where quote_id=qid)=0,'second local actor cannot read quote line');
  perform pg_temp.check((select count(*) from public.customer_addresses where id='c0100000-0000-4000-8000-000000000008')=0,'second local actor cannot read address');
  r:=public.checkout_quote_status(qid);
  perform pg_temp.check(r->>'status'='QUOTE_UNAVAILABLE' and r->>'payable_total_paise' is null,'foreign status is fail closed');
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'status'='ADDRESS_REQUIRED','foreign address cannot generate quote');
  reset role;
  set local role anon;
  perform pg_temp.check(pg_temp.denied('select public.checkout_quote_status(gen_random_uuid())'),'anonymous quote RPC denied');
  perform pg_temp.check(pg_temp.denied('select * from public.checkout_quotes'),'anonymous quote table denied');
  reset role;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
  -- Status checks write lifecycle state; all writes are confined to synthetic data.
  reset role;
  update public.product_offers set price_paise=150001 where id='gate-c-010-offer';
  set local role authenticated;
  r:=public.checkout_quote_status(qid);
  perform pg_temp.check(r->>'status'='PRICE_CHANGED' and r->>'payable_total_paise' is null,'server price change blocks stale quote');
  reset role;update public.product_offers set price_paise=150000 where id='gate-c-010-offer';set local role authenticated;
  q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  reset role;update public.product_offers set in_stock=false where id='gate-c-010-offer';set local role authenticated;
  r:=public.checkout_quote_status((q->>'quote_id')::uuid);
  perform pg_temp.check(r->>'status'='STOCK_CHANGED' and r->>'payable_total_paise' is null,'server availability change blocks stale quote');
  reset role;update public.product_offers set in_stock=true where id='gate-c-010-offer';set local role authenticated;
  q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  -- Boolean offer availability permits one unit, not invented numeric inventory.
  begin
    perform public.cart_mutate('set_quantity',gen_random_uuid(),'gate-c-010-offer',null,2,null);
  exception when sqlstate '22023' then rejected_quantity:=true;
  end;
  perform pg_temp.check(rejected_quantity,'variantless quantity increase rejects unknown numeric stock');
  perform pg_temp.check((select quantity from public.cart_lines where offer_id='gate-c-010-offer')=1,
    'failed quantity increase leaves original quantity intact');
  perform public.cart_mutate('remove',gen_random_uuid(),'gate-c-010-offer',null,null,null);
  r:=public.checkout_quote_status((q->>'quote_id')::uuid);
  perform pg_temp.check(r->>'status'='QUOTE_INVALIDATED','Cart mutation invalidates quote');
  perform public.cart_mutate('add',gen_random_uuid(),'gate-c-010-offer',null,1,null);
  reset role;update public.store_delivery_policies set base_fee_paise=null where id='c0100000-0000-4000-8000-000000000001';set local role authenticated;
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'reason_code'='DELIVERY_FEE_UNCONFIGURED','missing delivery fee blocks READY');
  reset role;update public.store_delivery_policies set base_fee_paise=0 where id='c0100000-0000-4000-8000-000000000001';set local role authenticated;
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'status'='READY' and (r->'pricing'->>'total_payable_paise')::bigint=150000,'explicit zero fee is READY');
  reset role;update public.store_delivery_policies set base_fee_paise=10000,min_order_paise=150001 where id='c0100000-0000-4000-8000-000000000001';set local role authenticated;
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'status'='MINIMUM_ORDER_NOT_MET' and (r->>'shortfall_paise')::bigint=1,'minimum order shortfall is one paise');
  reset role;update public.store_delivery_policies set min_order_paise=50000,free_delivery_threshold_paise=150000 where id='c0100000-0000-4000-8000-000000000001';set local role authenticated;
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'status'='READY' and (r->'pricing'->>'total_payable_paise')::bigint=150000,'free threshold applies without fee tax addition');
  reset role;update public.store_delivery_policies set free_delivery_threshold_paise=300000 where id='c0100000-0000-4000-8000-000000000001';
  update public.customer_addresses set postal_code='600019' where id='c0100000-0000-4000-8000-000000000008';set local role authenticated;
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'reason_code'='COVERAGE_UNAVAILABLE','unmapped PIN is rejected');
  reset role;update public.customer_addresses set postal_code='600018' where id='c0100000-0000-4000-8000-000000000008';
  update public.store_tax_profiles set verification_status='unverified' where id='c0100000-0000-4000-8000-000000000002';set local role authenticated;
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  perform pg_temp.check(r->>'status'='TAX_CONFIGURATION_INCOMPLETE','unverified synthetic tax profile blocks READY');
  reset role;update public.store_tax_profiles set verification_status='verified' where id='c0100000-0000-4000-8000-000000000002';set local role authenticated;
  q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
  reset role;update public.store_delivery_policies set base_fee_paise=10001 where id='c0100000-0000-4000-8000-000000000001';set local role authenticated;
  r:=public.checkout_quote_status((q->>'quote_id')::uuid);
  perform pg_temp.check(r->>'status'='QUOTE_INVALIDATED','delivery policy revision invalidates quote');
  reset role;update public.store_delivery_policies set base_fee_paise=10000 where id='c0100000-0000-4000-8000-000000000001';set local role authenticated;
  -- Dedicated final request for wall-clock expiry; no timestamp rewriting.
  r:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008','c0100000-0000-4000-8000-000000000011');
  perform pg_temp.check(r->>'status'='READY','60-second wall-clock expiry probe starts READY');
  reset role;
end $$;
commit;
