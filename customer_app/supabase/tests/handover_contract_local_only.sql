\set ON_ERROR_STOP on
begin;
do $$ begin
 if to_regprocedure('public.order_acknowledge_handover(uuid,uuid,uuid)') is null or
    to_regprocedure('public.rider_confirm_handover(uuid)') is null then
   raise exception 'FAIL: verified handover RPC contract missing';
 end if;
 raise notice 'PASS: verified handover RPC contract exists';
end $$;
rollback;
