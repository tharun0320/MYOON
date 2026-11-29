\set ON_ERROR_STOP on
begin;
create temporary table edge_checks(label text);
create function pg_temp.check(p_ok boolean,p_label text) returns void
language plpgsql security definer as $$ begin
 if p_ok is not true then raise exception 'FAIL: %',p_label; end if;
 insert into pg_temp.edge_checks values(p_label);raise notice 'PASS: %',p_label;
end $$;
do $$ declare
 o uuid:='f1000001-0000-0000-0000-000000000001';o2 uuid:='f1000001-0000-0000-0000-000000000002';
 a uuid:='d1000000-0000-0000-0000-000000000001';b uuid:='d1000000-0000-0000-0000-000000000002';
 busy uuid:='d1000000-0000-0000-0000-000000000009';
 c uuid:='a0000000-0000-0000-0000-000000000001';f uuid;aid uuid;r jsonb;
begin
 update public.rider_presence set last_seen_at=clock_timestamp();
 insert into public.delivery_offers(order_id,partner_id,wave_number,distance_meters,expires_at)
 values(o,busy,1,10,clock_timestamp()+interval '30 sec') returning id into f;
 perform set_config('request.jwt.claim.sub',busy::text,true);
 set local role authenticated;
 perform pg_temp.check(public.order_claim_delivery(f)->>'code'='RIDER_BUSY','already assigned rider rejected');
 reset role;
 insert into public.delivery_offers(order_id,partner_id,wave_number,distance_meters,expires_at)
 values('f1000001-0000-0000-0000-000000000005',a,1,10,clock_timestamp()+interval '30 sec') returning id into f;
 perform set_config('request.jwt.claim.sub',a::text,true);
 set local role authenticated;
 perform pg_temp.check(public.order_claim_delivery(f)->>'code'='ORDER_NOT_READY','packing order rejected');
 reset role;
 insert into public.delivery_offers(order_id,partner_id,wave_number,distance_meters,expires_at)
 values('f1000001-0000-0000-0000-000000000004',a,1,10,clock_timestamp()+interval '30 sec') returning id into f;
 perform pg_temp.check(public.order_claim_delivery(f)->>'code'='ORDER_NOT_READY','cancelled order rejected');
 insert into public.delivery_offers(order_id,partner_id,wave_number,distance_meters,expires_at,status)
 values(o,a,1,10,clock_timestamp()+interval '30 sec','declined') returning id into f;
 perform pg_temp.check(public.order_claim_delivery(f)->>'code'='OFFER_INACTIVE','declined offer rejected');
 update public.delivery_offers set status='offered' where id=f; -- test setup only
 update public.delivery_dispatch_config set id='pilot' where id='default';
 perform pg_temp.check(public.order_claim_delivery(f)->>'code'='DISPATCH_UNCONFIGURED','missing dispatch policy fails closed');
 update public.delivery_dispatch_config set id='default' where id='pilot';
 update public.stores set location_verified=false where id='00000000-0000-0000-0000-000000000001';
 perform pg_temp.check(public.order_claim_delivery(f)->>'code'='RIDER_OUTSIDE_COVERAGE','unverified pickup blocked');
 update public.stores set location_verified=true where id='00000000-0000-0000-0000-000000000001';
 insert into public.delivery_assignments(order_id,partner_id,status) values(o,a,'assigned') returning id into aid;
 begin insert into public.delivery_assignments(order_id,partner_id,status) values(o,b,'assigned');
  raise exception 'same order duplicate allowed';exception when unique_violation then perform pg_temp.check(true,'one active assignment per order constraint');end;
 begin insert into public.delivery_assignments(order_id,partner_id,status) values(o2,a,'assigned');
  raise exception 'same rider duplicate allowed';exception when unique_violation then perform pg_temp.check(true,'one active assignment per rider constraint');end;
 begin update orders_private.delivery_assignment_events set reason='tamper' where assignment_id=aid;
  raise exception 'audit tamper allowed';exception when insufficient_privilege then perform pg_temp.check(true,'audit append-only trigger');end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 set local role authenticated;
 begin update public.delivery_assignments set partner_id=b where id=aid;raise exception 'DML allowed';
  exception when insufficient_privilege then perform pg_temp.check(true,'actual direct assignment write denied');end;
 begin select * into r from orders_private.delivery_assignment_events limit 1;raise exception 'audit read allowed';
  exception when insufficient_privilege then perform pg_temp.check(true,'actual audit read denied');end;
 reset role;
 perform set_config('request.jwt.claim.sub','b0000000-0000-0000-0000-000000000002',true);
 set local role authenticated;
 perform pg_temp.check(public.order_details(o)->'order'='null'::jsonb,'foreign customer details denied');
 reset role;
 perform set_config('request.jwt.claim.sub',c::text,true);
 set local role authenticated;
 r:=public.orders_list(20,0);
 perform pg_temp.check(exists(select 1 from jsonb_array_elements(r->'orders') x where x->>'id'=o::text and x->'delivery_partner'->>'name'='Rider One'),'history list exposes same authorized current rider');
 reset role;
 update public.orders set order_status='delivered' where id=o;
 perform pg_temp.check((select status='completed' from public.delivery_assignments where id=aid),'delivery completion releases busy rider');
 perform pg_temp.check((select count(*)=2 from orders_private.delivery_assignment_events where assignment_id=aid),'completion audited once');
 set local role authenticated;
 perform pg_temp.check(public.order_details(o)->'order'->'delivery_partner'='null'::jsonb,'completed contact masked');
 reset role;
 insert into public.delivery_assignments(order_id,partner_id,status) values(o2,a,'assigned') returning id into aid;
 update public.orders set order_status='cancelled' where id=o2;
 perform pg_temp.check((select status='revoked' from public.delivery_assignments where id=aid),'cancellation releases rider');
 perform pg_temp.check((select count(*)=2 from orders_private.delivery_assignment_events where assignment_id=aid),'cancellation audited once');
 set local role authenticated;
 perform pg_temp.check(public.order_details(o2)->'order'->'delivery_partner'='null'::jsonb,'cancelled contact masked');
 reset role;
 perform pg_temp.check(not exists(select 1 from public.delivery_assignments where partner_id=a and status='assigned'),'terminal states do not strand rider');
end $$;
select count(*) as passed,0 as failed from edge_checks;
rollback;


