\set ON_ERROR_STOP on
begin;
create temporary table checks(label text);
create function pg_temp.check(p_ok boolean,p_label text) returns void
language plpgsql security definer as $$ begin
  if p_ok is not true then raise exception 'FAIL: %',p_label; end if;
  insert into pg_temp.checks values(p_label); raise notice 'PASS: %',p_label;
end $$;
create temporary table baseline as select
  (select jsonb_agg(to_jsonb(x) order by id) from public.order_payments x) payments,
  (select jsonb_agg(to_jsonb(x) order by id) from public.order_items x) items,
  (select jsonb_agg(to_jsonb(x) order by id) from public.product_offers x) inventory,
  (select jsonb_agg(jsonb_build_array(id,subtotal_paise,tax_paise,delivery_fee_paise,total_payable_paise) order by id) from public.orders) financials;
select pg_temp.check(payments is not null,'nonempty payment snapshot') from baseline;
select pg_temp.check(items is not null,'nonempty item snapshot') from baseline;
select pg_temp.check(inventory is not null,'nonempty inventory snapshot') from baseline;
do $$ declare o uuid:='f1000001-0000-0000-0000-000000000001';
  a uuid:='d1000000-0000-0000-0000-000000000001'; b uuid:='d1000000-0000-0000-0000-000000000002';
  c uuid:='a0000000-0000-0000-0000-000000000001';
  offer_a uuid; offer_b uuid; aid uuid; new_offer uuid; r jsonb; n integer;
