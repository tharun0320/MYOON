-- MYOON Step 7C Rollback & Recovery Test: Local only
-- Verifies clean removal and re-application of proposal 017 objects.

\set ON_ERROR_STOP 1

do $$
declare
  v_count integer;
begin
  -- 1. Verify Proposal 017 objects exist
  select count(*) into v_count
  from information_schema.tables
  where table_schema in ('public', 'orders_private')
    and table_name in ('delivery_admin_escalations', 'fcm_device_tokens', 'notification_outbox');
  assert v_count = 3, 'Rollback precondition failed: Proposal 017 tables not found';

  raise notice 'PASS: Proposal 017 tables verified before rollback';
end $$;

-- 2. Drop Proposal 017 objects in reverse dependency order
drop trigger if exists trg_delivery_offer_created on public.delivery_offers;
drop trigger if exists trg_delivery_offer_status_changed on public.delivery_offers;
drop trigger if exists trg_assignment_event_created on orders_private.delivery_assignment_events;
drop trigger if exists trg_admin_escalation_created on public.delivery_admin_escalations;

drop function if exists public.dispatch_cron_tick(integer);
drop function if exists public.notification_outbox_process(integer, boolean);
drop function if exists public.rider_register_device_token(text, text);
drop function if exists public.rider_unregister_device_token(text);
drop function if exists public.admin_list_dispatch_escalations(text);
drop function if exists public.admin_resolve_dispatch_escalation(uuid, text, text);
drop function if exists public.rider_get_notifications(integer);

drop function if exists orders_private.resolve_dispatch_escalation(uuid, text, text);
drop function if exists orders_private.register_device_token(text, text);
drop function if exists orders_private.unregister_device_token(text);
drop function if exists orders_private.process_notification_outbox(integer, boolean);
drop function if exists orders_private.cron_dispatch_worker(integer);
drop function if exists orders_private.process_order_dispatch_fallback(uuid);
drop function if exists orders_private.expire_stale_offers(uuid, integer);
drop function if exists orders_private.enqueue_notification(text, uuid, uuid, text, text, text, text, jsonb);

drop function if exists orders_private.trg_delivery_offer_created();
drop function if exists orders_private.trg_delivery_offer_status_changed();
drop function if exists orders_private.trg_assignment_event_created();
drop function if exists orders_private.trg_admin_escalation_created();

drop table if exists orders_private.notification_outbox cascade;
drop table if exists public.fcm_device_tokens cascade;
drop table if exists public.delivery_admin_escalations cascade;

do $$
declare
  v_count integer;
begin
  -- 3. Confirm clean removal
  select count(*) into v_count
  from information_schema.tables
  where table_schema in ('public', 'orders_private')
    and table_name in ('delivery_admin_escalations', 'fcm_device_tokens', 'notification_outbox');
  assert v_count = 0, 'Rollback failed: tables still exist after drop';

  raise notice 'PASS: Proposal 017 objects cleanly dropped';
end $$;

-- 4. Re-apply Proposal 017
\i /tmp/017_dispatch_fallback_and_notifications.sql

do $$
declare
  v_count integer;
begin
  -- 5. Confirm recovery
  select count(*) into v_count
  from information_schema.tables
  where table_schema in ('public', 'orders_private')
    and table_name in ('delivery_admin_escalations', 'fcm_device_tokens', 'notification_outbox');
  assert v_count = 3, 'Recovery failed: tables not restored';

  raise notice 'PASS: Proposal 017 successfully recovered after rollback';
end $$;
