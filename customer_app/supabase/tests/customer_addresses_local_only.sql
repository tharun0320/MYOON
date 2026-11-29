-- Synthetic fixtures only; no result rows or complete address data in logs.
\set ON_ERROR_STOP on
\o /dev/null
begin;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %',label; end if;
raise notice 'PASS: %',label; end $$;
create function pg_temp.rejects(stmt text,code text default '22023') returns boolean language plpgsql as $$
begin execute stmt; return false; exception when others then return sqlstate=code; end $$;
create function pg_temp.payload() returns jsonb language sql as $$ select
'{"recipient_name":"LOCAL SYNTHETIC RECIPIENT","contact_mobile":"9999999999","line1":"LOCAL TEST ADDRESS","line2":null,"city":"LOCAL TEST CITY","state":"LOCAL TEST STATE","postal_code":"600001","label":"home"}'::jsonb $$;
insert into auth.users(id,email) values
('00000000-0000-0000-0000-00000000ada1','address-a@local.invalid'),
('00000000-0000-0000-0000-00000000adb1','address-b@local.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ada1',true);
select pg_temp.check(public.address_list()='{"addresses":[],"default_id":null}'::jsonb,'empty authenticated address book');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000001',true,'00000000-0000-0000-0000-00000000adb1')$q$,'42501'),'mismatched expected identity rejects before writing');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=0,'identity mismatch leaves book empty');
select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000001',true,'00000000-0000-0000-0000-00000000ada1');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=1,'matching expected identity saves');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=1,'create persisted');
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000001','first address automatically default');
select pg_temp.check(public.address_list()#>>'{addresses,0,label}'='home','label round trip');
select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000001',true);
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=1,'create retry does not duplicate');
select public.address_save(pg_temp.payload()||'{"line2":"LOCAL UNIT","label":null}','10000000-0000-0000-0000-000000000001',false);
select pg_temp.check(public.address_list()#>>'{addresses,0,line2}'='LOCAL UNIT','edit optional line two');
select pg_temp.check(public.address_list()#>>'{addresses,0,label}' is null,'optional label null');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000001',true)$q$),'stale create retry never overwrites edits');
select pg_temp.check(public.address_list()#>>'{addresses,0,line2}'='LOCAL UNIT','stale replay preserves edit');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000009',false)$q$),'missing edit cannot resurrect deleted address');
select public.address_save(pg_temp.payload()||'{"label":"work"}','10000000-0000-0000-0000-000000000002',true);
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000001','second create preserves default');
select public.address_set_default('10000000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*)=1 from public.customer_addresses where is_default),'exactly one default');
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000002','explicit switch default');
select public.address_save(pg_temp.payload()||'{"is_default":false}','10000000-0000-0000-0000-000000000002',false);
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000002','editing false preserves current default');
select public.address_save(pg_temp.payload()||'{"is_default":true}','10000000-0000-0000-0000-000000000001',false);
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000001','save true switches default');
select pg_temp.check(pg_temp.rejects($q$update public.customer_addresses set user_id='00000000-0000-0000-0000-00000000adb1'$q$,'42501'),'owner reassignment denied');
select pg_temp.check(pg_temp.rejects($q$insert into public.customer_addresses(id) values(gen_random_uuid())$q$,'42501'),'raw insert denied');
select pg_temp.check(pg_temp.rejects($q$delete from public.customer_addresses$q$,'42501'),'raw delete denied');
select pg_temp.check(pg_temp.rejects($q$select address_private.snapshot('00000000-0000-0000-0000-00000000adb1')$q$,'42501'),'internal arbitrary-owner snapshot denied');
select pg_temp.check(pg_temp.rejects($q$select address_private.lock_owner()$q$,'42501'),'internal lock helper denied');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000adb1',true);
select pg_temp.check((select count(*)=0 from public.customer_addresses),'second user direct RLS isolation');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=0,'second user RPC isolation');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000001',false)$q$),'foreign address edit denied');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload(),'10000000-0000-0000-0000-000000000001',true)$q$),'foreign UUID create denied');
select pg_temp.check(pg_temp.rejects($q$select public.address_set_default('10000000-0000-0000-0000-000000000001')$q$),'foreign default denied');
select public.address_delete('10000000-0000-0000-0000-000000000001');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=0,'foreign delete reveals no data');
select public.address_save(pg_temp.payload(),'20000000-0000-0000-0000-000000000001',true);
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=1,'second user owns independent book');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ada1',true);
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=2,'account switch restores only first book');
-- Invalid cases are dynamically executed without outputting the payload.
do $$ declare v_key text; v_value jsonb; begin
foreach v_key in array array['recipient_name','contact_mobile','line1','city','state','postal_code'] loop
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()-v_key)::text)),'missing required '||v_key);
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object(v_key,''))::text)),'blank required '||v_key);
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object(v_key,42))::text)),'wrong JSON type '||v_key);
end loop;
foreach v_key in array array['recipient_name','line1','line2','city','state'] loop
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object(v_key,repeat('x',201)))::text)),'overlong '||v_key);
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object(v_key,E'bad\ntext'))::text)),'control characters '||v_key);
end loop;
foreach v_key in array array['user_id','id','created_at','delivery_fee','unknown'] loop
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object(v_key,'injected'))::text)),'unknown forbidden field '||v_key);
end loop;
for v_value in select value from jsonb_array_elements('["012345","60000","6000000","60000x",123456,null]') loop
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object('postal_code',v_value))::text)),'invalid PIN case');
end loop;
for v_value in select value from jsonb_array_elements('["1234567890","+919999999999","999999999","99999999999",null]') loop
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object('contact_mobile',v_value))::text)),'invalid mobile case');
end loop;
for v_value in select value from jsonb_array_elements('["HOME","invalid",42,true]') loop
 perform pg_temp.check(pg_temp.rejects(format('select public.address_save(%L::jsonb,gen_random_uuid(),true)',(pg_temp.payload()||jsonb_build_object('label',v_value))::text)),'invalid label case');
