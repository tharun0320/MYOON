-- DISPOSABLE LOCAL DATABASE ONLY. Exercise rollback without deleting base objects.
\set ON_ERROR_STOP on
begin;
drop function public.cart_validate(text),public.cart_merge_guest(uuid,jsonb),
  public.cart_mutate(text,uuid,text,text,integer,text),public.cart_get();
drop schema cart_private cascade;
drop table public.cart_lines,public.customer_carts;
do $$ begin
  if to_regclass('public.cart_lines') is not null or to_regnamespace('cart_private') is not null then
    raise exception 'FAIL: cart rollback incomplete'; end if;
  if to_regclass('public.profiles') is null or to_regclass('public.product_offers') is null
    or to_regclass('public.offer_variant_stock') is null
    or to_regprocedure('public.get_product_details(text,text)') is null then
    raise exception 'FAIL: cart rollback damaged migration001006';
  end if;
  raise notice 'PASS: cart rollback removes only proposal008 objects';
end $$;
rollback;
do $$ begin
  if to_regclass('public.cart_lines') is null or to_regprocedure('public.cart_get()') is null then
    raise exception 'FAIL: rollback transaction recovery'; end if;
  raise notice 'PASS: rollback transaction restored cart schema';
end $$;
