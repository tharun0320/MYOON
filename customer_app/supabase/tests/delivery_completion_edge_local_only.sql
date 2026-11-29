\set ON_ERROR_STOP on
begin;
create temporary table checks(label text);
create function pg_temp.check(ok boolean,label text) returns void language plpgsql security definer as $$
begin if ok is not true then raise exception 'FAIL: %',label;end if;insert into pg_temp.checks values(label);raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(q text,c text) returns boolean language plpgsql as $$begin execute q;return false;exception when others then return sqlstate=c;end $$;
-- Synthetic-only preparation uses real 015/016/018 RPCs. No delivery secrets printed.
do $$ declare o uuid:='f1000001-0000-0000-0000-000000000001';f uuid;a uuid;r jsonb;begin
 update public.rider_presence set last_seen_at=clock_timestamp();
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 perform public.order_dispatch_create_wave(o,1);
 select id into f from public.delivery_offers where order_id=o and partner_id='d1000000-0000-0000-0000-000000000001';
 perform set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
 r:=public.order_claim_delivery(f);a:=(r->>'assignment_id')::uuid;
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 r:=public.order_acknowledge_handover(o,a,gen_random_uuid());
 perform set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
 perform public.rider_confirm_handover((r->>'handover_id')::uuid);
end $$;
do $$ declare
 o uuid:='f1000001-0000-0000-0000-000000000001';rider uuid:='d1000000-0000-0000-0000-000000000001';
 customer uuid:='a0000000-0000-0000-0000-000000000001';other uuid:='b0000000-0000-0000-0000-000000000002';
 code text;bad text;v uuid;r jsonb;result text;cycle integer;n integer;
begin
 perform set_config('request.jwt.claim.sub',rider::text,true);
 perform pg_temp.check(public.order_complete_cod_delivery(o,'00000000',205000,true,gen_random_uuid())->>'code'='VERIFICATION_REQUIRED','missing customer code fails closed');
 perform set_config('request.jwt.claim.sub',other::text,true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_delivery_code(%L,gen_random_uuid())',o),'42501'),'foreign customer code issuance denied');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_acknowledge_cod_tendered(%L,true,gen_random_uuid())',o),'42501'),'foreign cash acknowledgment denied');
 perform set_config('request.jwt.claim.sub',customer::text,true);
 r:=public.order_create_delivery_code(o,gen_random_uuid());code:=r->>'delivery_code';v:=(r->>'verification_id')::uuid;
 perform public.order_acknowledge_cod_tendered(o,true,gen_random_uuid());
 perform set_config('request.jwt.claim.sub',rider::text,true);
 update public.order_payments set amount_paise=205001 where order_id=o;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='PAYMENT_STATE_INVALID','ledger amount inconsistent with historical total rejected');
 update public.order_payments set amount_paise=205000,payment_status='voided' where order_id=o;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='PAYMENT_STATE_INVALID','voided ledger rejected');
 update public.order_payments set payment_status='pending_collection',reconciled_at=clock_timestamp() where order_id=o;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='PAYMENT_STATE_INVALID','premature reconciliation rejected');
 update public.order_payments set reconciled_at=null where order_id=o;
 update public.order_payments set reconciled_by=rider where order_id=o;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='PAYMENT_STATE_INVALID','dangling reconciliation identity rejected');
 update public.order_payments set reconciled_by=null,reconciliation_reference='SYNTHETIC inconsistent reference' where order_id=o;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='PAYMENT_STATE_INVALID','dangling reconciliation reference rejected');
 update public.order_payments set reconciliation_reference=null where order_id=o;
 begin
  delete from orders_private.delivery_verification_guards where order_id=o;
  result:=public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code';
  raise exception 'rollback synthetic state probe' using errcode='P0002';
 exception when no_data_found then null;end;
 perform pg_temp.check(result='VERIFICATION_STATE_INVALID','missing rate-limit state fails closed');
 begin
  insert into orders_private.cod_customer_attestations(order_id,assignment_id,customer_id,request_id,amount_paise,attested_at,expires_at)
   select o,id,customer,gen_random_uuid(),205001,clock_timestamp()+interval '1 second',clock_timestamp()+interval '5 minutes'
   from public.delivery_assignments where order_id=o and status='assigned';
  result:=public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code';
  raise exception 'rollback synthetic inconsistent attestation' using errcode='P0002';
 exception when no_data_found then null;end;
 perform pg_temp.check(result='AMOUNT_MISMATCH','inconsistent customer amount rejected');
 perform pg_temp.check(not exists(select 1 from orders_private.cod_collection_receipts),'rejections never create receipt');
 perform pg_temp.check((select order_status='out_for_delivery' from public.orders where id=o),'rejections never deliver');
 -- Demonstrate all 20 failures across four independently issued credentials.
 for cycle in 1..4 loop
  if cycle>1 then
   update orders_private.delivery_verification_guards set last_issued_at=clock_timestamp()-interval '31 seconds' where order_id=o;
   perform set_config('request.jwt.claim.sub',customer::text,true);
   r:=public.order_create_delivery_code(o,gen_random_uuid());code:=r->>'delivery_code';
   perform pg_temp.check(r->>'status'='ISSUED','new bounded credential '||cycle);
  end if;
  bad:=case when code='00000000' then '00000001' else '00000000' end;
  perform set_config('request.jwt.claim.sub',rider::text,true);
  set local role authenticated;
  for n in 1..5 loop
   perform pg_temp.check(public.order_complete_cod_delivery(o,bad,205000,true,gen_random_uuid())->>'code'='VERIFICATION_INCORRECT','bounded cross-rotation failure '||cycle||'.'||n);
  end loop;
  reset role;
 end loop;
 perform pg_temp.check((select failed_attempts=20 from orders_private.delivery_verification_guards where order_id=o),'aggregate attempts reach 20');
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='ORDER_ATTEMPTS_EXHAUSTED','aggregate cap rejects correct code');
 update orders_private.delivery_verification_guards set last_issued_at=clock_timestamp()-interval '31 seconds' where order_id=o;
 perform set_config('request.jwt.claim.sub',customer::text,true);
 perform pg_temp.check(public.order_create_delivery_code(o,gen_random_uuid())->>'code'='ORDER_ATTEMPTS_EXHAUSTED','issuance cannot reset aggregate attempts');
 -- Independently exercise the issuance cap with synthetic prior issue metadata.
 update orders_private.delivery_verification_guards set failed_attempts=0 where order_id=o;
 insert into orders_private.delivery_confirmation_credentials(order_id,assignment_id,customer_id,request_id,code_hash,issued_at,expires_at,invalidated_at)
  select o,h.assignment_id,customer,gen_random_uuid(),h.code_hash,clock_timestamp()-interval '1 hour',clock_timestamp()-interval '55 minutes',clock_timestamp()
  from orders_private.delivery_confirmation_credentials h cross join generate_series(1,16) where h.id=v;
 perform pg_temp.check(public.order_create_delivery_code(o,gen_random_uuid())->>'code'='ISSUE_LIMIT_EXHAUSTED','issuance history cap enforced');
 perform set_config('request.jwt.claim.sub',other::text,true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_report_delivery_exception(%L,''ADMIN_ASSISTANCE'',gen_random_uuid())',o),'42501'),'foreign exception request denied');
 perform set_config('request.jwt.claim.sub',rider::text,true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_report_delivery_exception(%L,''REFUND'',gen_random_uuid())',o),'22023'),'unapproved refund workflow not introduced');
end $$;
select count(*) passed,0 failed from checks;
rollback;