end loop;
end $$;
select pg_temp.check(pg_temp.rejects($q$select public.address_save('[]',gen_random_uuid(),true)$q$),'array payload denied');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(null,gen_random_uuid(),true)$q$),'null payload denied');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload()||'{"is_default":"true"}',gen_random_uuid(),true)$q$),'nonboolean default denied');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload()||jsonb_build_object('line1',repeat(' ',201)),gen_random_uuid(),true)$q$),'raw overlong whitespace denied');
select pg_temp.check(pg_temp.rejects($q$select public.address_save(pg_temp.payload()||jsonb_build_object('line1',E'valid\n'),gen_random_uuid(),true)$q$),'trailing control denied before normalization');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=2,'all invalid saves rolled back');
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000001','failed saves preserve default');
select public.address_delete('10000000-0000-0000-0000-000000000001');
select pg_temp.check(public.address_list()->>'default_id'='10000000-0000-0000-0000-000000000002','delete default promotes remaining');
select public.address_delete('10000000-0000-0000-0000-000000000001');
select pg_temp.check(jsonb_array_length(public.address_list()->'addresses')=1,'delete retry idempotent');
select public.address_delete('10000000-0000-0000-0000-000000000002');
select pg_temp.check(public.address_list()='{"addresses":[],"default_id":null}'::jsonb,'last delete empty book');
select set_config('request.jwt.claim.sub','',true);
select pg_temp.check(pg_temp.rejects('select public.address_list()','42501'),'authenticated role missing identity denied');
select pg_temp.check(pg_temp.rejects('select public.address_save(pg_temp.payload(),gen_random_uuid(),true)','42501'),'missing identity save denied');
select pg_temp.check((select count(*)=0 from public.customer_addresses),'missing identity RLS empty');
reset role;
set local role anon;
select pg_temp.check(pg_temp.rejects('select public.address_list()','42501'),'anon list denied');
select pg_temp.check(pg_temp.rejects('select * from public.customer_addresses','42501'),'anon table denied');
select pg_temp.check(pg_temp.rejects('select public.address_save(pg_temp.payload(),gen_random_uuid(),true)','42501'),'anon save denied');
select pg_temp.check(pg_temp.rejects('select public.address_delete(gen_random_uuid())','42501'),'anon delete denied');
select pg_temp.check(pg_temp.rejects('select public.address_set_default(gen_random_uuid())','42501'),'anon default denied');
reset role;
select pg_temp.check((select relrowsecurity from pg_class where oid='public.customer_addresses'::regclass),'RLS enabled');
select pg_temp.check(not has_table_privilege('authenticated','public.customer_addresses','INSERT,UPDATE,DELETE'),'minimum table privileges');
select pg_temp.check(not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='address_private' and (has_function_privilege('anon',p.oid,'execute') or exists(select 1 from aclexplode(p.proacl) a where a.grantee=0 and a.privilege_type='EXECUTE'))),'no private function PUBLIC or anon execute');
select pg_temp.check(not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='address_private' and p.proconfig is distinct from array['search_path=""']),'private search paths pinned');
-- Test elevated direct constraints separately from RPC validation.
select pg_temp.check(pg_temp.rejects($q$update public.customer_addresses set postal_code='000000'$q$,'23514'),'PIN table constraint');
select pg_temp.check(pg_temp.rejects($q$update public.customer_addresses set contact_mobile='1234567890'$q$,'23514'),'mobile table constraint');
select pg_temp.check(pg_temp.rejects($q$insert into public.customer_addresses(id,user_id,recipient_name,contact_mobile,line1,city,state,postal_code,is_default) select gen_random_uuid(),user_id,recipient_name,contact_mobile,line1,city,state,postal_code,true from public.customer_addresses$q$,'23505'),'partial unique index prevents second default');
delete from auth.users where id='00000000-0000-0000-0000-00000000adb1';
select pg_temp.check(not exists(select 1 from public.customer_addresses),'auth deletion cascades addresses');
rollback;
