\set ON_ERROR_STOP on
begin;
create temporary table checks(label text);
create function pg_temp.check(ok boolean,label text) returns void language plpgsql security definer as $$
begin if ok is not true then raise exception 'FAIL: %',label;end if;insert into pg_temp.checks values(label);raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(q text,c text) returns boolean language plpgsql as $$
begin execute q;return false;exception when others then return sqlstate=c;end $$;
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
create temporary table baseline as select
 (select jsonb_agg(to_jsonb(x) order by id) from public.order_items x) items,
 (select jsonb_agg(to_jsonb(x) order by id) from public.product_offers x) inventory,
 (select jsonb_agg(jsonb_build_array(id,subtotal_paise,tax_paise,delivery_fee_paise,total_payable_paise,cgst_paise,sgst_paise,igst_paise) order by id) from public.orders) money;
create function pg_temp.fail_delivered() returns trigger language plpgsql as $$
begin if new.to_status='delivered' and current_setting('myoon.delivery.fail',true)='on' then
 raise exception 'Injected completion failure' using errcode='P0002';end if;return new;end $$;
create trigger test_completion_failure before insert on public.order_status_events for each row execute function pg_temp.fail_delivered();
do $$ declare
 o uuid:='f1000001-0000-0000-0000-000000000001';o2 uuid:='f1000001-0000-0000-0000-000000000002';
 rider uuid:='d1000000-0000-0000-0000-000000000001';other uuid:='d1000000-0000-0000-0000-000000000002';
 customer uuid:='a0000000-0000-0000-0000-000000000001';r jsonb;original jsonb;code text;old_code text;bad text;
 v uuid;req uuid:=gen_random_uuid();done_req uuid:=gen_random_uuid();cash_req uuid:=gen_random_uuid();aid uuid;f uuid;ex jsonb;ok boolean;n integer;
