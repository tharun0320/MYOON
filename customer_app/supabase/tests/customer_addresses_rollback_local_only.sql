-- DISPOSABLE LOCAL DATABASE ONLY. Exercise reversible rollback atomically.
\set ON_ERROR_STOP on
begin;
drop function public.address_list(),public.address_save(jsonb,uuid,boolean,uuid),public.address_delete(uuid),public.address_set_default(uuid);
drop schema address_private cascade;
drop table public.customer_addresses;
do $$ begin
 if to_regclass('public.customer_addresses') is not null or to_regnamespace('address_private') is not null then raise exception 'FAIL: rollback incomplete'; end if;
 if to_regclass('public.profiles') is null or to_regprocedure('public.cart_get()') is null or to_regprocedure('public.get_product_details(text,text)') is null then raise exception 'FAIL: rollback damaged base'; end if;
 raise notice 'PASS: address rollback removes only proposal009 objects';
end $$;
rollback;
do $$ begin
 if to_regclass('public.customer_addresses') is null or to_regprocedure('public.address_list()') is null then raise exception 'FAIL: recovery incomplete'; end if;
 raise notice 'PASS: rollback transaction restored address proposal';
end $$;
