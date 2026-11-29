-- Step 7E: LOCAL PROPOSAL ONLY. Requires 011 (both), 012-018 and their baseline.
-- No real cash handling, payment gateway, hosted changes, notifications or UI activation.
create table orders_private.delivery_verification_guards (
 order_id uuid primary key references public.orders(id),
 failed_attempts integer not null default 0 check(failed_attempts between 0 and 20),
 last_issued_at timestamptz not null
);
create table orders_private.delivery_confirmation_credentials (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 assignment_id uuid not null references public.delivery_assignments(id),
 customer_id uuid not null references auth.users(id),
 request_id uuid not null,
 code_hash text not null check(code_hash like '$2a$10$%'),
 attempts integer not null default 0 check(attempts between 0 and 5),
 issued_at timestamptz not null,
 expires_at timestamptz not null check(expires_at>issued_at),
 invalidated_at timestamptz,
 consumed_at timestamptz,
 unique(customer_id,request_id)
);
create unique index delivery_one_live_credential on orders_private.delivery_confirmation_credentials(order_id)
 where invalidated_at is null and consumed_at is null;
create table orders_private.cod_customer_attestations (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 assignment_id uuid not null references public.delivery_assignments(id),
 customer_id uuid not null references auth.users(id),
 request_id uuid not null,
 amount_paise bigint not null check(amount_paise>0),
 attested_at timestamptz not null,
 expires_at timestamptz not null check(expires_at>attested_at),
 unique(customer_id,request_id)
);
create table orders_private.cod_collection_receipts (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null unique references public.orders(id),
 payment_id uuid not null unique references public.order_payments(id),
 assignment_id uuid not null unique references public.delivery_assignments(id),
 verification_id uuid not null unique references orders_private.delivery_confirmation_credentials(id),
 customer_attestation_id uuid not null unique references orders_private.cod_customer_attestations(id),
 collector_id uuid not null references auth.users(id),
 request_id uuid not null,
 amount_paise bigint not null check(amount_paise>0),
 collected_at timestamptz not null,
 unique(collector_id,request_id)
);
create table orders_private.delivery_exception_events (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 actor_id uuid not null references auth.users(id),
 request_id uuid not null,
 reason_code text not null check(reason_code in ('RECIPIENT_UNAVAILABLE','DELIVERY_REFUSED','PAYMENT_UNAVAILABLE',
  'VERIFICATION_FAILED','ADMIN_ASSISTANCE','PAYMENT_DISPUTE','RECONCILIATION_DISCREPANCY')),
 created_at timestamptz not null default clock_timestamp(),
 unique(actor_id,request_id)
);
alter table orders_private.delivery_verification_guards enable row level security;
alter table orders_private.delivery_confirmation_credentials enable row level security;
alter table orders_private.cod_customer_attestations enable row level security;
alter table orders_private.cod_collection_receipts enable row level security;
alter table orders_private.delivery_exception_events enable row level security;
revoke all on orders_private.delivery_verification_guards,orders_private.delivery_confirmation_credentials,
 orders_private.cod_customer_attestations,orders_private.cod_collection_receipts,orders_private.delivery_exception_events
 from public,anon,authenticated;
create trigger cod_customer_attestations_immutable before update or delete on orders_private.cod_customer_attestations
 for each row execute function orders_private.prevent_audit_tampering();
create trigger cod_collection_receipts_immutable before update or delete on orders_private.cod_collection_receipts
 for each row execute function orders_private.prevent_audit_tampering();
create trigger delivery_exception_events_immutable before update or delete on orders_private.delivery_exception_events
 for each row execute function orders_private.prevent_audit_tampering();

