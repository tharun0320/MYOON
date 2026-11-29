-- Run as postgres against a disposable local database with the frozen Orders bundle first
-- and then 030_admin_auth.sql applied. It rolls back all synthetic fixture records.
begin;

insert into auth.users(id, email, created_at, updated_at)
values
  ('04b10000-0000-4000-8000-000000000001', 'legacy-isolation-one@myoon-admin.test', now(), now()),
  ('04b10000-0000-4000-8000-000000000002', 'legacy-isolation-two@myoon-admin.test', now(), now()),
  ('04b10000-0000-4000-8000-000000000003', 'legacy-isolation-three@myoon-admin.test', now(), now()),
  ('04b10000-0000-4000-8000-000000000004', 'legacy-isolation-control@myoon-admin.test', now(), now());

insert into public.admin_users (
  user_id, role, is_active, employee_email, employee_status, employee_revision,
  employee_auth_after, employee_factor_id
) values
  ('04b10000-0000-4000-8000-000000000001', 'super_admin', false,
    'legacy-isolation-one@myoon-admin.test', 'active', 1, now(), gen_random_uuid()),
  ('04b10000-0000-4000-8000-000000000002', 'verification_officer', false,
    'legacy-isolation-two@myoon-admin.test', 'active', 1, now(), gen_random_uuid()),
  ('04b10000-0000-4000-8000-000000000003', 'approval_manager', false,
    'legacy-isolation-three@myoon-admin.test', 'active', 1, now(), gen_random_uuid());
insert into public.admin_users (user_id, role, is_active)
values ('04b10000-0000-4000-8000-000000000004', 'support_admin', true);

set local role authenticated;

do $check$
declare
  actor uuid;
begin
  for actor in select unnest(array[
    '04b10000-0000-4000-8000-000000000001'::uuid,
    '04b10000-0000-4000-8000-000000000002'::uuid,
    '04b10000-0000-4000-8000-000000000003'::uuid
  ]) loop
    perform set_config('request.jwt.claims',
      jsonb_build_object('sub', actor, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    if orders_private.is_admin() then
      raise exception 'Employee gained the legacy Orders role';
    end if;
    begin
      perform public.admin_list_dispatch_escalations('pending');
      raise exception 'Employee gained legacy dispatch administration';
    exception when insufficient_privilege then null;
    end;
    begin
      perform public.admin_list_notification_failures(1);
      raise exception 'Employee gained legacy notification administration';
    exception when insufficient_privilege then null;
    end;
  end loop;
  perform set_config('request.jwt.claims',
    '{"sub":"04b10000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal2"}', true);
  if not orders_private.is_admin() then
    raise exception 'Legacy test control did not retain its legacy role';
  end if;
  raise notice 'All three employee roles denied the legacy Orders helper and dispatch/notification admin endpoints. Legacy control retained its prior role.';
end
$check$;
rollback;

