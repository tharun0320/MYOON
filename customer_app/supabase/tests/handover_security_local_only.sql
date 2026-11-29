\set ON_ERROR_STOP on
begin;
create temporary table checks(label text);
create function pg_temp.check(ok boolean,label text) returns void language plpgsql security definer as $$
begin if ok is not true then raise exception 'FAIL: %',label;end if;insert into pg_temp.checks values(label);raise notice 'PASS: %',label;end $$;
create function pg_temp.rejects(q text,code text) returns boolean language plpgsql as $$
begin execute q;return false;exception when others then return sqlstate=code;end $$;
do $$ declare
 o uuid:='f1000001-0000-0000-0000-000000000001'; u uuid:='a0000000-0000-0000-0000-000000000001';
 rider uuid:='d1000000-0000-0000-0000-000000000001'; n uuid;r jsonb;before_attempts integer;
begin
 perform pg_temp.check(not has_function_privilege('authenticated','orders_private.dispatch_wave_internal(uuid,integer)','execute'),'scheduler engine execute revoked');
 perform pg_temp.check(not has_function_privilege('authenticated','orders_private.cron_dispatch_worker(integer)','execute'),'private scheduler execute revoked');
 perform pg_temp.check(not has_function_privilege('authenticated','public.dispatch_cron_tick(integer)','execute'),'public scheduler wrapper execute revoked');
 perform pg_temp.check(not has_function_privilege('authenticated','public.notification_outbox_process(integer,boolean)','execute'),'outbox wrapper execute revoked');
 perform pg_temp.check(not exists(select 1 from pg_proc where proname in ('acknowledge_handover','confirm_handover','retire_pending_handovers','dispatch_wave_internal') and not ('search_path=""'=any(proconfig))),'new definer paths fixed');
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform set_config('orders.internal_caller','true',true);
 set local role authenticated;
 perform pg_temp.check(pg_temp.rejects(format('select orders_private.create_dispatch_wave(%L,1)',o),'42501'),'GUC cannot grant staff dispatch');
 perform pg_temp.check(pg_temp.rejects(format('select public.order_dispatch_create_wave(%L,1)',o),'42501'),'GUC cannot bypass public dispatch');
 perform pg_temp.check(pg_temp.rejects(format('select orders_private.dispatch_wave_internal(%L,1)',o),'42501'),'GUC cannot reach internal engine');
 perform pg_temp.check(pg_temp.rejects('select public.dispatch_cron_tick(20)','42501'),'GUC cannot start scheduler');
 perform pg_temp.check(pg_temp.rejects('select public.notification_outbox_process(50,false)','42501'),'GUC cannot process outbox');
 reset role;
 update public.rider_presence set last_seen_at=clock_timestamp();
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 perform set_config('orders.internal_caller','false',true);
 set local role authenticated;
 r:=public.order_dispatch_create_wave(o,1);
 perform pg_temp.check(r->>'status'='OFFERS_DISPATCHED','legitimate staff dispatch independent of GUC');
 reset role;
 select id into n from orders_private.notification_outbox where order_id=o order by id limit 1;
 perform pg_temp.check(n is not null,'real dispatch creates transactional synthetic outbox');
 -- Duplicate enqueue does not create another durable notification.
 select attempts into before_attempts from orders_private.notification_outbox where id=n;
 perform orders_private.enqueue_notification(idempotency_key,order_id,recipient_user_id,recipient_role,channel,realtime_topic,event_type,payload)
  from orders_private.notification_outbox where id=n;
 perform pg_temp.check((select count(*)=1 from orders_private.notification_outbox x join orders_private.notification_outbox y on x.idempotency_key=y.idempotency_key where y.id=n),'outbox enqueue idempotency');
 -- Simulated crash after worker mutations: transaction sub-block rollback restores queue.
 begin
  perform orders_private.process_notification_outbox(50,false);
  raise exception 'simulated process failure' using errcode='P0002';
 exception when no_data_found then null;end;
 perform pg_temp.check((select status='pending' and attempts=before_attempts from orders_private.notification_outbox where id=n),'outbox worker failure rolls back delivery marker');
 r:=orders_private.process_notification_outbox(50,true);
 perform pg_temp.check((r->>'failed')::integer>0,'outbox retryable failure recorded');
 perform pg_temp.check((select status='failed' and attempts=1 and next_attempt_at>clock_timestamp() from orders_private.notification_outbox where id=n),'retry backoff scheduled');
 -- Force only synthetic retry eligibility to exercise the configured 3-attempt boundary.
 update orders_private.notification_outbox set next_attempt_at=clock_timestamp()-interval '1 second' where status='failed';
 perform orders_private.process_notification_outbox(50,true);
 update orders_private.notification_outbox set next_attempt_at=clock_timestamp()-interval '1 second' where status='failed';
 perform orders_private.process_notification_outbox(50,true);
 perform pg_temp.check((select status='abandoned' and attempts=max_attempts from orders_private.notification_outbox where id=n),'bounded retries become abandoned');
 perform orders_private.process_notification_outbox(50,false);
 perform pg_temp.check((select status='abandoned' from orders_private.notification_outbox where id=n),'abandoned records not silently re-delivered');
 -- New synthetic entry exercises successful sink delivery and duplicate polling.
 n:=orders_private.enqueue_notification('7d-success',o,rider,'rider','push_only','synthetic:7d','rider_new_offer','{}');
 perform orders_private.process_notification_outbox(50,false);
 perform orders_private.process_notification_outbox(50,false);
 perform pg_temp.check((select status='delivered' and attempts=1 from orders_private.notification_outbox where id=n),'duplicate worker polling does not redeliver committed synthetic sink');
 -- Fresh generation: prior-wave exclusion is generation-scoped, not a 3-6km annulus.
 update public.orders set dispatch_generation=dispatch_generation+1 where id=o;
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 r:=public.order_dispatch_create_wave(o,1);
 update public.delivery_offers set expires_at=clock_timestamp()-interval '1 second' where order_id=o and dispatch_generation=2;
 r:=orders_private.process_order_dispatch_fallback(o);
 perform pg_temp.check(r->>'status'='WAVE_2_DISPATCHED','authorized private fallback still reaches Wave 2');
 perform pg_temp.check(not exists(select 1 from public.delivery_offers a join public.delivery_offers b on a.order_id=b.order_id and a.partner_id=b.partner_id and a.dispatch_generation=b.dispatch_generation where a.order_id=o and a.dispatch_generation=2 and a.wave_number=1 and b.wave_number=2),'Wave 2 excludes all already offered riders in same generation');
 -- These 017 client adapters remain blocked, not falsely claimed as functional JWT APIs.
 perform set_config('request.jwt.claim.sub',rider::text,true);
 set local role authenticated;
 perform pg_temp.check(pg_temp.rejects('select public.rider_get_notifications(20)','42501'),'existing notification read permission gap reproduced safely');
 perform pg_temp.check(pg_temp.rejects('select public.rider_register_device_token(''synthetic-7d-token'',''android'')','42501'),'existing token RPC grant gap reproduced safely');
 reset role;
end $$;
select count(*) passed,0 failed from checks;
rollback;
