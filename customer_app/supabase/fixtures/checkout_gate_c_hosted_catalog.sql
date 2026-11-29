-- Owner-authorized SHARED DEVELOPMENT fixture catalog only, 9 Nov 2026.
-- Execute only for project lwjkngivfhgkliqiucwv after genuine session preflight.
-- No Auth/Profile/customer Cart/address writes. No migration or policy changes.
-- Synthetic objects WILL be discoverable within this owner-only development app.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $$ BEGIN
 IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20261109122703')<>1
    OR (SELECT count(*) FROM auth.users)<>2
    OR (SELECT count(*) FROM auth.users WHERE right(id::text,8)='9e58a2d5')<>1 THEN
   RAISE EXCEPTION 'Development baseline changed; stop';
 END IF;
 IF EXISTS(SELECT 1 FROM public.hsn_rate_rules WHERE hsn_code='99999999')
    OR EXISTS(SELECT 1 FROM public.product_tax_classifications WHERE hsn_code='99999999') THEN
   RAISE EXCEPTION 'Synthetic arithmetic namespace already used; reconcile before seeding';
 END IF;
END $$;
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

COMMIT;
