-- Step 7F LOCAL ONLY. Supplement to 011 (both), 012-019. Not a hosted migration.
-- No real FCM/Cron, Flutter integration or production settings.

create function orders_private.notification_identity_allowed() returns boolean
language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.profiles where id=auth.uid())
  and not exists(select 1 from public.delivery_partners where user_id=auth.uid() and (not is_active or not is_verified))
$$;
revoke all on function orders_private.notification_identity_allowed() from public,anon,authenticated;

-- No arbitrary nested/free-text customer material is forwarded to untrusted channels.
create function orders_private.safe_notification_payload(p_payload jsonb) returns jsonb
language sql immutable set search_path='' as $$
 select coalesce(jsonb_object_agg(key,value),'{}'::jsonb)
 from jsonb_each(case when jsonb_typeof(p_payload)='object' then p_payload else '{}'::jsonb end)
 where (key in ('offer_id','order_id','assignment_id','escalation_id')
   and jsonb_typeof(value)='string' and value #>> '{}' ~ '^[0-9a-fA-F-]{36}$')
  or (key in ('order_reference','status','failure_reason') and jsonb_typeof(value)='string'
   and value #>> '{}' ~ '^[A-Za-z0-9_-]{1,100}$')
  or (key='store_name' and jsonb_typeof(value)='string' and length(value #>> '{}')<=160)
  or (key in ('wave_number','dispatch_generation','last_wave_attempted','distance_meters','distance_km')
   and jsonb_typeof(value)='number')
  or (key in ('expires_at','created_at','responded_at','escalated_at')
   and jsonb_typeof(value)='string' and value #>> '{}' ~ '^[0-9TtZz+:. -]{1,50}$')
$$;
revoke all on function orders_private.safe_notification_payload(jsonb) from public,anon,authenticated;

create function orders_private.notifications_owned(p_limit integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r jsonb;begin
 if not orders_private.notification_identity_allowed() then raise exception 'Authorized notification identity required' using errcode='42501';end if;
 if p_limit is null or p_limit not between 1 and 100 then raise exception 'Limit must be 1-100' using errcode='22023';end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id desc),'[]') into r from
  (select id,event_type,orders_private.safe_notification_payload(payload) as payload,created_at,status
   from orders_private.notification_outbox where recipient_user_id=auth.uid()
   order by created_at desc,id desc limit p_limit) x;
 return jsonb_build_object('notifications',r);
end $$;
create or replace function public.rider_get_notifications(p_limit integer default 20) returns jsonb
language sql stable security invoker set search_path='' as $$ select orders_private.notifications_owned(p_limit) $$;
revoke all on function orders_private.notifications_owned(integer) from public,anon,authenticated;
grant execute on function orders_private.notifications_owned(integer) to authenticated;

create table orders_private.device_token_transfers (
 id uuid primary key default gen_random_uuid(),token_id uuid not null references public.fcm_device_tokens(id),
 source_user_id uuid not null references auth.users(id),request_id uuid not null,
 secret_hash bytea not null,created_at timestamptz not null,expires_at timestamptz not null,
 invalidated_at timestamptz,consumed_at timestamptz,target_user_id uuid references auth.users(id),
 check(expires_at>created_at),unique(source_user_id,request_id)
);
create unique index device_token_transfer_one_pending on orders_private.device_token_transfers(token_id)
 where invalidated_at is null and consumed_at is null;
create table orders_private.device_token_ownership_events (
 id uuid primary key default gen_random_uuid(),transfer_id uuid not null unique references orders_private.device_token_transfers(id),
 token_id uuid not null references public.fcm_device_tokens(id),source_user_id uuid not null references auth.users(id),
 target_user_id uuid not null references auth.users(id),changed_at timestamptz not null
);
alter table orders_private.device_token_transfers enable row level security;
alter table orders_private.device_token_ownership_events enable row level security;
revoke all on orders_private.device_token_transfers,orders_private.device_token_ownership_events from public,anon,authenticated;
create trigger device_token_ownership_events_immutable before update or delete on orders_private.device_token_ownership_events
 for each row execute function orders_private.prevent_audit_tampering();
-- Keep owner tombstones. Deletion must not erase ownership or bypass transfer authorization.
revoke insert,update,delete on public.fcm_device_tokens from public,anon,authenticated;

create or replace function orders_private.register_device_token(p_device_token text,p_platform text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r public.fcm_device_tokens%rowtype;begin
 if not orders_private.notification_identity_allowed() then raise exception 'Authorized notification identity required' using errcode='42501';end if;
 if p_device_token is null or length(btrim(p_device_token)) not between 10 and 4096 or p_platform is null or p_platform not in ('android','ios','web') then
  raise exception 'Invalid token or platform' using errcode='22023';end if;
 -- Insert-on-conflict then lock handles simultaneous first registration without takeover.
 insert into public.fcm_device_tokens(user_id,device_token,platform) values(u,btrim(p_device_token),p_platform)
  on conflict(device_token) do nothing;
 select * into r from public.fcm_device_tokens where device_token=btrim(p_device_token) for update;
 if r.user_id<>u then return jsonb_build_object('status','REJECTED','code','TOKEN_OWNERSHIP_REQUIRED');end if;
 update public.fcm_device_tokens set is_active=true,platform=p_platform,last_seen_at=clock_timestamp(),updated_at=clock_timestamp() where id=r.id;
 update orders_private.device_token_transfers set invalidated_at=clock_timestamp() where token_id=r.id and consumed_at is null and invalidated_at is null;
 return jsonb_build_object('status','REGISTERED','token_id',r.id,'user_id',u);
end $$;
create or replace function orders_private.unregister_device_token(p_device_token text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r public.fcm_device_tokens%rowtype;begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_device_token is null or length(btrim(p_device_token)) not between 10 and 4096 then raise exception 'Invalid token' using errcode='22023';end if;
 select * into r from public.fcm_device_tokens where device_token=btrim(p_device_token) and user_id=auth.uid() for update;
 if found then
  update public.fcm_device_tokens set is_active=false,updated_at=clock_timestamp() where id=r.id;
  update orders_private.device_token_transfers set invalidated_at=clock_timestamp() where token_id=r.id and consumed_at is null and invalidated_at is null;
 end if;
 return jsonb_build_object('status','UNREGISTERED');
end $$;

create function orders_private.release_device_token(p_device_token text,p_request_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r public.fcm_device_tokens%rowtype;x orders_private.device_token_transfers%rowtype;s text;t timestamptz;begin
 -- Logout/release remains possible for an inactive/unverified existing owner.
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_request_id is null or p_device_token is null or length(btrim(p_device_token)) not between 10 and 4096 then raise exception 'Token and request UUID required' using errcode='22023';end if;
 select * into r from public.fcm_device_tokens where device_token=btrim(p_device_token) and user_id=u for update;
 if not found then raise exception 'Owned token required' using errcode='42501';end if;
 select * into x from orders_private.device_token_transfers where source_user_id=u and request_id=p_request_id;
 if found then
  if x.token_id<>r.id then raise exception 'Request UUID already bound' using errcode='22023';end if;
  return jsonb_build_object('status','ALREADY_RELEASED','transfer_id',x.id,'expires_at',x.expires_at);
 end if;
 t:=clock_timestamp();s:=encode(extensions.gen_random_bytes(32),'hex');
 update public.fcm_device_tokens set is_active=false,updated_at=t where id=r.id;
 update orders_private.device_token_transfers set invalidated_at=t where token_id=r.id and consumed_at is null and invalidated_at is null;
 insert into orders_private.device_token_transfers(token_id,source_user_id,request_id,secret_hash,created_at,expires_at)
  values(r.id,u,p_request_id,extensions.digest(s,'sha256'),t,t+interval '5 minutes') returning * into x;
 return jsonb_build_object('status','RELEASED','transfer_id',x.id,'transfer_secret',s,'expires_at',x.expires_at);
end $$;
create function orders_private.claim_device_token(p_device_token text,p_platform text,p_transfer_secret text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r public.fcm_device_tokens%rowtype;x orders_private.device_token_transfers%rowtype;t timestamptz;begin
 if not orders_private.notification_identity_allowed() then raise exception 'Authorized notification identity required' using errcode='42501';end if;
 if p_device_token is null or length(btrim(p_device_token)) not between 10 and 4096 or p_platform is null or p_platform not in ('android','ios','web')
  or p_transfer_secret is null or p_transfer_secret !~ '^[a-f0-9]{64}$' then raise exception 'Valid token, platform and transfer proof required' using errcode='22023';end if;
 select * into r from public.fcm_device_tokens where device_token=btrim(p_device_token) for update;
 if not found then return jsonb_build_object('status','REJECTED','code','TRANSFER_INVALID');end if;
 select * into x from orders_private.device_token_transfers where token_id=r.id and secret_hash=extensions.digest(p_transfer_secret,'sha256') for update;
 if not found then return jsonb_build_object('status','REJECTED','code','TRANSFER_INVALID');end if;
 if x.consumed_at is not null then
  if x.target_user_id=u and r.user_id=u then return jsonb_build_object('status','ALREADY_CLAIMED','token_id',r.id);end if;
  return jsonb_build_object('status','REJECTED','code','TRANSFER_USED');end if;
 t:=clock_timestamp();
 if x.invalidated_at is not null or x.expires_at<=t or x.source_user_id<>r.user_id or r.is_active or x.source_user_id=u then
  return jsonb_build_object('status','REJECTED','code','TRANSFER_INVALID');end if;
 update public.fcm_device_tokens set user_id=u,platform=p_platform,is_active=true,last_seen_at=t,updated_at=t where id=r.id;
 update orders_private.device_token_transfers set consumed_at=t,target_user_id=u where id=x.id;
 insert into orders_private.device_token_ownership_events(transfer_id,token_id,source_user_id,target_user_id,changed_at) values(x.id,r.id,x.source_user_id,u,t);
 return jsonb_build_object('status','CLAIMED','token_id',r.id);
end $$;
create function public.notification_release_device_token(p_device_token text,p_request_id uuid) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.release_device_token(p_device_token,p_request_id) $$;
create function public.notification_claim_device_token(p_device_token text,p_platform text,p_transfer_secret text) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.claim_device_token(p_device_token,p_platform,p_transfer_secret) $$;
revoke all on function orders_private.register_device_token(text,text),orders_private.unregister_device_token(text),
 orders_private.release_device_token(text,uuid),orders_private.claim_device_token(text,text,text),
 public.notification_release_device_token(text,uuid),public.notification_claim_device_token(text,text,text) from public,anon,authenticated;
grant execute on function orders_private.register_device_token(text,text),orders_private.unregister_device_token(text),
 orders_private.release_device_token(text,uuid),orders_private.claim_device_token(text,text,text),
 public.notification_release_device_token(text,uuid),public.notification_claim_device_token(text,text,text) to authenticated;
-- Existing guarded escalation resolution also needs its narrow helper grant.
grant execute on function orders_private.resolve_dispatch_escalation(uuid,text,text) to authenticated;

create function orders_private.rider_location_eligible(p_location extensions.geography,p_seen timestamptz,p_online boolean,p_at timestamptz,p_freshness integer)
returns boolean language sql immutable set search_path='' as $$
 select coalesce(p_online and p_location is not null and p_seen is not null and p_at is not null and p_freshness>0
  and p_seen<=p_at and p_seen>=p_at-make_interval(secs=>p_freshness)
  and not extensions.st_isempty(p_location::extensions.geometry) and extensions.st_isvalid(p_location::extensions.geometry)
  and extensions.st_srid(p_location::extensions.geometry)=4326 and extensions.st_ndims(p_location::extensions.geometry)=2
  and extensions.geometrytype(p_location::extensions.geometry)='POINT'
  and extensions.st_x(p_location::extensions.geometry) between -180 and 180
  and extensions.st_y(p_location::extensions.geometry) between -90 and 90,false)
$$;
revoke all on function orders_private.rider_location_eligible(extensions.geography,timestamptz,boolean,timestamptz,integer) from public,anon,authenticated;

-- Expiration now acquires each ORDER before any offer or notification FK lock.
create or replace function orders_private.expire_stale_offers(p_order_id uuid default null,p_batch_size integer default 50)
returns integer language plpgsql security definer set search_path='' as $$
declare oid uuid;fid uuid;n integer:=0;t timestamptz;begin
 if p_batch_size is null or p_batch_size not between 1 and 500 then raise exception 'Batch must be 1-500' using errcode='22023';end if;
 for oid in select distinct order_id from public.delivery_offers where status='offered' and expires_at<=clock_timestamp()
   and (p_order_id is null or order_id=p_order_id) order by order_id limit p_batch_size loop
  perform 1 from public.orders where id=oid for update skip locked;
  if not found then continue;end if;
  t:=clock_timestamp();
  for fid in select id from public.delivery_offers where order_id=oid and status='offered' and expires_at<=t
    order by id limit (p_batch_size-n) for update skip locked loop
   update public.delivery_offers set status='expired',responded_at=clock_timestamp() where id=fid and status='offered' and expires_at<=clock_timestamp();
   if found then n:=n+1;end if;
  end loop;
  exit when n>=p_batch_size;
 end loop;
 return n;
end $$;

alter table orders_private.notification_outbox add column recovery_generation integer not null default 0 check(recovery_generation>=0);
alter table orders_private.notification_outbox add constraint notification_outbox_attempt_bounds check(attempts>=0 and max_attempts between 1 and 10);
create table orders_private.notification_delivery_attempts (
 id uuid primary key default gen_random_uuid(),event_id uuid not null references orders_private.notification_outbox(id),
 recovery_generation integer not null,attempt_number integer not null,
 outcome text not null check(outcome in ('delivered','failed','abandoned')),attempted_at timestamptz not null,
 unique(event_id,recovery_generation,attempt_number)
);
create table orders_private.notification_recovery_events (
 id uuid primary key default gen_random_uuid(),event_id uuid not null references orders_private.notification_outbox(id),
 admin_id uuid not null references auth.users(id),request_id uuid not null,reason_code text not null,
 old_attempts integer not null,recovery_generation integer not null,created_at timestamptz not null,
 unique(admin_id,request_id)
);
alter table orders_private.notification_delivery_attempts enable row level security;
alter table orders_private.notification_recovery_events enable row level security;
revoke all on orders_private.notification_delivery_attempts,orders_private.notification_recovery_events from public,anon,authenticated;
create trigger notification_attempts_immutable before update or delete on orders_private.notification_delivery_attempts for each row execute function orders_private.prevent_audit_tampering();
create trigger notification_recovery_immutable before update or delete on orders_private.notification_recovery_events for each row execute function orders_private.prevent_audit_tampering();

create or replace function orders_private.enqueue_notification(p_idempotency_key text,p_order_id uuid,p_recipient_user_id uuid,
 p_recipient_role text,p_channel text,p_realtime_topic text,p_event_type text,p_payload jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare r orders_private.notification_outbox%rowtype;safe jsonb:=orders_private.safe_notification_payload(p_payload);begin
 if p_idempotency_key is null or length(p_idempotency_key) not between 1 and 200 or p_order_id is null or p_realtime_topic is null or p_event_type is null then
  raise exception 'Invalid notification fields' using errcode='22023';end if;
 -- Acquire the referenced order BEFORE an event-key/index lock, including producer retries.
 perform 1 from public.orders where id=p_order_id for key share;
 if not found then raise exception 'Notification order unavailable' using errcode='22023';end if;
 insert into orders_private.notification_outbox(idempotency_key,order_id,recipient_user_id,recipient_role,channel,realtime_topic,event_type,payload)
  values(p_idempotency_key,p_order_id,p_recipient_user_id,coalesce(p_recipient_role,'rider'),coalesce(p_channel,'push_and_realtime'),p_realtime_topic,p_event_type,safe)
  on conflict(idempotency_key) do nothing returning * into r;
 if not found then
  select * into r from orders_private.notification_outbox where idempotency_key=p_idempotency_key;
  if r.order_id is distinct from p_order_id or r.recipient_user_id is distinct from p_recipient_user_id
   or r.recipient_role is distinct from coalesce(p_recipient_role,'rider') or r.channel is distinct from coalesce(p_channel,'push_and_realtime')
   or r.realtime_topic is distinct from p_realtime_topic or r.event_type is distinct from p_event_type
   or orders_private.safe_notification_payload(r.payload)<>safe then raise exception 'Notification idempotency mismatch' using errcode='22023';end if;
 end if;
 return r.id;
end $$;
create or replace function orders_private.process_notification_outbox(p_batch_size integer default 50,p_simulate_failure boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r orders_private.notification_outbox%rowtype;t timestamptz;outcome text;d integer:=0;f integer:=0;a integer:=0;begin
 if p_batch_size is null or p_batch_size not between 1 and 100 or p_simulate_failure is null then raise exception 'Invalid worker batch/mode' using errcode='22023';end if;
 for r in select * from orders_private.notification_outbox where status in ('pending','failed') and next_attempt_at<=clock_timestamp()
   order by created_at,id limit p_batch_size for update skip locked loop
  t:=clock_timestamp();
  if r.attempts>=r.max_attempts then
   update orders_private.notification_outbox set status='abandoned',last_error='ATTEMPTS_EXHAUSTED' where id=r.id;
   a:=a+1;continue;
  end if;
  outcome:=case when not p_simulate_failure then 'delivered' when r.attempts+1>=r.max_attempts then 'abandoned' else 'failed' end;
  -- SYNTHETIC sink only. Future transports MUST send the stable event ID and sanitized payload,
  -- and implement at-least-once delivery plus consumer deduplication, never claim exactly-once send.
  perform orders_private.safe_notification_payload(r.payload);
  update orders_private.notification_outbox set status=outcome,attempts=r.attempts+1,
   last_error=case when outcome='delivered' then null else 'SYNTHETIC_DELIVERY_FAILURE' end,
   delivered_at=case when outcome='delivered' then t else null end,
   next_attempt_at=case when outcome='failed' then t+make_interval(secs=>power(2,r.attempts+1)::integer) else next_attempt_at end where id=r.id;
  insert into orders_private.notification_delivery_attempts(event_id,recovery_generation,attempt_number,outcome,attempted_at)
   values(r.id,r.recovery_generation,r.attempts+1,outcome,t);
  if outcome='delivered' then d:=d+1;elsif outcome='failed' then f:=f+1;else a:=a+1;end if;
 end loop;
 return jsonb_build_object('delivered',d,'failed',f,'abandoned',a,'processed_at',clock_timestamp());
end $$;

create function orders_private.notification_failures(p_limit integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r jsonb;begin
 if auth.uid() is null or not orders_private.is_admin() then raise exception 'Active admin required' using errcode='42501';end if;
 if p_limit is null or p_limit not between 1 and 100 then raise exception 'Limit must be 1-100' using errcode='22023';end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at,x.id),'[]') into r from
  (select id,order_id,event_type,status,attempts,max_attempts,recovery_generation,next_attempt_at,created_at
    from orders_private.notification_outbox where status in ('failed','abandoned') order by created_at,id limit p_limit)x;
 return jsonb_build_object('events',r);
end $$;
create function orders_private.retry_notification(p_event_id uuid,p_request_id uuid,p_reason_code text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r orders_private.notification_outbox%rowtype;e orders_private.notification_recovery_events%rowtype;begin
 if auth.uid() is null or not orders_private.is_admin() then raise exception 'Active admin required' using errcode='42501';end if;
 if p_event_id is null or p_request_id is null or p_reason_code is null or p_reason_code not in ('TRANSIENT_RESOLVED','TOKEN_REFRESHED','OPERATOR_REVIEWED') then raise exception 'Valid event/request/reason required' using errcode='22023';end if;
 select * into r from orders_private.notification_outbox where id=p_event_id for update;
 if not found then return jsonb_build_object('status','NOT_FOUND');end if;
 select * into e from orders_private.notification_recovery_events where admin_id=auth.uid() and request_id=p_request_id;
 if found then
  if e.event_id<>r.id or e.reason_code<>p_reason_code then raise exception 'Recovery request mismatch' using errcode='22023';end if;
 else
  if r.status<>'abandoned' then return jsonb_build_object('status','REJECTED','code','EVENT_NOT_ABANDONED');end if;
  insert into orders_private.notification_recovery_events(event_id,admin_id,request_id,reason_code,old_attempts,recovery_generation,created_at)
   values(r.id,auth.uid(),p_request_id,p_reason_code,r.attempts,r.recovery_generation+1,clock_timestamp()) returning * into e;
  update orders_private.notification_outbox set status='pending',attempts=0,recovery_generation=e.recovery_generation,last_error=null,next_attempt_at=clock_timestamp(),delivered_at=null where id=r.id;
 end if;
 return jsonb_build_object('status','REQUEUED','event_id',r.id,'recovery_generation',e.recovery_generation);
end $$;
create function public.admin_list_notification_failures(p_limit integer default 50) returns jsonb
language sql stable security invoker set search_path='' as $$ select orders_private.notification_failures(p_limit) $$;
create function public.admin_retry_notification(p_event_id uuid,p_request_id uuid,p_reason_code text) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.retry_notification(p_event_id,p_request_id,p_reason_code) $$;
revoke all on function orders_private.notification_failures(integer),orders_private.retry_notification(uuid,uuid,text),
 public.admin_list_notification_failures(integer),public.admin_retry_notification(uuid,uuid,text) from public,anon,authenticated;
grant execute on function orders_private.notification_failures(integer),orders_private.retry_notification(uuid,uuid,text),
 public.admin_list_notification_failures(integer),public.admin_retry_notification(uuid,uuid,text) to authenticated;

-- Narrow supplementary replacements preserve function OIDs/signatures.
create or replace function orders_private.dispatch_wave_internal(
  p_order_id uuid,
  p_wave_number integer default 1
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user_id uuid;
  v_order public.orders%rowtype;
  v_store_loc extensions.geography(point, 4326);
  v_store_verified boolean;
  v_cfg public.delivery_dispatch_config%rowtype;
  v_radius integer;
  v_expires_at timestamptz;
  v_candidate record;
  v_offers_created integer := 0;
  v_rider_ids jsonb := '[]'::jsonb;
  v_now timestamptz;
  v_existing_unexpired integer;
begin
  v_user_id := auth.uid();

  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  if p_wave_number is null or p_wave_number < 1 or p_wave_number > 10 then
    raise exception 'Invalid wave number %', p_wave_number using errcode = '22023';
  end if;

  -- Lock order row
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  v_now := clock_timestamp(); -- Refresh after order lock wait.

  -- Order stage validation
  if v_order.order_status = 'cancelled' then
    raise exception 'Cannot dispatch cancelled order %', v_order.order_reference
      using errcode = '55000', detail = 'MYOON_BUSINESS:ORDER_CANCELLED';
  end if;

  if v_order.order_status = 'delivered' then
    raise exception 'Cannot dispatch delivered order %', v_order.order_reference
      using errcode = '55000', detail = 'MYOON_BUSINESS:ORDER_DELIVERED';
  end if;

  if v_order.order_status <> 'ready_for_delivery' then
    raise exception 'Order % is not ready for delivery (current status: %)', v_order.order_reference, v_order.order_status
      using errcode = '55000', detail = 'MYOON_BUSINESS:ORDER_NOT_READY';
  end if;

  -- Assignment uniqueness: verify no partner has already been assigned to this order
  if exists (
    select 1 from public.delivery_assignments
    where order_id = p_order_id and status = 'assigned'
  ) then
    raise exception 'Order % already has an assigned delivery partner', v_order.order_reference
      using errcode = '55000', detail = 'MYOON_BUSINESS:ORDER_ALREADY_ASSIGNED';
  end if;

  -- Load configuration
  select * into v_cfg from public.delivery_dispatch_config where id = 'default';
  if not found then
    v_cfg.wave_1_radius_meters := 3000;
    v_cfg.wave_2_radius_meters := 6000;
    v_cfg.max_riders_per_wave := 5;
    v_cfg.min_riders_per_wave := 3;
    v_cfg.offer_ttl_seconds := 30;
    v_cfg.location_freshness_seconds := 60;
  end if;

  -- Wave Escalation Rules
  if p_wave_number = 1 then
    v_radius := v_cfg.wave_1_radius_meters;
  elsif p_wave_number = 2 then
    v_radius := v_cfg.wave_2_radius_meters;
  else
    return jsonb_build_object(
      'status', 'ADMIN_ESCALATION_REQUIRED',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'message', 'Maximum automated dispatch waves exceeded. Order escalated to platform admin for manual assignment.'
    );
  end if;

  -- Idempotency Check: Verify if active, unexpired offers already exist for this wave
  select count(*) into v_existing_unexpired
  from public.delivery_offers
  where order_id = p_order_id
    and dispatch_generation = v_order.dispatch_generation
    and wave_number = p_wave_number
    and status = 'offered'
    and expires_at > v_now;

  if v_existing_unexpired > 0 then
    select jsonb_agg(partner_id), max(expires_at)
    into v_rider_ids, v_expires_at
    from public.delivery_offers
    where order_id = p_order_id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = p_wave_number
      and status = 'offered'
      and expires_at > v_now;

    return jsonb_build_object(
      'status', 'WAVE_ALREADY_ACTIVE',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'offers_count', v_existing_unexpired,
      'radius_meters', v_radius,
      'expires_at', v_expires_at,
      'riders', v_rider_ids
    );
  end if;

  -- If Wave 2 is requested, verify Wave 1 is not still actively unexpired
  if p_wave_number = 2 then
    if exists (
      select 1 from public.delivery_offers
      where order_id = p_order_id
        and dispatch_generation = v_order.dispatch_generation
        and wave_number = 1
        and status = 'offered'
        and expires_at > v_now
    ) then
      raise exception 'Wave 1 offers are still active and unexpired for order %', v_order.order_reference
        using errcode = '55000', detail = 'MYOON_BUSINESS:WAVE_ONE_ACTIVE';
    end if;

    -- Expire lingering Wave 1 offers if any
    update public.delivery_offers
    set status = 'expired',
        responded_at = v_now
    where order_id = p_order_id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = 1
      and status = 'offered'
      and expires_at <= v_now;
  end if;

  -- Fetch Store Pickup Location
  select location, location_verified into v_store_loc, v_store_verified
  from public.stores
  where id = v_order.store_id;

  if v_store_loc is null or not v_store_verified then
    raise exception 'Store % does not have verified pickup coordinates', v_order.store_id
      using errcode = '22023';
  end if;

  -- Query Nearest Eligible Candidates
  v_expires_at := v_now + (v_cfg.offer_ttl_seconds || ' seconds')::interval;

  for v_candidate in
    select
      dp.user_id as partner_id,
      extensions.st_distance(rp.location, v_store_loc) as dist_meters
    from public.delivery_partners dp
    join public.rider_presence rp on rp.user_id = dp.user_id
    where dp.is_active = true
      and dp.is_verified = true
      and orders_private.rider_location_eligible(rp.location,rp.last_seen_at,rp.is_online,v_now,v_cfg.location_freshness_seconds)
      and not exists (
        select 1 from public.delivery_assignments da
        where da.partner_id = dp.user_id
          and da.status = 'assigned'
      )
      and not exists (
        select 1 from public.delivery_offers prev_o
        where prev_o.order_id = v_order.id
          and prev_o.dispatch_generation = v_order.dispatch_generation
          and prev_o.partner_id = dp.user_id
          and prev_o.wave_number < p_wave_number
      )
      and exists (
        select 1 from public.delivery_zones dz
        where dz.is_active = true
          and extensions.st_contains(dz.boundary::extensions.geometry, rp.location::extensions.geometry)
      )
      and extensions.st_dwithin(rp.location, v_store_loc, v_radius)
    order by extensions.st_distance(rp.location, v_store_loc) asc
    limit v_cfg.max_riders_per_wave
  loop
    insert into public.delivery_offers (
      order_id,
      partner_id,
      wave_number,
      dispatch_generation,
      distance_meters,
      status,
      expires_at,
      created_at
    ) values (
      v_order.id,
      v_candidate.partner_id,
      p_wave_number,
      v_order.dispatch_generation,
      round(v_candidate.dist_meters::numeric, 2),
      'offered',
      v_expires_at,
      v_now
    ) on conflict (order_id, partner_id, dispatch_generation, wave_number) do nothing;

    if found then
      v_offers_created := v_offers_created + 1;
      v_rider_ids := v_rider_ids || to_jsonb(v_candidate.partner_id);
    end if;
  end loop;

  -- Handle No Candidates Found
  if v_offers_created = 0 then
    return jsonb_build_object(
      'status', 'NO_ELIGIBLE_RIDERS',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'wave_number', p_wave_number,
      'radius_meters', v_radius,
      'offers_count', 0,
      'message', 'No eligible riders available within radius and active zones'
    );
  end if;

  return jsonb_build_object(
    'status', 'OFFERS_DISPATCHED',
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'wave_number', p_wave_number,
    'radius_meters', v_radius,
    'offers_count', v_offers_created,
    'expires_at', v_expires_at,
    'riders', v_rider_ids
  );
end;
$$;

create or replace function orders_private.seller_advance_order_status(
  p_order_id uuid,
  p_target_status text,
  p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_target text;
  v_trimmed_notes text;
  v_order public.orders%rowtype;
  v_cancel_req_id uuid;
  v_cancel_req_status text;
  v_prev_status text;
  v_now timestamptz := clock_timestamp();
begin
  -- 1. Authentication
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- 2. Validate input parameters
  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  v_target := lower(btrim(coalesce(p_target_status, '')));
  if v_target not in ('confirmed', 'packing', 'ready_for_delivery') then
    raise exception 'Invalid target status "%" for seller fulfillment. Allowed: confirmed, packing, ready_for_delivery', p_target_status
      using errcode = '22023';
  end if;

  v_trimmed_notes := nullif(btrim(coalesce(p_notes, '')), '');
  if v_trimmed_notes is not null and char_length(v_trimmed_notes) > 500 then
    raise exception 'Notes cannot exceed 500 characters' using errcode = '22023';
  end if;

  -- 3. Lock order row exclusively for update
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found' using errcode = '22023';
  end if;

  -- 4. Authorization check: caller must be active staff for the order's boutique or platform admin
  if not (orders_private.is_store_staff(v_order.store_id) or orders_private.is_admin()) then
    raise exception 'Unauthorized: caller is not active staff for boutique %', v_order.store_id
      using errcode = '42501';
  end if;

  -- 5. Terminal & Cancelled Guards
  if v_order.order_status = 'cancelled' then
    raise exception 'Cannot advance cancelled order %', v_order.order_reference
      using errcode = '55000', detail = 'MYOON_BUSINESS:ORDER_CANCELLED';
  end if;

  if v_order.order_status = 'delivered' then
    raise exception 'Cannot advance delivered order %', v_order.order_reference
      using errcode = '55000', detail = 'MYOON_BUSINESS:ORDER_DELIVERED';
  end if;

  -- 6. Idempotent Retry: Already in target status
  if v_order.order_status = v_target then
    return jsonb_build_object(
      'status', 'ALREADY_IN_TARGET_STATUS',
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', v_order.order_status,
      'previous_status', v_order.order_status,
      'message', 'Order is already in ' || v_target || ' status',
      'updated_at', v_order.updated_at
    );
  end if;

  -- 7. Sequential Progression Validation (No skipping stages)
  if v_target = 'confirmed' and v_order.order_status <> 'placed' then
    raise exception 'Invalid status transition: cannot advance to confirmed from % (expected placed)', v_order.order_status
      using errcode = '55000', detail = 'MYOON_BUSINESS:INVALID_TRANSITION';
  end if;

  if v_target = 'packing' and v_order.order_status <> 'confirmed' then
    raise exception 'Invalid status transition: cannot advance to packing from % (expected confirmed)', v_order.order_status
      using errcode = '55000', detail = 'MYOON_BUSINESS:INVALID_TRANSITION';
  end if;

  if v_target = 'ready_for_delivery' and v_order.order_status <> 'packing' then
    raise exception 'Invalid status transition: cannot advance to ready_for_delivery from % (expected packing)', v_order.order_status
      using errcode = '55000', detail = 'MYOON_BUSINESS:INVALID_TRANSITION';
  end if;

  -- 8. Cancellation Request Guard
  -- A pending or escalated cancellation request blocks advancement until resolved
  select id, status into v_cancel_req_id, v_cancel_req_status
  from public.order_cancellation_requests
  where order_id = v_order.id
    and status in ('pending', 'escalated')
  limit 1;

  if found then
    raise exception 'Cannot advance order % from packing: cancellation request is % (request ID %)',
      v_order.order_reference, v_cancel_req_status, v_cancel_req_id
      using errcode = '55000', detail = 'MYOON_BUSINESS:CANCELLATION_PENDING';
  end if;

  -- 9. Apply the Status Transition
  v_prev_status := v_order.order_status;

  update public.orders
  set order_status = v_target,
      updated_at = v_now
  where id = v_order.id;

  -- 10. Record Append-Only Audit Event
  insert into public.order_status_events (
    order_id,
    from_status,
    to_status,
    actor_type,
    actor_id,
    notes,
    created_at
  ) values (
    v_order.id,
    v_prev_status,
    v_target,
    'seller',
    v_user_id,
    coalesce(v_trimmed_notes, case v_target
      when 'confirmed' then 'Order confirmed by boutique'
      when 'packing' then 'Order packing started'
      when 'ready_for_delivery' then 'Order packed and ready for delivery'
      else 'Order status updated by seller'
    end),
    v_now
  );

  -- 11. Return Response Payload
  return jsonb_build_object(
    'status', 'SUCCESS',
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'previous_status', v_prev_status,
    'order_status', v_target,
    'notes', coalesce(v_trimmed_notes, case v_target
      when 'confirmed' then 'Order confirmed by boutique'
      when 'packing' then 'Order packing started'
      when 'ready_for_delivery' then 'Order packed and ready for delivery'
      else 'Order status updated by seller'
    end),
    'updated_at', v_now
  );
end;
$$;

create or replace function orders_private.claim_delivery(p_offer_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_offer public.delivery_offers%rowtype;
  v_order public.orders%rowtype;
  v_partner public.delivery_partners%rowtype;
  v_presence public.rider_presence%rowtype;
  v_assignment public.delivery_assignments%rowtype;
  v_cfg public.delivery_dispatch_config%rowtype;
  v_store public.stores%rowtype;
  v_now timestamptz;
  v_radius integer;
begin
  if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
  if p_offer_id is null then raise exception 'Offer ID required' using errcode='22023'; end if;
  select * into v_offer from public.delivery_offers where id=p_offer_id and partner_id=v_uid;
  if not found then raise exception 'Offer unavailable to this rider' using errcode='42501'; end if;
  -- Global mutation ordering: order -> rider -> presence/config -> offers -> assignment.
  select * into v_order from public.orders where id=v_offer.order_id for update;
  select * into v_partner from public.delivery_partners where user_id=v_uid for update;
  if not found or not v_partner.is_active or not v_partner.is_verified then
    return jsonb_build_object('status','REJECTED','code','RIDER_INELIGIBLE');
  end if;
  perform 1 from public.delivery_offers where order_id=v_order.id order by id for update;
  select * into v_offer from public.delivery_offers where id=p_offer_id;
  select * into v_assignment from public.delivery_assignments
    where order_id=v_order.id and status in ('broadcast','assigned') for update;
  if v_order.order_status <> 'ready_for_delivery' then
    return jsonb_build_object('status','REJECTED','code','ORDER_NOT_READY'); end if;
  if v_assignment.status='assigned' then
    if v_assignment.partner_id=v_uid and v_assignment.accepted_offer_id=p_offer_id then
      return jsonb_build_object('status','ALREADY_ASSIGNED','assignment_id',v_assignment.id,
        'order_id',v_order.id,'order_status',v_order.order_status);
    end if;
    return jsonb_build_object('status','REJECTED','code','ORDER_ALREADY_ASSIGNED');
  end if;
  if v_offer.dispatch_generation <> v_order.dispatch_generation or v_offer.status <> 'offered' then
    return jsonb_build_object('status','REJECTED','code','OFFER_INACTIVE'); end if;
  if exists(select 1 from public.order_cancellation_requests where order_id=v_order.id and status in ('pending','escalated')) then
    return jsonb_build_object('status','REJECTED','code','CANCELLATION_PENDING'); end if;
  if exists(select 1 from public.delivery_assignments where partner_id=v_uid and status='assigned') then
    return jsonb_build_object('status','REJECTED','code','RIDER_BUSY'); end if;
  select * into v_presence from public.rider_presence where user_id=v_uid for share;
  select * into v_cfg from public.delivery_dispatch_config where id='default' for share;
  if not found then return jsonb_build_object('status','REJECTED','code','DISPATCH_UNCONFIGURED'); end if;
  select * into v_store from public.stores where id=v_order.store_id for share;
  -- Freeze zone policy during the decision. No customer DML is granted on this table.
  lock table public.delivery_zones in share mode;
  v_now := clock_timestamp(); -- AFTER every potentially blocking validation lock.
  if v_offer.expires_at <= v_now then
    update public.delivery_offers set status='expired',responded_at=v_now where id=p_offer_id;
    return jsonb_build_object('status','REJECTED','code','OFFER_EXPIRED'); end if;
  if not orders_private.rider_location_eligible(v_presence.location,v_presence.last_seen_at,v_presence.is_online,v_now,v_cfg.location_freshness_seconds) then
    return jsonb_build_object('status','REJECTED','code','RIDER_UNAVAILABLE'); end if;
  v_radius := case v_offer.wave_number when 1 then v_cfg.wave_1_radius_meters when 2 then v_cfg.wave_2_radius_meters end;
  if v_radius is null or v_store.location is null or v_store.location_verified is not true
    or not extensions.st_dwithin(v_presence.location,v_store.location,v_radius)
    or not exists(select 1 from public.delivery_zones dz where dz.is_active
      and extensions.st_contains(dz.boundary::extensions.geometry,v_presence.location::extensions.geometry)) then
    return jsonb_build_object('status','REJECTED','code','RIDER_OUTSIDE_COVERAGE'); end if;
  if v_assignment.id is not null then
    update public.delivery_assignments set status='assigned',partner_id=v_uid,assigned_at=v_now,
      accepted_offer_id=p_offer_id where id=v_assignment.id returning * into v_assignment;
  else
    insert into public.delivery_assignments(order_id,partner_id,status,assigned_at,accepted_offer_id)
      values(v_order.id,v_uid,'assigned',v_now,p_offer_id) returning * into v_assignment;
  end if;
  update public.delivery_offers set status=case when id=p_offer_id then 'claimed' else 'cancelled' end,
    responded_at=v_now where order_id=v_order.id and status='offered';
  return jsonb_build_object('status','ASSIGNED','assignment_id',v_assignment.id,
    'order_id',v_order.id,'order_status',v_order.order_status);
end $$;

create or replace function orders_private.process_order_dispatch_fallback(p_order_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_order public.orders%rowtype;
  v_now timestamptz;
  v_max_wave integer := 0;
  v_active_wave_offers integer := 0;
  v_wave_res jsonb;
  v_escalation_id uuid;
begin
  if p_order_id is null then
    raise exception 'Order ID is required' using errcode = '22023';
  end if;

  -- 1. Lock the order row exclusively
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    return jsonb_build_object('status', 'ERROR', 'code', 'ORDER_NOT_FOUND');
  end if;

  v_now := clock_timestamp();


  -- 2. Validate order status: must be ready_for_delivery
  if v_order.order_status <> 'ready_for_delivery' then
    return jsonb_build_object('status', 'SKIPPED', 'reason', 'ORDER_NOT_READY', 'order_status', v_order.order_status);
  end if;

  -- 3. Check if already assigned
  if exists (
    select 1 from public.delivery_assignments
    where order_id = v_order.id and status = 'assigned'
  ) then
    return jsonb_build_object('status', 'SKIPPED', 'reason', 'ALREADY_ASSIGNED');
  end if;

  -- 4. Check if cancellation requested/pending
  if exists (
    select 1 from public.order_cancellation_requests
    where order_id = v_order.id and status in ('pending', 'escalated')
  ) then
    return jsonb_build_object('status', 'SKIPPED', 'reason', 'CANCELLATION_PENDING');
  end if;

  -- 5. Expire any stale offers for this order in current generation
  perform orders_private.expire_stale_offers(v_order.id,50);

  -- 6. Check highest wave attempted in current dispatch generation
  select coalesce(max(wave_number), 0) into v_max_wave
  from public.delivery_offers
  where order_id = v_order.id
    and dispatch_generation = v_order.dispatch_generation;

  -- 7. State Machine Evaluation:
  if v_max_wave = 0 then
    -- No offers yet in this generation -> Dispatch Wave 1 (3 km)
    v_wave_res := orders_private.dispatch_wave_internal(v_order.id, 1);

    if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
      return jsonb_build_object('status', 'WAVE_1_DISPATCHED', 'order_id', v_order.id, 'details', v_wave_res);
    elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
      -- Empty Wave 1 -> Immediate Fallback to Wave 2 (6 km)!
      v_wave_res := orders_private.dispatch_wave_internal(v_order.id, 2);

      if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
        return jsonb_build_object('status', 'WAVE_2_DISPATCHED', 'order_id', v_order.id, 'fallback_from', 'WAVE_1_EMPTY', 'details', v_wave_res);
      elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
        -- Wave 2 ALSO empty -> Escalate immediately to Admin!
        insert into public.delivery_admin_escalations (
          order_id, dispatch_generation, failure_reason, last_wave_attempted
        ) values (
          v_order.id, v_order.dispatch_generation, 'NO_ELIGIBLE_RIDERS', 2
        ) on conflict (order_id, dispatch_generation) do nothing
        returning id into v_escalation_id;

        return jsonb_build_object('status', 'ESCALATED', 'order_id', v_order.id, 'reason', 'NO_ELIGIBLE_RIDERS', 'last_wave', 2);
      end if;
    end if;

  elsif v_max_wave = 1 then
    -- Wave 1 was dispatched previously. Are any Wave 1 offers still unexpired?
    select count(*) into v_active_wave_offers
    from public.delivery_offers
    where order_id = v_order.id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = 1
      and status = 'offered'
      and expires_at > v_now;

    if v_active_wave_offers > 0 then
      -- Wave 1 still in flight! Do not dispatch Wave 2 prematurely.
      return jsonb_build_object('status', 'WAITING_WAVE_1', 'order_id', v_order.id, 'active_offers', v_active_wave_offers);
    end if;

    -- All Wave 1 offers have expired! Dispatch Wave 2 (6 km).
    v_wave_res := orders_private.dispatch_wave_internal(v_order.id, 2);

    if v_wave_res->>'status' = 'OFFERS_DISPATCHED' then
      return jsonb_build_object('status', 'WAVE_2_DISPATCHED', 'order_id', v_order.id, 'details', v_wave_res);
    elsif v_wave_res->>'status' = 'NO_ELIGIBLE_RIDERS' then
      -- Wave 2 has no new eligible riders -> Escalate to Admin!
      insert into public.delivery_admin_escalations (
        order_id, dispatch_generation, failure_reason, last_wave_attempted
      ) values (
        v_order.id, v_order.dispatch_generation, 'NO_ELIGIBLE_RIDERS', 2
      ) on conflict (order_id, dispatch_generation) do nothing
      returning id into v_escalation_id;

      return jsonb_build_object('status', 'ESCALATED', 'order_id', v_order.id, 'reason', 'NO_ELIGIBLE_RIDERS', 'last_wave', 2);
    elsif v_wave_res->>'status' = 'WAVE_ALREADY_ACTIVE' then
      return jsonb_build_object('status', 'WAITING_WAVE_2', 'order_id', v_order.id);
    end if;

  elsif v_max_wave >= 2 then
    -- Wave 2 was dispatched previously. Are any Wave 2 offers still unexpired?
    select count(*) into v_active_wave_offers
    from public.delivery_offers
    where order_id = v_order.id
      and dispatch_generation = v_order.dispatch_generation
      and wave_number = 2
      and status = 'offered'
      and expires_at > v_now;

    if v_active_wave_offers > 0 then
      -- Wave 2 still in flight!
      return jsonb_build_object('status', 'WAITING_WAVE_2', 'order_id', v_order.id, 'active_offers', v_active_wave_offers);
    end if;

    -- All Wave 2 offers have expired without an assignment!
    -- Escalate to Admin!
    insert into public.delivery_admin_escalations (
      order_id, dispatch_generation, failure_reason, last_wave_attempted
    ) values (
      v_order.id, v_order.dispatch_generation, 'ALL_OFFERS_EXPIRED', 2
    ) on conflict (order_id, dispatch_generation) do nothing
    returning id into v_escalation_id;

    return jsonb_build_object(
      'status', 'ESCALATED',
      'order_id', v_order.id,
      'reason', 'ALL_OFFERS_EXPIRED',
      'last_wave', 2,
      'escalation_id', v_escalation_id
    );
  end if;

  return jsonb_build_object('status', 'NO_ACTION', 'order_id', v_order.id);
end $$;

create or replace function orders_private.cron_dispatch_worker(p_batch_size integer default 20)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_order_id uuid;
  v_processed integer := 0;
  v_res jsonb;
  v_results jsonb := '[]'::jsonb;
begin
  if p_batch_size is null or p_batch_size not between 1 and 100 then raise exception 'Batch must be 1-100' using errcode='22023';end if;


  -- 1. Expire any global stale offers first
  perform orders_private.expire_stale_offers(null, 100);

  -- 2. Select ready_for_delivery orders needing dispatch attention
  -- Using FOR UPDATE SKIP LOCKED to prevent duplicate processing across concurrent workers
  for v_order_id in
    select o.id
    from public.orders o
    where o.order_status = 'ready_for_delivery'
      and not exists (
        select 1 from public.delivery_assignments da
        where da.order_id = o.id and da.status = 'assigned'
      )
      and not exists (
        select 1 from public.delivery_admin_escalations ae
        where ae.order_id = o.id
          and ae.dispatch_generation = o.dispatch_generation
          and ae.resolution_state = 'pending'
      )
    order by o.created_at asc
    limit coalesce(p_batch_size, 20)
    for update of o skip locked
  loop
    v_res := orders_private.process_order_dispatch_fallback(v_order_id);
    v_results := v_results || jsonb_build_object('order_id', v_order_id, 'result', v_res);
    v_processed := v_processed + 1;
  end loop;

  return jsonb_build_object(
    'orders_processed', v_processed,
    'results', v_results,
    'timestamp', clock_timestamp()
  );
end $$;

create or replace function orders_private.update_rider_presence(
  p_lat double precision,
  p_lng double precision,
  p_is_online boolean default true,
  p_heading numeric default null,
  p_speed numeric default null,
  p_battery smallint default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_loc extensions.geography;
  v_now timestamptz := clock_timestamp();
begin
  -- 1. Authenticate caller
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- 2. Verify caller is an active, verified delivery partner
  if not orders_private.is_delivery_partner() then
    raise exception 'Unauthorized: caller is not an active verified delivery partner'
      using errcode = '42501';
  end if;

  -- 3. Validate coordinates
  if p_lat is null or p_lng is null or p_lat < -90 or p_lat > 90 or p_lng < -180 or p_lng > 180 then
    raise exception 'Invalid GPS coordinates (lat: %, lng: %)', p_lat, p_lng
      using errcode = '22023';
  end if;

  -- 4. Build PostGIS geography point
  v_loc := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;

  -- 5. Upsert into rider_presence
  insert into public.rider_presence (
    user_id,
    location,
    heading_degrees,
    speed_mps,
    battery_pct,
    is_online,
    last_seen_at,
    updated_at
  ) values (
    v_user_id,
    v_loc,
    p_heading,
    p_speed,
    p_battery,
    coalesce(p_is_online, true),
    v_now,
    v_now
  ) on conflict (user_id) do update set
    location = excluded.location,
    heading_degrees = excluded.heading_degrees,
    speed_mps = excluded.speed_mps,
    battery_pct = excluded.battery_pct,
    is_online = excluded.is_online,
    last_seen_at = clock_timestamp(),
    updated_at = clock_timestamp();

  select last_seen_at into v_now from public.rider_presence where user_id=v_user_id;
  return jsonb_build_object(
    'status', 'SUCCESS',
    'user_id', v_user_id,
    'is_online', coalesce(p_is_online, true),
    'last_seen_at', v_now
  );
end;
$$;
