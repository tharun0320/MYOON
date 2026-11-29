\set ON_ERROR_STOP on
begin;
do $$ begin
 perform set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
 set local role authenticated;
 begin perform public.rider_get_notifications(20);raise exception 'Unexpected baseline';exception when insufficient_privilege then raise notice 'REPRODUCED: notification read permission gap';end;
 begin perform public.rider_register_device_token('synthetic-hardening-owned-token','android');raise exception 'Unexpected baseline';exception when insufficient_privilege then raise notice 'REPRODUCED: registration helper permission gap';end;
 reset role;
 perform public.rider_register_device_token('synthetic-hardening-owned-token','android');
end $$;
-- A narrow temporary grant exposes the latent ownership bug that permission errors mask.
-- This grant and all fixtures roll back; it is not the final security design.
grant execute on function orders_private.register_device_token(text,text) to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000002',true);
do $$ declare r jsonb;begin
 r:=public.rider_register_device_token('synthetic-hardening-owned-token','android');
 if r->>'user_id'<>'d1000000-0000-0000-0000-000000000002' then raise exception 'Expected ownership defect absent';end if;
 raise notice 'REPRODUCED: token takeover after enabling only the missing helper grant';
end $$;
reset role;
do $$ declare r jsonb;begin
 update public.rider_presence set last_seen_at=clock_timestamp();
 update public.rider_presence set last_seen_at=clock_timestamp()+interval '1 hour' where user_id='d1000000-0000-0000-0000-000000000001';
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 r:=public.order_dispatch_create_wave('f1000001-0000-0000-0000-000000000001',1);
 if not exists(select 1 from public.delivery_offers where order_id='f1000001-0000-0000-0000-000000000001' and partner_id='d1000000-0000-0000-0000-000000000001') then raise exception 'Expected future GPS defect absent';end if;
 raise notice 'REPRODUCED: future-dated rider receives a discovery offer';
end $$;
rollback;
