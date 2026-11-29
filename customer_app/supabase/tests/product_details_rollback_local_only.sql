-- LOCAL DISPOSABLE DATABASE ONLY. Rehearses the documented rollback of
-- proposals 007 then 006 inside a transaction, then confirms migrations
-- 001-005 still work. The final rollback leaves the database unchanged.
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

-- 007 (only when that proposal is applied; hosted does not have it)
drop function if exists public.review_helpful_counts(uuid[]);
drop table if exists public.review_helpful_votes;
-- 006
drop function public.get_product_details(text, text);
drop function public.get_product_reviews(text, integer, integer);
drop table public.product_size_guides, public.offer_variant_stock,
  public.product_variants, public.product_images;
alter table public.product_offers drop constraint product_offers_id_product_key;
revoke select (body) on public.reviews from anon, authenticated;
alter table public.reviews drop column body;
alter table public.products drop column attributes, drop column description;

select pg_temp.check(not exists (select 1 from pg_proc
  where proname in ('get_product_details', 'get_product_reviews',
    'review_helpful_counts')), 'new functions removed');
select pg_temp.check(to_regclass('public.product_variants') is null
  and to_regclass('public.review_helpful_votes') is null, 'new tables removed');

set local role anon;
select pg_temp.check(jsonb_array_length(public.get_home()->'featuredProducts') > 0,
  'get_home still works');
select pg_temp.check(public.search_catalog(p_query => 'saree') ? 'products',
  'search_catalog still works');
select pg_temp.check(public.search_stores(p_query => '') ? 'total',
  'search_stores still works');
reset role;

rollback;
