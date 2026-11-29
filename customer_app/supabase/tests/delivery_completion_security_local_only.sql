\set ON_ERROR_STOP on
begin;
create temporary table checks(label text);
create function pg_temp.check(ok boolean,label text) returns void language plpgsql security definer as $$
begin if ok is not true then raise exception 'FAIL: %',label;end if;insert into pg_temp.checks values(label);raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(q text,c text) returns boolean language plpgsql as $$begin execute q;return false;exception when others then return sqlstate=c;end $$;
do $$ declare sig text;rel text;begin
 foreach sig in array array['public.order_create_delivery_code(uuid,uuid)','public.order_acknowledge_cod_tendered(uuid,boolean,uuid)',
  'public.order_complete_cod_delivery(uuid,text,bigint,boolean,uuid)','public.order_get_cod_completion_result(uuid)','public.order_report_delivery_exception(uuid,text,uuid)'] loop
  perform pg_temp.check(not has_function_privilege('anon',sig,'execute'),'anonymous execution denied: '||sig);
 end loop;
 foreach rel in array array['delivery_verification_guards','delivery_confirmation_credentials','cod_customer_attestations','cod_collection_receipts','delivery_exception_events'] loop
  perform pg_temp.check((select relrowsecurity from pg_class where oid=('orders_private.'||rel)::regclass)
   and not has_table_privilege('authenticated','orders_private.'||rel,'select,insert,update,delete'),'private RLS and grants: '||rel);
 end loop;
 perform pg_temp.check(not has_function_privilege('authenticated','orders_private.delivery_active_assignment(uuid)','execute'),'context helper not executable by clients');
 perform pg_temp.check(not exists(select 1 from pg_proc where pronamespace='orders_private'::regnamespace
  and proname in ('create_delivery_code','acknowledge_cod_tendered','complete_cod_delivery','report_delivery_exception','cod_completion_result','invalidate_delivery_credentials','delivery_active_assignment')
  and not ('search_path=""'=any(proconfig))),'all new definer search paths fixed');
 perform pg_temp.check(not exists(select 1 from pg_attribute where attrelid='orders_private.delivery_confirmation_credentials'::regclass and attname in ('code','delivery_code','verification_code') and not attisdropped),'no plaintext credential column');
 perform pg_temp.check(position('amount' in pg_get_function_arguments('public.order_acknowledge_cod_tendered(uuid,boolean,uuid)'::regprocedure))=0,'customer cash RPC accepts no payment amount override');
 perform set_config('request.jwt.claim.sub','a0000000-0000-0000-0000-000000000001',true);
 set local role authenticated;
 perform pg_temp.check(pg_temp.rejects('select code_hash from orders_private.delivery_confirmation_credentials','42501'),'actual credential reads denied');
 perform pg_temp.check(pg_temp.rejects('update public.order_payments set payment_status=''collected''','42501'),'actual customer payment-status writes denied');
 perform pg_temp.check(pg_temp.rejects('select public.order_get_cod_completion_result(null)','22023'),'receipt recovery requires a request UUID');
 perform pg_temp.check(pg_temp.rejects('select public.order_complete_cod_delivery(gen_random_uuid(),repeat(''x'',65),1,true,gen_random_uuid())','22023'),'oversized code input rejected without hashing');
 reset role;
end $$;
select count(*) passed,0 failed from checks;
rollback;
