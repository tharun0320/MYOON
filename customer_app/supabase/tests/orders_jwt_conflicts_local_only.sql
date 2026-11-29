-- TEST INSTRUMENTATION ONLY; never a proposal or migration. Applied exclusively
-- by the identity-checked fresh local JWT runner. No fabricated SQLSTATE raises.
create schema if not exists jwt_acceptance_test;
revoke all on schema jwt_acceptance_test from public,anon,authenticated;
create table if not exists jwt_acceptance_test.allowed_users(user_id uuid primary key references auth.users(id));
create table if not exists jwt_acceptance_test.counters(id integer primary key,value integer not null);
insert into jwt_acceptance_test.counters values(1,0),(2,0),(3,0) on conflict do nothing;
create or replace function public.jwt_test_serialization() returns jsonb
language plpgsql security definer set search_path='' set default_transaction_isolation='serializable' as $$
declare v integer;begin
 if auth.uid() is null or not exists(select 1 from jwt_acceptance_test.allowed_users where user_id=auth.uid()) then
  raise exception 'Local test identity required' using errcode='42501';end if;
 perform set_config('application_name','jwt_test_serialization',true);
 select value into v from jwt_acceptance_test.counters where id=3;
 perform pg_sleep(3);
 update jwt_acceptance_test.counters set value=v+1 where id=3;
 return jsonb_build_object('isolation',current_setting('transaction_isolation'),'value',v+1);
end $$;
create or replace function public.jwt_test_deadlock(p_first integer) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not exists(select 1 from jwt_acceptance_test.allowed_users where user_id=auth.uid()) then
  raise exception 'Local test identity required' using errcode='42501';end if;
 if p_first not in (1,2) or p_first is null then raise exception 'Test row required' using errcode='22023';end if;
 perform set_config('application_name','jwt_test_deadlock',true);
 perform 1 from jwt_acceptance_test.counters where id=p_first for update;
 perform pg_sleep(3);
 perform 1 from jwt_acceptance_test.counters where id=3-p_first for update;
 update jwt_acceptance_test.counters set value=value+1 where id in (1,2);
 return jsonb_build_object('status','OK');
end $$;
revoke all on function public.jwt_test_serialization(),public.jwt_test_deadlock(integer) from public,anon,authenticated;
grant execute on function public.jwt_test_serialization(),public.jwt_test_deadlock(integer) to authenticated;
notify pgrst,'reload schema';
