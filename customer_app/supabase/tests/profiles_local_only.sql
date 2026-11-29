-- DISPOSABLE LOCAL SUPABASE ONLY, never against a hosted database.
-- Runs in one transaction and rolls back, so no synthetic identity persists.
-- Every check raises an exception on failure; run with psql ON_ERROR_STOP=1.
begin;

-- Local test identities (example.test is a reserved, non-routable domain).
insert into auth.users (id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values
  ('a1111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated',
   'asha.raman@example.test', '{"display_name":"Asha Raman"}', now(), now()),
  ('b2222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated',
   'bala.k@example.test', '{"display_name":"   Bala K   "}', now(), now()),
  ('c3333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated',
   'chitra.s@example.test', jsonb_build_object('display_name', E'\t \n'), now(), now()),
  ('d4444444-4444-4444-8444-444444444444', 'authenticated', 'authenticated',
   'dev.m@example.test', '{}', now(), now()),
  ('e5555555-5555-4555-8555-555555555555', 'authenticated', 'authenticated',
   'esha.v@example.test', jsonb_build_object('display_name', repeat('E', 200)), now(), now());

-- 1. Automatic profile creation after signup, with normalised names.
do $$
begin
  if (select count(*) from public.profiles) <> 5 then
    raise exception 'FAIL: expected 5 auto-created profiles';
  end if;
  if (select display_name from public.profiles where id = 'a1111111-1111-4111-8111-111111111111') <> 'Asha Raman' then
    raise exception 'FAIL: display name not copied from signup metadata';
  end if;
  if (select display_name from public.profiles where id = 'b2222222-2222-4222-8222-222222222222') <> 'Bala K' then
    raise exception 'FAIL: signup display name not trimmed';
  end if;
  if (select display_name from public.profiles where id = 'c3333333-3333-4333-8333-333333333333') is not null then
    raise exception 'FAIL: whitespace-only signup name should become NULL';
  end if;
  if (select display_name from public.profiles where id = 'd4444444-4444-4444-8444-444444444444') is not null then
    raise exception 'FAIL: missing signup name should be NULL';
  end if;
  if (select char_length(display_name) from public.profiles where id = 'e5555555-5555-4555-8555-555555555555') <> 120 then
    raise exception 'FAIL: overlong signup name should be capped at 120';
  end if;
  raise notice 'PASS 1: profiles auto-created on signup with normalised names';
end $$;

-- Prepare an old updated_at so the trigger's effect is observable inside
-- this single transaction (now() is constant within a transaction).
update public.profiles set updated_at = '2000-01-01T00:00:00Z'
  where id = 'a1111111-1111-4111-8111-111111111111';

-- Act as Asha, a signed-in customer.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'a1111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claims',
  '{"sub":"a1111111-1111-4111-8111-111111111111","role":"authenticated"}', true);

do $$
declare
  affected integer;
begin
  -- 2-4. Ownership: only Asha's own row is visible.
  if (select count(*) from public.profiles) <> 1 then
    raise exception 'FAIL: cross-account read possible';
  end if;
  if (select id from public.profiles) <> 'a1111111-1111-4111-8111-111111111111' then
    raise exception 'FAIL: visible profile is not owned by the caller';
  end if;
  if exists (select 1 from public.profiles where id = 'b2222222-2222-4222-8222-222222222222') then
    raise exception 'FAIL: another user''s profile is readable';
  end if;
  raise notice 'PASS 2-4: own profile readable, others hidden';

  -- 5. Own display name update, and updated_at refresh.
  update public.profiles set display_name = 'Asha R.'
    where id = 'a1111111-1111-4111-8111-111111111111';
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'FAIL: own update denied'; end if;
  if (select updated_at from public.profiles) <= '2000-01-01T00:00:00Z' then
    raise exception 'FAIL: updated_at not refreshed by trigger';
  end if;
  raise notice 'PASS 5: own display name updated; updated_at refreshed';

  -- 6. Updating another user's profile affects nothing.
  update public.profiles set display_name = 'Hijacked'
    where id = 'b2222222-2222-4222-8222-222222222222';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL: cross-account update'; end if;
  raise notice 'PASS 6: cross-account update blocked';

  -- 7. Changing the user id is not permitted.
  begin
    update public.profiles set id = 'b2222222-2222-4222-8222-222222222222';
    raise exception 'FAIL: identity mutation allowed';
  exception when insufficient_privilege then null;
  end;
  -- Clients cannot write timestamps either.
  begin
    update public.profiles set updated_at = now() - interval '1 day';
    raise exception 'FAIL: client can write updated_at';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS 7: id and timestamp changes blocked';

  -- 8. Direct insertion is not permitted.
  begin
    insert into public.profiles (id, display_name)
      values ('f6666666-6666-4666-8666-666666666666', 'Forged');
    raise exception 'FAIL: direct insert allowed';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS 8: direct insert blocked';

  -- 9. Direct deletion is not permitted.
  begin
    delete from public.profiles where id = 'a1111111-1111-4111-8111-111111111111';
    raise exception 'FAIL: direct delete allowed';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS 9: direct delete blocked';

  -- 10. Display name longer than 120 characters is rejected.
  begin
    update public.profiles set display_name = repeat('x', 121)
      where id = 'a1111111-1111-4111-8111-111111111111';
    raise exception 'FAIL: 121-character name accepted';
  exception when check_violation then null;
  end;
  -- Exactly 120 is still fine.
  update public.profiles set display_name = repeat('y', 120)
    where id = 'a1111111-1111-4111-8111-111111111111';
  raise notice 'PASS 10: 121 chars rejected, 120 accepted';

  -- 11. Blank and whitespace-only names are rejected.
  begin
    update public.profiles set display_name = ''
      where id = 'a1111111-1111-4111-8111-111111111111';
    raise exception 'FAIL: empty name accepted';
  exception when check_violation then null;
  end;
  begin
    update public.profiles set display_name = '     '
      where id = 'a1111111-1111-4111-8111-111111111111';
    raise exception 'FAIL: spaces-only name accepted';
  exception when check_violation then null;
  end;
  begin
    update public.profiles set display_name = E'\t\n '
      where id = 'a1111111-1111-4111-8111-111111111111';
    raise exception 'FAIL: tab/newline-only name accepted';
  exception when check_violation then null;
  end;
  raise notice 'PASS 11: blank and whitespace-only names rejected';

  -- 12. NULL display name is allowed.
  update public.profiles set display_name = null
    where id = 'a1111111-1111-4111-8111-111111111111';
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'FAIL: NULL display name rejected'; end if;
  raise notice 'PASS 12: NULL display name allowed';

  -- 13. Trigger functions cannot be called directly by customers.
  begin
    perform public.create_customer_profile();
    raise exception 'FAIL: authenticated can execute create_customer_profile';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS 13: authenticated cannot execute trigger functions';