-- Internal, ungranted context guard. Caller has already locked the order first.
create function orders_private.delivery_active_assignment(p_order_id uuid) returns public.delivery_assignments
language plpgsql security definer set search_path='' as $$
declare a public.delivery_assignments%rowtype;dp public.delivery_partners%rowtype;begin
 select * into a from public.delivery_assignments where order_id=p_order_id and status='assigned';
 if a.id is null then return null;end if;
 select * into dp from public.delivery_partners where user_id=a.partner_id for update;
 select * into a from public.delivery_assignments where id=a.id for update;
 if a.status<>'assigned' or dp.user_id is null or not dp.is_active or not dp.is_verified then return null;end if;
 return a;
end $$;
revoke all on function orders_private.delivery_active_assignment(uuid) from public,anon,authenticated;

create function orders_private.create_delivery_code(p_order_id uuid,p_request_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid();o public.orders%rowtype;a public.delivery_assignments%rowtype;
 h orders_private.delivery_confirmation_credentials%rowtype;g orders_private.delivery_verification_guards%rowtype;
 t timestamptz;b bytea;n bigint;secret text;
begin
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_order_id is null or p_request_id is null then raise exception 'Order and request UUID required' using errcode='22023';end if;
 select * into o from public.orders where id=p_order_id and user_id=u for update;
 if not found then raise exception 'Order unavailable to this customer' using errcode='42501';end if;
 a:=orders_private.delivery_active_assignment(o.id);
 if a.id is null or a.partner_id=u then return jsonb_build_object('status','REJECTED','code','ASSIGNMENT_INACTIVE');end if;
 if o.order_status<>'out_for_delivery' then return jsonb_build_object('status','REJECTED','code','ORDER_NOT_OUT_FOR_DELIVERY');end if;
 if not exists(select 1 from orders_private.delivery_pickup_events where order_id=o.id and assignment_id=a.id and rider_id=a.partner_id) then
  return jsonb_build_object('status','REJECTED','code','NO_VERIFIED_PICKUP');end if;
 select * into h from orders_private.delivery_confirmation_credentials where customer_id=u and request_id=p_request_id;
 if found then
  if h.order_id<>o.id then raise exception 'Request UUID bound to another order' using errcode='22023';end if;
  -- Only hashes are retained; never recover/retransmit a previously issued plaintext code.
  return jsonb_build_object('status','ALREADY_ISSUED','verification_id',h.id,'expires_at',h.expires_at);
 end if;
 t:=clock_timestamp();
 select * into g from orders_private.delivery_verification_guards where order_id=o.id for update;
 if found and g.failed_attempts>=20 then return jsonb_build_object('status','REJECTED','code','ORDER_ATTEMPTS_EXHAUSTED');end if;
 if found and t-g.last_issued_at<interval '30 seconds' then return jsonb_build_object('status','REJECTED','code','ISSUE_RATE_LIMITED');end if;
 if (select count(*) from orders_private.delivery_confirmation_credentials where order_id=o.id)>=20 then
  return jsonb_build_object('status','REJECTED','code','ISSUE_LIMIT_EXHAUSTED');end if;
 update orders_private.delivery_confirmation_credentials set invalidated_at=t where order_id=o.id and invalidated_at is null and consumed_at is null;
 -- Uniform 8-digit code from a cryptographic RNG, using rejection sampling.
 loop
  b:=extensions.gen_random_bytes(4);
  n:=(get_byte(b,0)::bigint<<24)+(get_byte(b,1)::bigint<<16)+(get_byte(b,2)::bigint<<8)+get_byte(b,3);
  if n<4200000000 then
   secret:=lpad((n%100000000)::text,8,'0');
   exit when not exists(select 1 from orders_private.delivery_confirmation_credentials x
    where x.order_id=o.id and extensions.crypt(secret,x.code_hash)=x.code_hash);
  end if;
 end loop;
 secret:=lpad((n%100000000)::text,8,'0');
 insert into orders_private.delivery_confirmation_credentials(order_id,assignment_id,customer_id,request_id,code_hash,issued_at,expires_at)
  values(o.id,a.id,u,p_request_id,extensions.crypt(secret,extensions.gen_salt('bf',10)),t,t+interval '5 minutes') returning * into h;
 insert into orders_private.delivery_verification_guards(order_id,last_issued_at) values(o.id,t)
  on conflict(order_id) do update set last_issued_at=excluded.last_issued_at;
 return jsonb_build_object('status','ISSUED','verification_id',h.id,'delivery_code',secret,'expires_at',h.expires_at);
end $$;

create function orders_private.acknowledge_cod_tendered(p_order_id uuid,p_cash_tendered boolean,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();o public.orders%rowtype;a public.delivery_assignments%rowtype;
 p public.order_payments%rowtype;c orders_private.cod_customer_attestations%rowtype;t timestamptz;
begin
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_order_id is null or p_request_id is null or p_cash_tendered is distinct from true then
  raise exception 'Explicit cash-tender acknowledgment and request UUID required' using errcode='22023';end if;
 select * into o from public.orders where id=p_order_id and user_id=u for update;
 if not found then raise exception 'Order unavailable to this customer' using errcode='42501';end if;
 a:=orders_private.delivery_active_assignment(o.id);
 if a.id is null or a.partner_id=u then return jsonb_build_object('status','REJECTED','code','ASSIGNMENT_INACTIVE');end if;
 if o.order_status<>'out_for_delivery' then return jsonb_build_object('status','REJECTED','code','ORDER_NOT_OUT_FOR_DELIVERY');end if;
 if not exists(select 1 from orders_private.delivery_pickup_events where order_id=o.id and assignment_id=a.id and rider_id=a.partner_id) then
  return jsonb_build_object('status','REJECTED','code','NO_VERIFIED_PICKUP');end if;
 select * into p from public.order_payments where order_id=o.id for update;
 if not found or p.payment_status<>'pending_collection' or p.amount_paise<>o.total_payable_paise or p.payment_method<>'cash_on_delivery'
  or p.collected_at is not null or p.collected_by_partner_id is not null or p.reconciled_at is not null
  or p.reconciled_by is not null or p.reconciliation_reference is not null then
  return jsonb_build_object('status','REJECTED','code','PAYMENT_STATE_INVALID');end if;
 select * into c from orders_private.cod_customer_attestations where customer_id=u and request_id=p_request_id;
 if found then
  if c.order_id<>o.id then raise exception 'Request UUID bound to another order' using errcode='22023';end if;
  return jsonb_build_object('status','ACKNOWLEDGED','attestation_id',c.id,'amount_paise',c.amount_paise,'expires_at',c.expires_at);
 end if;
 t:=clock_timestamp();
 insert into orders_private.cod_customer_attestations(order_id,assignment_id,customer_id,request_id,amount_paise,attested_at,expires_at)
  values(o.id,a.id,u,p_request_id,o.total_payable_paise,t,t+interval '5 minutes') returning * into c;
 return jsonb_build_object('status','ACKNOWLEDGED','attestation_id',c.id,'amount_paise',c.amount_paise,'expires_at',c.expires_at);
end $$;

create function orders_private.complete_cod_delivery(p_order_id uuid,p_delivery_code text,p_collected_amount_paise bigint,
 p_cash_received boolean,p_request_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid();o public.orders%rowtype;a public.delivery_assignments%rowtype;p public.order_payments%rowtype;
 h orders_private.delivery_confirmation_credentials%rowtype;c orders_private.cod_customer_attestations%rowtype;
 g orders_private.delivery_verification_guards%rowtype;r orders_private.cod_collection_receipts%rowtype;t timestamptz;
begin
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_order_id is null or p_request_id is null or p_delivery_code is null or length(p_delivery_code)>64 then
  raise exception 'Order, bounded delivery code and request UUID required' using errcode='22023';end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found then raise exception 'Order unavailable to this rider' using errcode='42501';end if;
 -- Successful retry precedes active-assignment validation: terminal delivery has released it.
 select * into r from orders_private.cod_collection_receipts where collector_id=u and request_id=p_request_id;
 if found then
  select * into h from orders_private.delivery_confirmation_credentials where id=r.verification_id;
  if r.order_id<>o.id or p_cash_received is distinct from true or p_collected_amount_paise is distinct from r.amount_paise
    or p_delivery_code !~ '^[0-9]{8}$' or extensions.crypt(p_delivery_code,h.code_hash) is distinct from h.code_hash then
   return jsonb_build_object('status','REJECTED','code','REQUEST_MISMATCH');end if;
  return jsonb_build_object('status','COMPLETED','order_id',r.order_id,'receipt_id',r.id,'amount_paise',r.amount_paise,
    'collected_at',r.collected_at,'order_status','delivered','payment_status','collected');
 end if;
 -- Do not let an unrelated actor inspect terminal order/payment state.
 if not exists(select 1 from public.delivery_assignments where order_id=o.id and partner_id=u) then
  raise exception 'Order unavailable to this rider' using errcode='42501';end if;
 if o.order_status='delivered' then return jsonb_build_object('status','REJECTED','code','ORDER_ALREADY_DELIVERED');end if;
 a:=orders_private.delivery_active_assignment(o.id);
 if a.id is null or a.partner_id is distinct from u or o.user_id=u then
  raise exception 'Current assigned rider required' using errcode='42501';end if;
 if o.order_status<>'out_for_delivery' then return jsonb_build_object('status','REJECTED','code','ORDER_NOT_OUT_FOR_DELIVERY');end if;
 if not exists(select 1 from orders_private.delivery_pickup_events where order_id=o.id and assignment_id=a.id and rider_id=u) then
  return jsonb_build_object('status','REJECTED','code','NO_VERIFIED_PICKUP');end if;
 if p_cash_received is distinct from true then return jsonb_build_object('status','REJECTED','code','CASH_CONFIRMATION_REQUIRED');end if;
 if p_collected_amount_paise is distinct from o.total_payable_paise then return jsonb_build_object('status','REJECTED','code','AMOUNT_MISMATCH');end if;
 select * into p from public.order_payments where order_id=o.id for update;
 if not found or p.payment_method<>'cash_on_delivery' or p.payment_status<>'pending_collection' or p.amount_paise<>o.total_payable_paise
  or p.collected_at is not null or p.collected_by_partner_id is not null or p.reconciled_at is not null
  or p.reconciled_by is not null or p.reconciliation_reference is not null then
  return jsonb_build_object('status','REJECTED','code','PAYMENT_STATE_INVALID');end if;
 select * into h from orders_private.delivery_confirmation_credentials where order_id=o.id and assignment_id=a.id
  and consumed_at is null and invalidated_at is null for update;
 if not found then return jsonb_build_object('status','REJECTED','code','VERIFICATION_REQUIRED');end if;
 select * into g from orders_private.delivery_verification_guards where order_id=o.id for update;
 if not found then return jsonb_build_object('status','REJECTED','code','VERIFICATION_STATE_INVALID');end if;
 t:=clock_timestamp();
 if g.failed_attempts>=20 then return jsonb_build_object('status','REJECTED','code','ORDER_ATTEMPTS_EXHAUSTED');end if;
 if h.attempts>=5 then return jsonb_build_object('status','REJECTED','code','ATTEMPTS_EXHAUSTED');end if;
 if h.expires_at<=t then return jsonb_build_object('status','REJECTED','code','VERIFICATION_EXPIRED');end if;
 if p_delivery_code !~ '^[0-9]{8}$' or extensions.crypt(p_delivery_code,h.code_hash) is distinct from h.code_hash then
  update orders_private.delivery_confirmation_credentials set attempts=attempts+1 where id=h.id;
  update orders_private.delivery_verification_guards set failed_attempts=failed_attempts+1 where order_id=o.id;
  return jsonb_build_object('status','REJECTED','code','VERIFICATION_INCORRECT');end if;
 -- Delivery proof alone is never accepted as cash evidence.
 select * into c from orders_private.cod_customer_attestations where order_id=o.id and assignment_id=a.id
  and customer_id=o.user_id order by attested_at desc,id desc limit 1 for update;
 t:=clock_timestamp();
 if c.id is null then return jsonb_build_object('status','REJECTED','code','CUSTOMER_CASH_ACK_REQUIRED');end if;
 if c.expires_at<=t then return jsonb_build_object('status','REJECTED','code','CASH_ACK_EXPIRED');end if;
 if c.amount_paise<>o.total_payable_paise then return jsonb_build_object('status','REJECTED','code','AMOUNT_MISMATCH');end if;
 -- Recheck code expiry after any final lock wait and expensive verification work.
 if h.expires_at<=t then return jsonb_build_object('status','REJECTED','code','VERIFICATION_EXPIRED');end if;
 insert into orders_private.cod_collection_receipts(order_id,payment_id,assignment_id,verification_id,customer_attestation_id,
  collector_id,request_id,amount_paise,collected_at)
  values(o.id,p.id,a.id,h.id,c.id,u,p_request_id,o.total_payable_paise,t) returning * into r;
 update public.order_payments set payment_status='collected',collected_at=t,collected_by_partner_id=u,
  collection_notes='Verified COD receipt '||r.id::text where id=p.id;
 update orders_private.delivery_confirmation_credentials set consumed_at=t where id=h.id;
 update orders_private.delivery_confirmation_credentials set invalidated_at=t where order_id=o.id and id<>h.id and consumed_at is null and invalidated_at is null;
 update public.orders set order_status='delivered' where id=o.id;
 -- Existing terminal-order trigger completes the assignment, releases the rider and invalidates offers.
 insert into public.order_status_events(order_id,from_status,to_status,actor_type,actor_id,notes)
  values(o.id,'out_for_delivery','delivered','delivery_partner',u,'Customer delivery verification and independently acknowledged COD receipt');
 return jsonb_build_object('status','COMPLETED','order_id',r.order_id,'receipt_id',r.id,'amount_paise',r.amount_paise,
  'collected_at',r.collected_at,'order_status','delivered','payment_status','collected');
end $$;

create function orders_private.report_delivery_exception(p_order_id uuid,p_reason_code text,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();o public.orders%rowtype;e orders_private.delivery_exception_events%rowtype;begin
 if u is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_order_id is null or p_request_id is null or p_reason_code is null or p_reason_code not in
  ('RECIPIENT_UNAVAILABLE','DELIVERY_REFUSED','PAYMENT_UNAVAILABLE','VERIFICATION_FAILED','ADMIN_ASSISTANCE','PAYMENT_DISPUTE','RECONCILIATION_DISCREPANCY') then
  raise exception 'Recognized reason and request UUID required' using errcode='22023';end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found or not (o.user_id=u or orders_private.is_admin() or exists(select 1 from public.delivery_assignments where order_id=o.id and partner_id=u and status in ('assigned','completed'))) then
  raise exception 'Order unavailable to this actor' using errcode='42501';end if;
 if o.order_status not in ('out_for_delivery','delivered') then return jsonb_build_object('status','REJECTED','code','EXCEPTION_STATE_INVALID');end if;
 if o.order_status='delivered' and p_reason_code not in ('PAYMENT_DISPUTE','RECONCILIATION_DISCREPANCY','ADMIN_ASSISTANCE') then
  return jsonb_build_object('status','REJECTED','code','EXCEPTION_STATE_INVALID');end if;
 select * into e from orders_private.delivery_exception_events where actor_id=u and request_id=p_request_id;
 if found then
  if e.order_id<>o.id or e.reason_code<>p_reason_code then raise exception 'Exception request mismatch' using errcode='22023';end if;
 else
  insert into orders_private.delivery_exception_events(order_id,actor_id,request_id,reason_code) values(o.id,u,p_request_id,p_reason_code) returning * into e;
 end if;
 return jsonb_build_object('status','RECORDED','exception_id',e.id,'order_id',o.id,'reason_code',e.reason_code);
end $$;

create function orders_private.invalidate_delivery_credentials() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if old.status='assigned' and new.status<>'assigned' then
  update orders_private.delivery_confirmation_credentials set invalidated_at=clock_timestamp()
    where assignment_id=new.id and consumed_at is null and invalidated_at is null;
 end if;return new;
end $$;
create trigger delivery_assignment_invalidate_credentials after update of status on public.delivery_assignments
 for each row execute function orders_private.invalidate_delivery_credentials();
revoke all on function orders_private.invalidate_delivery_credentials() from public,anon,authenticated;

create function public.order_create_delivery_code(p_order_id uuid,p_request_id uuid) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.create_delivery_code(p_order_id,p_request_id) $$;
create function public.order_acknowledge_cod_tendered(p_order_id uuid,p_cash_tendered boolean,p_request_id uuid) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.acknowledge_cod_tendered(p_order_id,p_cash_tendered,p_request_id) $$;
create function public.order_complete_cod_delivery(p_order_id uuid,p_delivery_code text,p_collected_amount_paise bigint,p_cash_received boolean,p_request_id uuid)
returns jsonb language sql security invoker set search_path='' as $$ select orders_private.complete_cod_delivery(p_order_id,p_delivery_code,p_collected_amount_paise,p_cash_received,p_request_id) $$;
create function public.order_report_delivery_exception(p_order_id uuid,p_reason_code text,p_request_id uuid) returns jsonb
language sql security invoker set search_path='' as $$ select orders_private.report_delivery_exception(p_order_id,p_reason_code,p_request_id) $$;
-- Read-only crash recovery needs no retained plaintext delivery secret.
create function orders_private.cod_completion_result(p_request_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r orders_private.cod_collection_receipts%rowtype;begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_request_id is null then raise exception 'Request UUID required' using errcode='22023';end if;
 select * into r from orders_private.cod_collection_receipts where collector_id=auth.uid() and request_id=p_request_id;
 if not found then return jsonb_build_object('status','NOT_FOUND');end if;
 return jsonb_build_object('status','COMPLETED','order_id',r.order_id,'receipt_id',r.id,'amount_paise',r.amount_paise,
  'collected_at',r.collected_at,'order_status','delivered','payment_status','collected');
end $$;
create function public.order_get_cod_completion_result(p_request_id uuid) returns jsonb
language sql stable security invoker set search_path='' as $$ select orders_private.cod_completion_result(p_request_id) $$;
revoke all on function orders_private.cod_completion_result(uuid),public.order_get_cod_completion_result(uuid) from public,anon,authenticated;
grant execute on function orders_private.cod_completion_result(uuid),public.order_get_cod_completion_result(uuid) to authenticated;
revoke all on function orders_private.create_delivery_code(uuid,uuid),orders_private.acknowledge_cod_tendered(uuid,boolean,uuid),
 orders_private.complete_cod_delivery(uuid,text,bigint,boolean,uuid),orders_private.report_delivery_exception(uuid,text,uuid),
 public.order_create_delivery_code(uuid,uuid),public.order_acknowledge_cod_tendered(uuid,boolean,uuid),
 public.order_complete_cod_delivery(uuid,text,bigint,boolean,uuid),public.order_report_delivery_exception(uuid,text,uuid) from public,anon,authenticated;
grant execute on function orders_private.create_delivery_code(uuid,uuid),orders_private.acknowledge_cod_tendered(uuid,boolean,uuid),
 orders_private.complete_cod_delivery(uuid,text,bigint,boolean,uuid),orders_private.report_delivery_exception(uuid,text,uuid),
 public.order_create_delivery_code(uuid,uuid),public.order_acknowledge_cod_tendered(uuid,boolean,uuid),
 public.order_complete_cod_delivery(uuid,text,bigint,boolean,uuid),public.order_report_delivery_exception(uuid,text,uuid) to authenticated;
