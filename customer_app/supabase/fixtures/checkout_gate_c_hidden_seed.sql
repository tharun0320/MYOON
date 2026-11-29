-- PREPARED ONLY: not executed. Gate C owner authorization is still required.
-- psql only, exact hosted development endpoint; never a migration/automatic seed.
-- This HIDDEN draft supports denial testing, NOT a READY quote.
-- No store/product promotion is included: current RLS cannot isolate an approved store.
\set ON_ERROR_STOP on
\if :{?approved_test_owner}
\else
  \echo 'STOP: separately authorize a dedicated test identity and supply approved_test_owner.'
  \quit 3
\endif
select :'HOST' = 'db.lwjkngivfhgkliqiucwv.supabase.co' as correct_target \gset
\if :correct_target
\else
  \echo 'STOP: unexpected database endpoint.'
  \quit 3
\endif
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';
select set_config('myoon.gate_c.owner', :'approved_test_owner', true) as bound_owner \gset
do $guard$
declare u uuid := current_setting('myoon.gate_c.owner')::uuid;
begin
  if (select count(*) from supabase_migrations.schema_migrations
      where version='20261109122703' and name='checkout_quotes') <> 1 then
    raise exception 'STOP: approved migration dependency missing';
  end if;
  if not exists(select 1 from auth.users where id=u)
     or not exists(select 1 from public.profiles where id=u)
     or u='00000000-0000-0000-0000-00000000ad99'::uuid then
    raise exception 'STOP: real, separately authorized dedicated identity required';
  end if;
  -- Never reuse an account containing any customer Cart/address/quote/retry state.
  if exists(select 1 from public.customer_carts where user_id=u)
     or exists(select 1 from public.customer_addresses where user_id=u)
     or exists(select 1 from public.checkout_quotes where user_id=u)
     or exists(select 1 from cart_private.requests where user_id=u) then
    raise exception 'STOP: identity is not empty/dedicated; do not clear it';
  end if;
  if exists(select 1 from public.hsn_rate_rules where hsn_code='99999999')
     or exists(select 1 from public.product_tax_classifications where hsn_code='99999999') then
    raise exception 'STOP: synthetic arithmetic HSN namespace already in use';
  end if;
end $guard$;
-- Plain INSERTs deliberately reject all ID/current-revision collisions. No upsert.
insert into public.stores(id,name,category_label,address,status,is_demo,is_verified,description)
values('gate-c-010-store','SYNTHETIC CHECKOUT TEST - NOT A BUSINESS','TEST ONLY',
       'TEST ONLY','draft',true,false,'Not a merchant; hidden Gate C arithmetic fixture.');
insert into public.products(id,name,description,is_active,is_featured,is_demo)
values('gate-c-010-product','SYNTHETIC CHECKOUT TEST PRODUCT','Not merchant inventory.',false,false,true);
insert into public.product_offers(id,product_id,store_id,price_paise,currency,in_stock,is_active)
values('gate-c-010-offer','gate-c-010-product','gate-c-010-store',150000,'INR',true,false);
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
       'regular','inclusive',1800,false,'unverified',
       'TEST ONLY: checksum-shaped identifier; registration NOT verified.');
insert into public.hsn_rate_rules
  (id,hsn_code,description,min_piece_price_paise,max_piece_price_paise,rate_basis_points,
   effective_from,verification_status,source_notification)
values('c0100000-0000-4000-8000-000000000003','99999999',
       'SYNTHETIC arithmetic namespace, NOT statutory HSN',0,null,500,current_date,
       'unverified','TEST ASSUMPTION ONLY - no statutory notification asserted');
insert into public.product_tax_classifications
  (id,product_id,variant_id,hsn_code,is_exempt,verification_status)
values('c0100000-0000-4000-8000-000000000004','gate-c-010-product',null,
       '99999999',false,'unverified');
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
-- Assert hidden posture and do not upgrade verification flags automatically.
do $hidden$
begin
  if not exists(select 1 from public.stores where id='gate-c-010-store' and status='draft' and is_demo)
     or exists(select 1 from public.products where id='gate-c-010-product' and is_active)
     or exists(select 1 from public.product_offers where id='gate-c-010-offer' and is_active) then
    raise exception 'STOP: fixture would be discoverable';
  end if;
end $hidden$;
-- Safe default is a rollback rehearsal. Explicit commit requires separate approval.
\if :{?commit_hidden_fixture}
  \if :commit_hidden_fixture
    commit;
  \else
    rollback;
  \endif
\else
  rollback;
\endif
