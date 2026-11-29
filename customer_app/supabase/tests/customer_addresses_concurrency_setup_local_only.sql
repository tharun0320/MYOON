-- Committed synthetic fixtures for independent session tests.
\set ON_ERROR_STOP on
\o /dev/null
insert into auth.users(id,email)
select ('00000000-0000-0000-0000-00000000adc'||n)::uuid,'address-race-'||n||'@local.invalid' from generate_series(1,5) n;
create function public.address_local_test_payload() returns jsonb language sql as $$select
'{"recipient_name":"LOCAL SYNTHETIC RECIPIENT","contact_mobile":"9999999999","line1":"LOCAL TEST ADDRESS","line2":null,"city":"LOCAL TEST CITY","state":"LOCAL TEST STATE","postal_code":"600001","label":"home"}'::jsonb$$;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000adc3',false);
select public.address_save(public.address_local_test_payload(),'30000000-0000-0000-0000-000000000001',true);
select public.address_save(public.address_local_test_payload(),'30000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000adc4',false);
select public.address_save(public.address_local_test_payload(),'40000000-0000-0000-0000-000000000001',true);
select public.address_save(public.address_local_test_payload(),'40000000-0000-0000-0000-000000000002',true);
