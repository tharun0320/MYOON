\set ON_ERROR_STOP on
begin;
-- Synthetic fixtures already loaded into the NEW local container only.
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-0000-0000-000000000001',true);
select set_config('orders.internal_caller','true',true);
do $$ begin
 begin
  perform orders_private.create_dispatch_wave('f1000001-0000-0000-0000-000000000001',1);
  raise exception 'FAIL: caller-set scheduler flag bypasses staff authorization';
 exception when insufficient_privilege then raise notice 'PASS: spoofed scheduler setting rejected';end;
end $$;
rollback;
