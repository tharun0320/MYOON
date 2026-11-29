\set ON_ERROR_STOP on
begin;
create function pg_temp.check(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
do $$declare mode text;inter boolean;q jsonb;r jsonb;begin
 foreach mode in array array['inclusive','exclusive'] loop
 foreach inter in array array[false,true] loop
  begin
   update public.store_tax_profiles set tax_model=mode where store_id='gate-c-010-store';
   update public.store_serviceable_pincodes set destination_state_code=case when inter then '27' else '33' end where policy_id='c0100000-0000-4000-8000-000000000001';
   perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad77',true);
   execute 'set local role authenticated';
   q:=public.checkout_quote('gate-c-010-store','c0100000-0000-4000-8000-000000000008',gen_random_uuid());
   perform pg_temp.check(q->>'status'='READY','tax READY '||mode||' interstate='||inter);
   r:=public.order_create_cod((q->>'quote_id')::uuid,gen_random_uuid());
   perform pg_temp.check((select total_payable_paise from public.orders)=(q->'pricing'->>'total_payable_paise')::bigint,'payable unchanged '||mode||' interstate='||inter);
   perform pg_temp.check((select tax_paise from public.orders)=(q->'pricing'->>'total_tax_informational_paise')::bigint,'tax unchanged '||mode||' interstate='||inter);
   perform pg_temp.check((select cgst_paise+sgst_paise+igst_paise=tax_paise and is_interstate=inter from public.orders),'tax splits unchanged '||mode||' interstate='||inter);
   perform pg_temp.check((select unit_price_paise=(q->'lines'->0->>'unit_price_paise')::bigint and tax_paise=(q->'lines'->0->>'tax_paise')::bigint from public.order_items),'line values unchanged '||mode||' interstate='||inter);
   execute 'reset role';
   raise exception 'reset synthetic case' using errcode='PZ001';
  exception when sqlstate 'PZ001' then null;
  end;
 end loop;end loop;
end$$;
rollback;
