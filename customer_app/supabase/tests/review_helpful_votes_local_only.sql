-- LOCAL DISPOSABLE DATABASE ONLY. Exercises proposal 007 (after 006).
\set ON_ERROR_STOP on
begin;

create or replace function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;

create or replace function pg_temp.rejects(stmt text, code text)
returns boolean language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  return sqlstate = code;
end $$;

create or replace function pg_temp.as_user(id uuid) returns void
language sql as $$
  -- Both forms: the local image's auth.uid() reads claim.sub.
  select set_config('request.jwt.claim.sub', id::text, true);
  select set_config('request.jwt.claims',
    json_build_object('sub', id, 'role', 'authenticated')::text, true);
$$;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000e1', 'e1@local.invalid'),
  ('00000000-0000-0000-0000-0000000000e2', 'e2@local.invalid');
insert into public.reviews (id, author_id, product_id, rating, status) values
  ('10000000-0000-0000-0000-000000000001',
   '00000000-0000-0000-0000-0000000000e1', 'prod-chennai-01', 5, 'published'),
  ('10000000-0000-0000-0000-000000000002',
   '00000000-0000-0000-0000-0000000000e2', 'prod-chennai-01', 2, 'pending');

set local role authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into public.review_helpful_votes (review_id)
  values ('10000000-0000-0000-0000-000000000001');
select pg_temp.check(pg_temp.rejects($q$insert into public.review_helpful_votes
  (review_id) values ('10000000-0000-0000-0000-000000000001')$q$, '23505'),
  'one vote per user per review');
select pg_temp.check(pg_temp.rejects($q$insert into public.review_helpful_votes
  (review_id) values ('10000000-0000-0000-0000-000000000002')$q$, '42501'),
  'cannot vote on an unpublished review');
select pg_temp.check(pg_temp.rejects($q$insert into public.review_helpful_votes
  (review_id, user_id) values ('10000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-0000000000e2')$q$, '42501'),
  'cannot vote as someone else');

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
insert into public.review_helpful_votes (review_id)
  values ('10000000-0000-0000-0000-000000000001');
select pg_temp.check((select count(*) from public.review_helpful_votes) = 1,
  'a customer sees only their own vote');
select pg_temp.check((select helpful_count from public.review_helpful_counts(
  array['10000000-0000-0000-0000-000000000001'::uuid])) = 2,
  'public count includes everyone''s votes');
delete from public.review_helpful_votes;
select pg_temp.check((select helpful_count from public.review_helpful_counts(
  array['10000000-0000-0000-0000-000000000001'::uuid])) = 1,
  'undo removes only your own vote');
reset role;

set local role anon;
select pg_temp.check(pg_temp.rejects($q$insert into public.review_helpful_votes
  (review_id) values ('10000000-0000-0000-0000-000000000001')$q$, '42501'),
  'anon cannot vote');
select pg_temp.check(pg_temp.rejects(
  $q$select * from public.review_helpful_votes$q$, '42501'),
  'anon cannot read votes');
select pg_temp.check(not exists (select 1 from public.review_helpful_counts(
  array['10000000-0000-0000-0000-000000000002'::uuid])),
  'counts never reveal unpublished reviews');
reset role;

select pg_temp.check(p.prosecdef and p.proconfig = array['search_path=""'],
  'counts function: definer with empty search_path')
from pg_proc p where p.oid = 'public.review_helpful_counts'::regproc;

rollback;
