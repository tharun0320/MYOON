\set ON_ERROR_STOP on
begin;
do $$ begin
 if to_regprocedure('public.order_create_delivery_code(uuid,uuid)') is null or
    to_regprocedure('public.order_acknowledge_cod_tendered(uuid,boolean,uuid)') is null or
    to_regprocedure('public.order_complete_cod_delivery(uuid,text,bigint,boolean,uuid)') is null then
  raise exception 'FAIL: verified delivery/COD RPC contract missing';end if;
 raise notice 'PASS: delivery/COD RPC contracts exist';
end $$;
rollback;
