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

update public.product_offers set stock_quantity=10 where id='gate-c-010-offer';
insert into orders_private.cod_permissions values('gate-c-010-store',true);
commit;
