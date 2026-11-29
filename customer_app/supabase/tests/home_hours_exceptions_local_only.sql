-- LOCAL DISPOSABLE DATABASE ONLY. Fails against the current migration and
-- passes after proposals/003_store_hours_exception_fix.sql. Never run hosted.
\set ON_ERROR_STOP on
begin;
create function pg_temp.check(ok boolean, what text) returns void
language plpgsql as $$ begin
  if ok is distinct from true then raise exception 'FAIL: %', what; end if;
  raise notice 'PASS: %', what;
end $$;
insert into public.stores(id,name,status) values ('edge-hours','Test','approved');
insert into public.store_hours values ('edge-hours',1,'22:00','02:00');
insert into public.store_hour_exceptions values
  ('edge-hours','2026-11-09',true,null,null);
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-10 01:00 Asia/Kolkata') = 'closed', 'closed exception suppresses weekly tail');
update public.store_hour_exceptions set is_closed=false,opens_at='20:00',closes_at='01:00';
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-09 00:30 Asia/Kolkata') = 'closed', 'overnight exception does not open before its start date');
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-09 21:00 Asia/Kolkata') = 'open', 'special overnight evening opens');
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-10 00:30 Asia/Kolkata') = 'open', 'special overnight tail opens');
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-10 01:30 Asia/Kolkata') = 'closed', 'shortened special tail replaces weekly tail');
update public.store_hour_exceptions set opens_at='10:00',closes_at='18:00';
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-10 01:00 Asia/Kolkata') = 'closed', 'daytime exception suppresses weekly overnight tail');
update public.store_hour_exceptions set opens_at='20:00',closes_at='01:00';
delete from public.store_hours where store_id='edge-hours';
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-10 00:30 Asia/Kolkata') = 'open', 'special overnight tail works without weekly hours');
insert into public.store_hour_exceptions values
  ('edge-hours','2026-11-10',true,null,null);
select pg_temp.check(public.store_open_state('edge-hours',
  '2026-11-10 00:30 Asia/Kolkata') = 'closed', 'today closed overrides yesterday special tail');
rollback;