begin
 perform pg_temp.check(not has_function_privilege('anon','public.order_complete_cod_delivery(uuid,text,bigint,boolean,uuid)','execute'),'anonymous completion execute denied');
 perform pg_temp.check(not has_table_privilege('authenticated','orders_private.delivery_confirmation_credentials','select,insert,update,delete'),'code/hash table private');
 perform pg_temp.check(not has_table_privilege('authenticated','orders_private.cod_collection_receipts','insert,update,delete'),'receipt direct writes denied');
 perform set_config('request.jwt.claim.sub','',true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_complete_cod_delivery(%L,''00000000'',205000,true,gen_random_uuid())',o),'42501'),'anonymous identity denied');
 perform set_config('request.jwt.claim.sub',other::text,true);
 set local role authenticated;
 perform pg_temp.check(pg_temp.rejects(format('select public.order_complete_cod_delivery(%L,''00000000'',205000,true,gen_random_uuid())',o),'42501'),'unrelated rider denied');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_create_delivery_code(%L,gen_random_uuid())',o),'42501'),'rider cannot request customer code');
 reset role;
 perform set_config('request.jwt.claim.sub',customer::text,true);
 set local role authenticated;
 r:=public.order_create_delivery_code(o,req);code:=r->>'delivery_code';v:=(r->>'verification_id')::uuid;
 perform pg_temp.check(r->>'status'='ISSUED' and length(code)=8,'customer receives short-lived code');
 r:=public.order_create_delivery_code(o,req);
 perform pg_temp.check(r->>'status'='ALREADY_ISSUED' and not (r?'delivery_code'),'issuance retry does not expose retained plaintext');
 perform pg_temp.check(public.order_create_delivery_code(o,gen_random_uuid())->>'code'='ISSUE_RATE_LIMITED','issuance cooldown enforced');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_acknowledge_cod_tendered(%L,false,gen_random_uuid())',o),'22023'),'cash acknowledgment must be explicit');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_complete_cod_delivery(%L,''00000000'',205000,true,gen_random_uuid())',o),'42501'),'customer cannot mark own order paid');
 perform pg_temp.check(position(code in public.order_details(o)::text)=0,'Order Details does not expose code');
 reset role;
 perform pg_temp.check((select code_hash<>code and code_hash like '$2a$10$%' from orders_private.delivery_confirmation_credentials where id=v),'only salted adaptive hash stored');
 perform pg_temp.check(not exists(select 1 from orders_private.notification_outbox where payload?'delivery_code' or payload?'code_hash'),'outbox has no verification secrets');
 perform set_config('request.jwt.claim.sub',rider::text,true);
 set local role authenticated;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205001,true,gen_random_uuid())->>'code'='AMOUNT_MISMATCH','wrong COD amount rejected');
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,false,gen_random_uuid())->>'code'='CASH_CONFIRMATION_REQUIRED','rider cash acknowledgment required');
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='CUSTOMER_CASH_ACK_REQUIRED','delivery code alone is not cash evidence');
 reset role;
 perform pg_temp.check((select payment_status='pending_collection' from public.order_payments where order_id=o),'delivery proof alone does not collect');
 -- Wrong code limits persist across independent completion requests.
 bad:=case when code='00000000' then '00000001' else '00000000' end;
 set local role authenticated;
 for n in 1..5 loop
  perform pg_temp.check(public.order_complete_cod_delivery(o,bad,205000,true,gen_random_uuid())->>'code'='VERIFICATION_INCORRECT','wrong code rejected '||n);
 end loop;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='ATTEMPTS_EXHAUSTED','correct code cannot bypass exhausted credential');
 reset role;
 perform pg_temp.check((select failed_attempts=5 from orders_private.delivery_verification_guards where order_id=o),'failed-attempt counter recorded');
 old_code:=code;
 update orders_private.delivery_verification_guards set last_issued_at=clock_timestamp()-interval '31 seconds' where order_id=o;
 perform set_config('request.jwt.claim.sub',customer::text,true);
 r:=public.order_create_delivery_code(o,gen_random_uuid());code:=r->>'delivery_code';v:=(r->>'verification_id')::uuid;
 perform pg_temp.check(code<>old_code,'rotation cannot regenerate a historical order code');
 perform set_config('request.jwt.claim.sub',rider::text,true);
 perform pg_temp.check(public.order_complete_cod_delivery(o,old_code,205000,true,gen_random_uuid())->>'code'='VERIFICATION_INCORRECT','old code replay rejected');
 update orders_private.delivery_confirmation_credentials set issued_at=clock_timestamp()-interval '6 minutes',expires_at=clock_timestamp()-interval '1 second' where id=v;
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='VERIFICATION_EXPIRED','expired verification rejected');
 update orders_private.delivery_verification_guards set last_issued_at=clock_timestamp()-interval '31 seconds' where order_id=o;
 perform set_config('request.jwt.claim.sub',customer::text,true);
 r:=public.order_create_delivery_code(o,gen_random_uuid());code:=r->>'delivery_code';v:=(r->>'verification_id')::uuid;
 insert into orders_private.cod_customer_attestations(order_id,assignment_id,customer_id,request_id,amount_paise,attested_at,expires_at)
  select o,id,customer,gen_random_uuid(),205000,clock_timestamp()-interval '6 minutes',clock_timestamp()-interval '1 second'
  from public.delivery_assignments where order_id=o and status='assigned';
 perform set_config('request.jwt.claim.sub',rider::text,true);
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='CASH_ACK_EXPIRED','expired cash acknowledgment rejected separately');
 perform set_config('request.jwt.claim.sub',customer::text,true);
 set local role authenticated;
 r:=public.order_acknowledge_cod_tendered(o,true,cash_req);
 perform pg_temp.check(r->>'status'='ACKNOWLEDGED' and (r->>'amount_paise')::bigint=205000,'customer cash evidence uses historical amount');
 perform pg_temp.check(public.order_acknowledge_cod_tendered(o,true,cash_req)=r,'cash acknowledgment retry idempotent');
 reset role;
 perform pg_temp.check((select payment_status='pending_collection' from public.order_payments where order_id=o),'customer attestation does not mark paid');
 perform set_config('request.jwt.claim.sub',rider::text,true);
 -- Test revoked assignment without retaining an unauthorized post-pickup reassignment.
 begin
  update public.delivery_assignments set status='revoked' where order_id=o and status='assigned';
  ok:=pg_temp.rejects(format('select public.order_complete_cod_delivery(%L,%L,205000,true,gen_random_uuid())',o,code),'42501');
  raise exception 'rollback synthetic revoked-state probe' using errcode='P0002';
 exception when no_data_found then null;end;
 perform pg_temp.check(ok,'revoked assignment denied');
 perform pg_temp.check(public.rider_withdraw_delivery((select id from public.delivery_assignments where order_id=o and status='assigned'),'after pickup')->>'code'='ASSIGNMENT_NOT_RELEASABLE','ordinary post-pickup withdrawal remains blocked');
 -- Missing verified pickup is tested on a different isolated synthetic order.
 insert into public.delivery_assignments(order_id,partner_id,status) values(o2,other,'assigned') returning id into aid;
 update public.orders set order_status='out_for_delivery' where id=o2;
 perform set_config('request.jwt.claim.sub',other::text,true);
 perform pg_temp.check(public.order_complete_cod_delivery(o2,'00000000',205000,true,gen_random_uuid())->>'code'='NO_VERIFIED_PICKUP','no pickup receipt rejected');
 update public.orders set order_status='ready_for_delivery' where id=o2;
 update public.delivery_assignments set status='revoked' where id=aid;
 perform set_config('request.jwt.claim.sub',rider::text,true);
 req:=gen_random_uuid();
 ex:=public.order_report_delivery_exception(o,'RECIPIENT_UNAVAILABLE',req);
 perform pg_temp.check(ex->>'status'='RECORDED','unavailable recipient creates audit request');
 perform pg_temp.check(public.order_report_delivery_exception(o,'RECIPIENT_UNAVAILABLE',req)=ex,'exception retry deduplicated');
 perform pg_temp.check((select order_status='out_for_delivery' from public.orders where id=o),'exception never silently delivers');
 perform set_config('myoon.delivery.fail','on',true);
 set local role authenticated;
 perform pg_temp.check(pg_temp.rejects(format('select public.order_complete_cod_delivery(%L,%L,205000,true,%L)',o,code,done_req),'P0002'),'partial database failure propagates');
 reset role;
 perform pg_temp.check((select count(*)=0 from orders_private.cod_collection_receipts),'failure rolls back immutable receipt');
 perform pg_temp.check((select consumed_at is null from orders_private.delivery_confirmation_credentials where id=v),'failure rolls back code consumption');
 perform pg_temp.check((select payment_status='pending_collection' and collected_at is null from public.order_payments where order_id=o),'failure rolls back collection');
 perform pg_temp.check((select order_status='out_for_delivery' from public.orders where id=o),'failure rolls back Delivered state');
 perform pg_temp.check((select count(*)=1 from public.delivery_assignments where order_id=o and status='assigned'),'failure rolls back rider release');
 perform set_config('myoon.delivery.fail','off',true);
 set local role authenticated;
 original:=public.order_complete_cod_delivery(o,code,205000,true,done_req);
 perform pg_temp.check(original->>'status'='COMPLETED','verified delivery and independent COD evidence complete');
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,done_req)=original,'network retry exact original result');
 perform pg_temp.check(public.order_get_cod_completion_result(done_req)=original,'collector can recover committed result without retaining the code');
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205001,true,done_req)->>'code'='REQUEST_MISMATCH','mismatched successful retry rejected');
 perform pg_temp.check(public.order_complete_cod_delivery(o,code,205000,true,gen_random_uuid())->>'code'='ORDER_ALREADY_DELIVERED','new request cannot collect delivered order twice');
 reset role;
 perform pg_temp.check((select count(*)=1 from orders_private.cod_collection_receipts where order_id=o),'exactly one COD receipt');
 perform pg_temp.check((select count(*)=1 from public.order_status_events where order_id=o and to_status='delivered'),'exactly one Delivered event');
 perform pg_temp.check((select count(*)=1 from public.delivery_assignments where order_id=o and status='completed'),'assignment completed exactly once');
 perform pg_temp.check((select count(*)=0 from public.delivery_assignments where partner_id=rider and status='assigned'),'rider active slot released');
 perform pg_temp.check((select collected_by_partner_id=rider and collected_at is not null and payment_status='collected' and reconciled_at is null and reconciled_by is null from public.order_payments where order_id=o),'collection recorded separately from reconciliation');
 perform pg_temp.check((select amount_paise=205000 and collector_id=rider and collected_at=(original->>'collected_at')::timestamptz from orders_private.cod_collection_receipts where order_id=o),'immutable receipt amount collector and timestamp exact');
 perform pg_temp.check((select consumed_at is not null from orders_private.delivery_confirmation_credentials where id=v),'winning credential consumed');
 perform pg_temp.check(not exists(select 1 from public.delivery_offers where order_id=o and status='offered'),'outstanding offers invalidated');
 perform pg_temp.check(pg_temp.rejects('update orders_private.cod_collection_receipts set amount_paise=1','42501'),'COD receipt immutable');
 perform pg_temp.check(pg_temp.rejects('update orders_private.cod_customer_attestations set amount_paise=1','42501'),'cash evidence immutable');
 perform set_config('request.jwt.claim.sub',customer::text,true);
 set local role authenticated;
 perform pg_temp.check(public.order_get_cod_completion_result(done_req)->>'status'='NOT_FOUND','receipt recovery cannot expose another account collection');
 r:=public.order_details(o);
 perform pg_temp.check(r->'order'->>'status'='delivered' and r->'order'->>'payment_status'='collected','Order Details shows delivered and collected');
 perform pg_temp.check(r->'order'->'delivery_partner'='null'::jsonb,'delivered contact controls masked');
 perform pg_temp.check((select count(*)=0 from public.delivery_partners where user_id=rider),'direct rider contact RLS revoked');
 perform pg_temp.check(exists(select 1 from jsonb_array_elements(public.orders_list(20,0)->'orders') x where x->>'id'=o::text and x->>'status'='delivered'),'Orders List remains compatible');
 perform pg_temp.check(public.order_report_delivery_exception(o,'PAYMENT_DISPUTE',gen_random_uuid())->>'status'='RECORDED','post-delivery dispute requests review without refund or status override');
 reset role;
 -- Same rider can accept a later order after successful delivery.
 update public.rider_presence set last_seen_at=clock_timestamp() where user_id=rider;
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 perform public.order_dispatch_create_wave(o2,1);
 select id into f from public.delivery_offers where order_id=o2 and partner_id=rider;
 perform set_config('request.jwt.claim.sub',rider::text,true);
 perform pg_temp.check(public.order_claim_delivery(f)->>'status'='ASSIGNED','released rider can take another delivery');
end $$;
select pg_temp.check(items is not null and items=(select jsonb_agg(to_jsonb(x) order by id) from public.order_items x),'historical item snapshots unchanged') from baseline;
select pg_temp.check(inventory is not null and inventory=(select jsonb_agg(to_jsonb(x) order by id) from public.product_offers x),'inventory unchanged') from baseline;
select pg_temp.check(money=(select jsonb_agg(jsonb_build_array(id,subtotal_paise,tax_paise,delivery_fee_paise,total_payable_paise,cgst_paise,sgst_paise,igst_paise) order by id) from public.orders),'historical GST delivery charges and totals unchanged') from baseline;
select count(*) passed,0 failed from checks;
rollback;