begin
  perform pg_temp.check(not has_function_privilege('anon','public.order_claim_delivery(uuid)','execute'),'anonymous RPC grant denied');
  perform pg_temp.check(not has_table_privilege('authenticated','public.delivery_assignments','insert,update,delete'),'assignment DML revoked');
  perform pg_temp.check(not has_table_privilege('authenticated','public.delivery_offers','insert,update,delete'),'offer DML revoked');
  perform pg_temp.check(not has_table_privilege('authenticated','orders_private.delivery_assignment_events','select,insert,update,delete'),'audit private');
  perform pg_temp.check(not exists(select 1 from pg_proc where pronamespace in ('public'::regnamespace,'orders_private'::regnamespace)
    and proname in ('order_claim_delivery','claim_delivery','release_delivery','rider_withdraw_delivery','order_revoke_delivery','audit_delivery_assignment','close_delivery_on_terminal_order')
    and (proconfig is null or not ('search_path=""'=any(proconfig)))),'new functions fixed empty search path');
  perform set_config('request.jwt.claim.sub','',true);
  begin perform public.order_claim_delivery(gen_random_uuid()); raise exception 'auth allowed';
    exception when insufficient_privilege then perform pg_temp.check(true,'missing identity rejected'); end;
  perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
  r:=public.order_dispatch_create_wave(o,1);
  perform pg_temp.check(r->>'status'='OFFERS_DISPATCHED','dispatch offers before claim');
  select id into offer_a from public.delivery_offers where order_id=o and partner_id=a;
  select id into offer_b from public.delivery_offers where order_id=o and partner_id=b;
  -- Existing broadcast placeholder must be converted in place.
  insert into public.delivery_assignments(order_id,status) values(o,'broadcast') returning id into aid;
  perform set_config('request.jwt.claim.sub',c::text,true);
  set local role authenticated;
  perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'='null'::jsonb,'contact null before acceptance');
  reset role;
  perform set_config('request.jwt.claim.sub',a::text,true);
  set local role authenticated;
  perform pg_temp.check((select count(*)=0 from public.orders where id=o),'rider cannot read address before assignment');
  perform pg_temp.check(not ((public.rider_get_active_offers()->'offers'->0) ? 'address_line1'),'offers omit full address');
  begin perform public.order_claim_delivery(offer_b); raise exception 'foreign allowed';
    exception when insufficient_privilege then perform pg_temp.check(true,'foreign offer rejected'); end;
  begin perform public.order_claim_delivery(null); raise exception 'null allowed';
    exception when invalid_parameter_value then perform pg_temp.check(true,'null offer rejected'); end;
  reset role;
  update public.delivery_partners set is_verified=false where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_INELIGIBLE','unverified rider rejected');
  update public.delivery_partners set is_verified=true,is_active=false where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_INELIGIBLE','inactive rider rejected');
  update public.delivery_partners set is_active=true where user_id=a;
  update public.rider_presence set is_online=false where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_UNAVAILABLE','offline rider rejected');
  update public.rider_presence set is_online=true,last_seen_at=clock_timestamp()-interval '5 min' where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_UNAVAILABLE','stale presence rejected');
  update public.rider_presence set last_seen_at=clock_timestamp()+interval '5 min' where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_UNAVAILABLE','future presence rejected');
  update public.rider_presence set last_seen_at=clock_timestamp(),location=extensions.st_geogfromtext('POINT(80.5 13.5)') where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_OUTSIDE_COVERAGE','current location rechecked');
  update public.rider_presence set location=extensions.st_geogfromtext('POINT(80.2345 13.0415)') where user_id=a;
  update public.delivery_zones set is_active=false;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='RIDER_OUTSIDE_COVERAGE','inactive zones rejected');
  update public.delivery_zones set is_active=true;
  update public.delivery_offers set expires_at=clock_timestamp()-interval '1 second' where id=offer_a;
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='OFFER_EXPIRED','server expiry enforced');
  perform pg_temp.check((select status='expired' from public.delivery_offers where id=offer_a),'expired offer retired');
  -- Fresh fixture offer, not a revived expired request.
  insert into public.delivery_offers(order_id,partner_id,wave_number,distance_meters,expires_at)
    values(o,a,2,10,clock_timestamp()+interval '30 seconds') returning id into offer_a;
  select count(*) into n from public.order_status_events where order_id=o;
  set local role authenticated;
  r:=public.order_claim_delivery(offer_a);
  perform pg_temp.check(r->>'status'='ASSIGNED','eligible rider accepts');
  perform pg_temp.check((r->>'assignment_id')::uuid=aid,'broadcast placeholder converted');
  perform pg_temp.check(r->>'order_status'='ready_for_delivery','acceptance stays ready');
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'status'='ALREADY_ASSIGNED','winning retry idempotent');
  perform pg_temp.check((select count(*)=1 from public.orders where id=o),'assigned rider address authorized');
  reset role;
  perform pg_temp.check((select count(*)=n from public.order_status_events where order_id=o),'primary timeline unchanged');
  perform pg_temp.check((select count(*)=1 from orders_private.delivery_assignment_events where assignment_id=aid),'single acceptance audit');
  perform pg_temp.check((select status='claimed' from public.delivery_offers where id=offer_a),'winner consumed');
  perform pg_temp.check((select status='cancelled' from public.delivery_offers where id=offer_b),'competitor invalidated');
  perform set_config('request.jwt.claim.sub',b::text,true);
  set local role authenticated;
  perform pg_temp.check(public.order_claim_delivery(offer_b)->>'code'='ORDER_ALREADY_ASSIGNED','loser deterministic');
  begin perform public.rider_withdraw_delivery(aid,'foreign'); raise exception 'withdraw allowed';
    exception when insufficient_privilege then perform pg_temp.check(true,'unrelated rider withdrawal denied'); end;
  begin perform orders_private.release_delivery(aid,'null mode',null); raise exception 'null mode allowed';
    exception when invalid_parameter_value then perform pg_temp.check(true,'nullable admin mode cannot bypass authorization'); end;
  reset role;
  perform set_config('request.jwt.claim.sub',c::text,true);
  set local role authenticated;
  perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'->>'name'='Rider One','details only winning contact');
  perform pg_temp.check((select count(*)=1 from public.delivery_partners where user_id in (a,b)),'customer RLS only assigned partner');
  begin perform public.order_revoke_delivery(aid,'customer'); raise exception 'customer allowed';
    exception when insufficient_privilege then perform pg_temp.check(true,'customer revoke denied'); end;
  reset role;
  update public.delivery_partners set is_verified=false where user_id=a;
  set local role authenticated;
  perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'='null'::jsonb,'unverified contact masked immediately');
  perform pg_temp.check((select count(*)=0 from public.delivery_partners where user_id in (a,b)),'unverified direct contact masked');
  reset role;
  update public.delivery_partners set is_verified=true where user_id=a;
  perform set_config('request.jwt.claim.sub',a::text,true);
  set local role authenticated;
  perform pg_temp.check(public.rider_withdraw_delivery(aid,'synthetic withdrawal')->>'status'='REVOKED','owner withdraw succeeds');
  perform pg_temp.check(public.rider_withdraw_delivery(aid,'retry')->>'status'='ALREADY_REVOKED','withdraw retry idempotent');
  perform pg_temp.check((select count(*)=0 from public.orders where id=o),'old rider address access revoked');
  perform pg_temp.check(public.order_claim_delivery(offer_a)->>'code'='OFFER_INACTIVE','consumed old offer never reusable');
  reset role;
  perform pg_temp.check((select count(*)=2 from orders_private.delivery_assignment_events where assignment_id=aid),'no duplicate revoke audit');
  perform set_config('request.jwt.claim.sub',c::text,true);
  set local role authenticated;
  perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'='null'::jsonb,'withdrawal masks contact');
  reset role;
  perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
  r:=public.order_dispatch_create_wave(o,1);
  perform pg_temp.check(r->>'status'='OFFERS_DISPATCHED','fresh generation dispatch succeeds');
  select id into new_offer from public.delivery_offers where order_id=o and partner_id=b and dispatch_generation=2;
  perform pg_temp.check(new_offer is not null,'same candidate can receive new generation');
  perform set_config('request.jwt.claim.sub',b::text,true);
  set local role authenticated;
  r:=public.order_claim_delivery(new_offer);
  perform pg_temp.check(r->>'status'='ASSIGNED','replacement rider accepts');
  reset role;
  aid:=(r->>'assignment_id')::uuid;
  perform set_config('request.jwt.claim.sub',c::text,true);
  set local role authenticated;
  perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'->>'name'='Rider Two','only replacement contact appears');
  reset role;
  insert into public.admin_users(user_id,role,is_active) values(c,'support_admin',true);
  set local role authenticated;
  perform pg_temp.check(public.order_revoke_delivery(aid,'admin test')->>'status'='REVOKED','admin revoke authorized');
  perform pg_temp.check(public.order_revoke_delivery(aid,'retry')->>'status'='ALREADY_REVOKED','admin revoke retry idempotent');
  reset role;
  perform pg_temp.check((select count(*)=0 from public.delivery_assignments where order_id=o and status='assigned'),'revocation releases assignment');
  -- Transaction failure must roll back assignment, audit and offers together.
  perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
  perform public.order_dispatch_create_wave(o,1);
  select id into new_offer from public.delivery_offers where order_id=o and partner_id=a and dispatch_generation=3;
  perform set_config('request.jwt.claim.sub',a::text,true);
  begin
    perform public.order_claim_delivery(new_offer);
    raise exception 'injected transaction failure' using errcode='P0002';
  exception when no_data_found then null; end;
  perform pg_temp.check((select status='offered' from public.delivery_offers where id=new_offer),'failure rolls back offer mutation');
  perform pg_temp.check((select count(*)=0 from public.delivery_assignments where order_id=o and status='assigned'),'failure rolls back assignment');
  perform pg_temp.check((select count(*)=4 from orders_private.delivery_assignment_events where order_id=o),'failure rolls back audit');
  update public.orders set order_status='delivered' where id=o;
  perform pg_temp.check(public.order_claim_delivery(new_offer)->>'code'='ORDER_NOT_READY','delivered order claim rejected');
  perform set_config('request.jwt.claim.sub',c::text,true);
  perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'='null'::jsonb,'delivered contact suppressed');
  perform pg_temp.check((select count(*)=0 from public.delivery_offers where order_id=o and status='offered'),'terminal order closes outstanding offers');
end $$;
select pg_temp.check(payments is not distinct from (select jsonb_agg(to_jsonb(x) order by id) from public.order_payments x),'payment records unchanged') from baseline;
select pg_temp.check(items is not distinct from (select jsonb_agg(to_jsonb(x) order by id) from public.order_items x),'order items unchanged') from baseline;
select pg_temp.check(inventory is not distinct from (select jsonb_agg(to_jsonb(x) order by id) from public.product_offers x),'inventory unchanged') from baseline;
select pg_temp.check(financials=(select jsonb_agg(jsonb_build_array(id,subtotal_paise,tax_paise,delivery_fee_paise,total_payable_paise) order by id) from public.orders),'server financial snapshots unchanged') from baseline;
select count(*) as passed,0 as failed from checks;
rollback;