end $$;

reset role;

-- Another user's row was untouched by Asha's attempts.
do $$
begin
  if (select display_name from public.profiles where id = 'b2222222-2222-4222-8222-222222222222') <> 'Bala K' then
    raise exception 'FAIL: another user''s profile was modified';
  end if;
  raise notice 'PASS 6b: other profile unchanged';
end $$;

-- 14. Anonymous visitors can neither read nor update.
set local role anon;
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$
begin
  begin
    perform * from public.profiles;
    raise exception 'FAIL: anonymous read allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set display_name = 'Anon';
    raise exception 'FAIL: anonymous update allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.set_profile_updated_at();
    raise exception 'FAIL: anon can execute set_profile_updated_at';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS 14: anonymous read, update and function calls blocked';
end $$;
reset role;

-- 15. Function and table security settings, from the catalogue.
do $$
declare
  fn text;
begin
  foreach fn in array array[
    'public.create_customer_profile()',
    'public.set_profile_updated_at()'
  ] loop
    if has_function_privilege('anon', fn, 'execute')
       or has_function_privilege('authenticated', fn, 'execute') then
      raise exception 'FAIL: % executable by anon/authenticated', fn;
    end if;
    if exists (
      select 1 from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
      where p.oid = fn::regprocedure and a.grantee = 0 and a.privilege_type = 'EXECUTE'
    ) then
      raise exception 'FAIL: % executable by PUBLIC', fn;
    end if;
    if not exists (
      select 1 from pg_proc p
      where p.oid = fn::regprocedure and 'search_path=""' = any (p.proconfig)
    ) then
      raise exception 'FAIL: % has a mutable search_path', fn;
    end if;
  end loop;
  if not (select prosecdef from pg_proc where oid = 'public.create_customer_profile()'::regprocedure) then
    raise exception 'FAIL: signup trigger must be SECURITY DEFINER to insert profiles';
  end if;
  if (select prosecdef from pg_proc where oid = 'public.set_profile_updated_at()'::regprocedure) then
    raise exception 'FAIL: updated_at trigger should not be SECURITY DEFINER';
  end if;
  if not (select relrowsecurity from pg_class where oid = 'public.profiles'::regclass) then
    raise exception 'FAIL: row level security is not enabled';
  end if;
  if has_table_privilege('anon', 'public.profiles', 'select')
     or has_table_privilege('authenticated', 'public.profiles', 'insert')
     or has_table_privilege('authenticated', 'public.profiles', 'delete')
     or has_column_privilege('authenticated', 'public.profiles', 'id', 'update')
     or not has_column_privilege('authenticated', 'public.profiles', 'display_name', 'update') then
    raise exception 'FAIL: table/column grants are not minimal';
  end if;
  raise notice 'PASS 15: function EXECUTE restricted, search_path locked, RLS on, grants minimal';
end $$;

-- 16. Deleting the auth user removes the profile (cascade).
delete from auth.users where id = 'd4444444-4444-4444-8444-444444444444';
do $$
begin
  if exists (select 1 from public.profiles where id = 'd4444444-4444-4444-8444-444444444444') then
    raise exception 'FAIL: profile not removed with its auth user';
  end if;
  raise notice 'PASS 16: profile deleted with auth user';
end $$;

rollback;
