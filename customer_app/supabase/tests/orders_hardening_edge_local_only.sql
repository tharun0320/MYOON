\set ON_ERROR_STOP on
begin;
create temporary table checks(label text);
create function pg_temp.check(ok boolean,label text) returns void language plpgsql security definer as $$
begin if ok is not true then raise exception 'FAIL: %',label;end if;insert into pg_temp.checks values(label);raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(q text,c text) returns boolean language plpgsql as $$begin execute q;return false;exception when others then return sqlstate=c;end $$;
create function pg_temp.inject_conflict() returns trigger language plpgsql as $$
begin if current_setting('hardening.inject',true) in ('40001','40P01') then raise exception 'Injected transaction conflict' using errcode=current_setting('hardening.inject');end if;return new;end $$;
create trigger test_transaction_conflict before insert on public.delivery_offers for each row execute function pg_temp.inject_conflict();
do $$ declare a uuid:='d1000000-0000-0000-0000-000000000001';c uuid:='a0000000-0000-0000-0000-000000000001';
 o uuid:='f1000001-0000-0000-0000-000000000001';o2 uuid:='f1000001-0000-0000-0000-000000000002';o3 uuid:='f1000001-0000-0000-0000-000000000003';
 eid uuid;f uuid;r jsonb;kind text;sig text;rel text;begin
 foreach rel in array array['device_token_transfers','device_token_ownership_events','notification_delivery_attempts','notification_recovery_events'] loop
  perform pg_temp.check((select relrowsecurity from pg_class where oid=('orders_private.'||rel)::regclass)
   and not has_table_privilege('authenticated','orders_private.'||rel,'select,insert,update,delete'),'private RLS: '||rel);
 end loop;
 foreach sig in array array['orders_private.expire_stale_offers(uuid,integer)','orders_private.cron_dispatch_worker(integer)',
  'orders_private.process_order_dispatch_fallback(uuid)','orders_private.enqueue_notification(text,uuid,uuid,text,text,text,text,jsonb)','orders_private.process_notification_outbox(integer,boolean)'] loop
  perform pg_temp.check(not has_function_privilege('authenticated',sig,'execute'),'no worker execute grant: '||sig);
 end loop;
 perform pg_temp.check(pg_temp.rejects('select orders_private.process_notification_outbox(0,false)','22023'),'invalid worker batch rejected');
 perform pg_temp.check(pg_temp.rejects('select orders_private.expire_stale_offers(null,501)','22023'),'expiration batch bounded');
 perform pg_temp.check(pg_temp.rejects('select orders_private.cron_dispatch_worker(null)','22023'),'scheduler batch cannot bypass bound with NULL');
 -- Historic payload can remain private without leaking through the new read boundary.
 insert into orders_private.notification_outbox(idempotency_key,order_id,recipient_user_id,recipient_role,realtime_topic,event_type,payload)
 values('hardening-legacy-payload',o,a,'rider','test:legacy','rider_new_offer',jsonb_build_object('order_id',o,'phone','TEST PRIVATE','destination_postal_code','TEST PRIVATE','delivery_code','TEST PRIVATE','store_name',jsonb_build_object('secret','TEST PRIVATE'))) returning id into eid;
 perform set_config('request.jwt.claim.sub',a::text,true);
 set local role authenticated;
 r:=public.rider_get_notifications(100);
 perform pg_temp.check(exists(select 1 from jsonb_array_elements(r->'notifications') z where z->>'id'=eid::text
  and z->'payload'=jsonb_build_object('order_id',o)),'legacy sensitive and nested payload sanitized on read');
 perform pg_temp.check(pg_temp.rejects('select orders_private.safe_notification_payload(''{}'')','42501'),'sanitizer does not broaden private helper access');
 reset role;
 perform set_config('request.jwt.claim.sub',c::text,true);
 perform set_config('orders.internal_caller','true',true);
 set local role authenticated;
 perform pg_temp.check(pg_temp.rejects(format('select orders_private.create_dispatch_wave(%L,1)',o),'42501'),'caller setting cannot spoof staff');
 perform pg_temp.check(pg_temp.rejects('select public.dispatch_cron_tick(20)','42501'),'caller setting cannot spoof scheduler');
 perform pg_temp.check(pg_temp.rejects('select public.notification_outbox_process(10,false)','42501'),'caller setting cannot spoof outbox worker');
 reset role;
 set local role anon;
 perform pg_temp.check(pg_temp.rejects('select public.rider_get_notifications(20)','42501'),'actual anonymous read denied');
 perform pg_temp.check(pg_temp.rejects('select public.rider_register_device_token(''synthetic-anonymous-token'',''android'')','42501'),'actual anonymous token registration denied');
 reset role;
 update public.rider_presence set last_seen_at=clock_timestamp();
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 perform set_config('hardening.inject','40001',true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_dispatch_create_wave(%L,1)',o2),'40001'),'real serialization SQLSTATE not rewritten by wrapper');
 perform set_config('hardening.inject','40P01',true);
 perform pg_temp.check(pg_temp.rejects(format('select public.order_dispatch_create_wave(%L,1)',o2),'40P01'),'real deadlock SQLSTATE not rewritten by wrapper');
 perform set_config('hardening.inject','',true);
 insert into public.delivery_offers(order_id,partner_id,wave_number,distance_meters,expires_at)
 values(o3,a,1,1,clock_timestamp()+interval '1 hour') returning id into f;
 perform set_config('request.jwt.claim.sub',a::text,true);
 foreach kind in array array['future','stale','empty','offline'] loop
  update public.rider_presence set location=case when kind='empty' then extensions.st_geogfromtext('POINT EMPTY') else extensions.st_geogfromtext('POINT(80.2345 13.0415)') end,
   last_seen_at=case when kind='future' then clock_timestamp()+interval '1 hour' when kind='stale' then clock_timestamp()-interval '2 minutes' else clock_timestamp() end,
   is_online=(kind<>'offline') where user_id=a;
  perform pg_temp.check(public.order_claim_delivery(f)->>'code'='RIDER_UNAVAILABLE','claim shares GPS rejection: '||kind);
 end loop;
 perform public.rider_update_presence(13.0415,80.2345,true);
 perform pg_temp.check(public.order_claim_delivery(f)->>'status'='ASSIGNED','valid GPS and approved coverage still accept');
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 begin perform public.order_dispatch_create_wave(o3,1);raise exception 'unexpected assigned dispatch';
 exception when object_not_in_prerequisite_state then perform pg_temp.check(true,'assigned-order dispatch is permanent 55000');end;
 perform public.order_dispatch_create_wave(o,1);
 begin perform public.order_dispatch_create_wave(o,2);raise exception 'unexpected premature wave';
 exception when object_not_in_prerequisite_state then perform pg_temp.check(true,'active-wave rejection is permanent 55000');end;
 -- Abandoned-event visibility must not return raw provider error text or private payload.
 update orders_private.notification_outbox set status='abandoned',attempts=3,last_error='TEST PRIVATE provider response' where id=eid;
 insert into public.admin_users(user_id,role,is_active) values(c,'support_admin',true);
 perform set_config('request.jwt.claim.sub',c::text,true);
 set local role authenticated;
 r:=public.admin_list_notification_failures(100);
 perform pg_temp.check(not exists(select 1 from jsonb_array_elements(r->'events') z where z?'payload' or z?'last_error'),'admin queue API omits secret-bearing raw errors/payload');
 perform pg_temp.check(pg_temp.rejects(format('select public.admin_retry_notification(%L,gen_random_uuid(),''arbitrary free text'')',eid),'22023'),'recovery reasons are bounded codes');
 reset role;
end $$;
select count(*) passed,0 failed from checks;
rollback;
