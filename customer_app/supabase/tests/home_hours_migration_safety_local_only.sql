-- LOCAL DISPOSABLE DATABASE ONLY. Requires the current catalog migration.
-- Tests the proposed replacement atomically; rollback restores the old helper.
\set ON_ERROR_STOP on
begin;
create function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$ begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;
create temp table before_function as
select oid, proowner, proacl, prorettype, proargtypes, proargnames,
  proargdefaults::text, provolatile, prosecdef, proconfig
from pg_proc where oid='public.store_open_state(text,timestamptz)'::regprocedure;
create function pg_temp.security_snapshot() returns jsonb language sql as $$
  select jsonb_build_object(
    'tables', (select jsonb_agg(jsonb_build_array(c.oid,c.relacl,
      c.relrowsecurity,c.relforcerowsecurity) order by c.oid)
      from pg_class c join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public' and c.relkind='r'),
    'policies', (select jsonb_agg(to_jsonb(p) order by p.oid) from pg_policy p
      join pg_class c on c.oid=p.polrelid join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public'),
    'columns', (select jsonb_agg(jsonb_build_array(a.attrelid,a.attnum,a.attacl)
      order by a.attrelid,a.attnum) from pg_attribute a
      join pg_class c on c.oid=a.attrelid join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public' and c.relkind='r' and a.attnum>0)
  );
$$;
create temp table before_security as select pg_temp.security_snapshot() j;
create temp table before_counts as select
  (select count(*) from public.stores) stores,
  (select count(*) from public.store_hours) hours,
  (select count(*) from public.store_hour_exceptions) exceptions;

\ir ../proposals/003_store_hours_exception_fix.sql
-- Replacing twice must preserve identity and privileges as well.
\ir ../proposals/003_store_hours_exception_fix.sql
select pg_temp.check((select count(*)=1 from before_function), 'existing helper found');
select pg_temp.check((select to_jsonb(p)=to_jsonb(b) from before_function b
  join (select oid,proowner,proacl,prorettype,proargtypes,proargnames,
    proargdefaults::text,provolatile,prosecdef,proconfig from pg_proc) p using (oid)),
  'function OID owner ACL signature defaults volatility invoker and config unchanged');
select pg_temp.check(pg_temp.security_snapshot()=(select j from before_security),
  'all public table RLS flags policies table and column ACLs unchanged');
select pg_temp.check((select stores=(select count(*) from public.stores)
  and hours=(select count(*) from public.store_hours)
  and exceptions=(select count(*) from public.store_hour_exceptions) from before_counts),
  'replacement changes no store or schedule records');
select pg_temp.check(not has_function_privilege('public',
  'public.store_open_state(text,timestamptz)','execute'), 'PUBLIC execution remains revoked');

insert into public.stores(id,name,status,time_zone) values
  ('safe-hours','Local test','approved','Asia/Kolkata'),
  ('safe-hidden','Local hidden','suspended','Asia/Kolkata'),
  ('safe-ny','Local timezone test','approved','America/New_York');
insert into public.store_hours values
  ('safe-hours',1,'22:00','02:00'),
  ('safe-hours',7,'22:00','02:00'),
  ('safe-hidden',1,'22:00','02:00'),
  ('safe-ny',6,'22:00','02:00');
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-09 23:00 Asia/Kolkata')='open','weekly overnight evening');
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-10 01:30 Asia/Kolkata')='open','weekly overnight next morning');
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-10 02:00 Asia/Kolkata')='closed','weekly end exclusive');
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-09 01:00 Asia/Kolkata')='open','Sunday overnight wraps into Monday');
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-09 17:30 UTC')='open','UTC evaluated in store IST timezone');
select pg_temp.check(public.store_open_state('safe-ny',
  '2026-11-01 01:30-04')='open','DST first 01:30 uses store local time');
select pg_temp.check(public.store_open_state('safe-ny',
  '2026-11-01 01:30-05')='open','DST second 01:30 uses store local time');
insert into public.store_hour_exceptions values
  ('safe-hours','2026-11-09',true,null,null);
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-09 01:00 Asia/Kolkata')='closed','holiday wins over Sunday tail');
select pg_temp.check(public.store_open_state('safe-hours',
  '2026-11-09 23:00 Asia/Kolkata')='closed','holiday wins over Monday opening');

set local role anon;
select pg_temp.check(public.store_open_state('safe-hidden',
  '2026-11-09 23:00 Asia/Kolkata')='unknown','anon helper respects store RLS');
select pg_temp.check(public.store_open_state('safe-ny',
  '2026-11-01 01:30-05')='open','anon can still call approved helper');
reset role;
set local role authenticated;
select pg_temp.check(public.store_open_state('safe-hidden',
  '2026-11-09 23:00 Asia/Kolkata')='unknown','authenticated helper respects store RLS');
select pg_temp.check(public.store_open_state('safe-ny',
  '2026-11-01 01:30-05')='open','authenticated can still call approved helper');
reset role;
rollback;
