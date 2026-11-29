\set ON_ERROR_STOP on

begin;

do $$
begin
  if to_regprocedure('public.admin_context()') is null then
    raise exception 'Admin context RPC has not been installed';
  end if;

  if not has_function_privilege('authenticated', 'public.admin_context()', 'EXECUTE')
      or has_function_privilege('anon', 'public.admin_context()', 'EXECUTE')
      or has_function_privilege('service_role', 'public.admin_context()', 'EXECUTE') then
    raise exception 'Admin context RPC has an incorrect execute ACL';
  end if;

  if not has_function_privilege('service_role',
      'public.admin_prepare_employee_invite(uuid)', 'EXECUTE')
      or has_function_privilege('authenticated',
      'public.admin_prepare_employee_invite(uuid)', 'EXECUTE') then
    raise exception 'Invite dispatch has an incorrect execute ACL';
  end if;

  if to_regprocedure('admin_private.reserve_owner_recovery(text,text)') is null then
    raise exception 'Local operator recovery has not been installed';
  end if;
  if not has_function_privilege('postgres', 'admin_private.reserve_owner_recovery(text,text)', 'EXECUTE')
      or to_regprocedure('public.admin_reserve_owner_recovery(text,text)') is not null
      or exists (
        select 1 from unnest(array['anon', 'authenticated', 'service_role']) as roles(name)
        where has_function_privilege(name, 'admin_private.reserve_owner_recovery(text,text)', 'EXECUTE')
      ) then
    raise exception 'Local operator recovery has an incorrect execute ACL';
  end if;
  begin
    perform admin_private.reserve_owner_recovery('sql-owner-unknown@myoon-admin.test', 'SQL acceptance probe');
    raise exception 'Operator recovery accepted an unrelated identity';
  exception when sqlstate '42501' then null;
  end;

  if exists (
    select 1 from unnest(array['anon', 'authenticated', 'service_role']) as roles(name)
    where has_schema_privilege(name, 'admin_private', 'USAGE')
      or has_table_privilege(name, 'public.admin_users', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE')
      or has_table_privilege(name, 'admin_private.audit_log', 'INSERT, UPDATE, DELETE, TRUNCATE')
  ) then
    raise exception 'An API role can access employee records directly or modify audit history';
  end if;

  insert into admin_private.audit_log (action, reason) values ('test_probe', 'SQL acceptance probe');

  begin
    update admin_private.audit_log set reason = 'Altered' where action = 'test_probe';
    raise exception 'An audit row could be updated';
  exception when sqlstate '42501' then null;
  end;

  begin
    delete from admin_private.audit_log where action = 'test_probe';
    raise exception 'An audit row could be deleted';
  exception when sqlstate '42501' then null;
  end;

  begin
    truncate table admin_private.audit_log;
    raise exception 'Audit history could be truncated';
  exception when sqlstate '42501' then null;
  end;
end;
$$;

set local role service_role;

do $$
begin
  begin
    perform admin_private.reserve_owner_recovery('sql-owner-unknown@myoon-admin.test', 'SQL acceptance probe');
    raise exception 'Service role could reserve operator recovery';
  exception when sqlstate '42501' then null;
  end;

  begin
    insert into admin_private.audit_log (action, reason) values ('test_probe', 'Unauthorized insert');
    raise exception 'Service role could insert an audit event';
  exception when sqlstate '42501' then null;
  end;

  begin
    update admin_private.audit_log set reason = 'Altered' where action = 'test_probe';
    raise exception 'Service role could update an audit event';
  exception when sqlstate '42501' then null;
  end;

  begin
    delete from admin_private.audit_log where action = 'test_probe';
    raise exception 'Service role could delete an audit event';
  exception when sqlstate '42501' then null;
  end;

  begin
    truncate table admin_private.audit_log;
    raise exception 'Service role could truncate the audit log';
  exception when sqlstate '42501' then null;
  end;
end;
$$;

reset role;
set local role authenticated;

do $$
begin
  begin
    perform public.admin_context();
    raise exception 'An authenticated role without a verified employee session could read context';
  exception when sqlstate '42501' then
    if sqlerrm <> 'ACCESS_DENIED' then
      raise;
    end if;
  end;
end;
$$;

reset role;

-- Isolate the first-bootstrap history inside this transaction so the test also works
-- after local employees have been enrolled.
do $$
declare
  v_email text := 'sql-bootstrap-' || gen_random_uuid() || '@myoon-admin.test';
  v_replacement_email text := 'sql-bootstrap-' || gen_random_uuid() || '@myoon-admin.test';
  v_old_user_id uuid := gen_random_uuid();
  v_same_user_id uuid := gen_random_uuid();
  v_old_session_id uuid := gen_random_uuid();
  v_replacement_user_id uuid := gen_random_uuid();
  v_invite jsonb;
  v_same_replacement jsonb;
  v_replacement jsonb;
  v_operation_id uuid;
  v_same_operation_id uuid;
  v_other_user_id uuid := gen_random_uuid();
  v_other_email text := 'sql-other-' || gen_random_uuid() || '@myoon-admin.test';
  v_expired_emp_id uuid := gen_random_uuid();
  v_expired_emp_email text := 'sql-expired-emp-' || gen_random_uuid() || '@myoon-admin.test';
  v_expired_emp_op uuid;
  v_expired_emp_nonce uuid;
  v_replaced_emp admin_private.invitations;
  v_state text;
  v_regular_actor uuid := gen_random_uuid();
  v_regular_operation_id uuid;
  v_recovery jsonb;
begin
  update admin_private.invitations set actor_user_id = gen_random_uuid() where actor_user_id is null;
  update public.admin_users set role = 'support_admin', employee_email = null,
    employee_status = null, employee_revision = null, employee_factor_id = null, employee_auth_after = null
  where employee_email is not null;

  v_invite := admin_private.reserve_bootstrap(v_email);
  v_operation_id := (v_invite->>'operationId')::uuid;
  insert into auth.users(id, instance_id, aud, role, email, invited_at, confirmation_token, raw_user_meta_data, created_at, updated_at)
  values (v_old_user_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    v_email, clock_timestamp(), 'old-bootstrap-token', jsonb_build_object('myoon_employee_invite', v_invite->>'deliveryNonce'),
    clock_timestamp(), clock_timestamp());
  insert into auth.identities(provider_id, user_id, identity_data, provider)
  values (v_old_user_id::text, v_old_user_id, jsonb_build_object('email', v_email), 'email');
  perform admin_private.bind_invite(v_operation_id, v_old_user_id, true);
  if admin_private.reserve_bootstrap(v_email)->>'userId' <> v_old_user_id::text then
    raise exception 'A valid pending bootstrap invite could not be retried';
  end if;

  insert into auth.sessions(id, user_id, created_at, updated_at, aal)
  values (v_old_session_id, v_old_user_id, clock_timestamp(), clock_timestamp(), 'aal1');
  update admin_private.invitations set expires_at = clock_timestamp() - interval '1 minute'
  where operation_id = v_operation_id;

  -- An expired pending invite must not allow setting a password.
  begin
    update auth.users set encrypted_password = 'synthetic-password-hash' where id = v_old_user_id;
    set constraints all immediate;
    raise exception 'An expired pending employee could set a password';
  exception when sqlstate '42501' then null;
  end;

  -- Same-email replacement for an expired unconsumed bootstrap invitation.
  v_same_replacement := admin_private.reserve_bootstrap(v_email);
  v_same_operation_id := (v_same_replacement->>'operationId')::uuid;
  if v_same_operation_id = v_operation_id
      or (v_same_replacement->>'userId') is not null
      or (v_same_replacement->>'deliveryNonce') = (v_invite->>'deliveryNonce')
      or not exists (
        select 1 from admin_private.invitations where operation_id = v_operation_id and cancelled_at is not null
      ) or exists (
        select 1 from auth.users where id = v_old_user_id
      ) or exists (
        select 1 from auth.sessions where id = v_old_session_id
      ) or not exists (
        select 1 from admin_private.audit_log where target_user_id = v_old_user_id
          and action = 'bootstrap_invite_expired' and actor_user_id is null
      ) then
    raise exception 'Expired same-email bootstrap replacement did not retire the prior reservation cleanly';
  end if;
  begin
    perform admin_private.bind_invite(v_operation_id, v_old_user_id, true);
    raise exception 'An expired replaced bootstrap operation could still be bound';
  exception when sqlstate '40001' then
    if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
  end;

  -- Bind the same-email replacement, then expire it and replace with a DIFFERENT bootstrap email.
  insert into auth.users(id, instance_id, aud, role, email, invited_at, confirmation_token, raw_user_meta_data, created_at, updated_at)
  values (v_same_user_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    v_email, clock_timestamp(), 'second-bootstrap-token', jsonb_build_object('myoon_employee_invite', v_same_replacement->>'deliveryNonce'),
    clock_timestamp(), clock_timestamp());
  insert into auth.identities(provider_id, user_id, identity_data, provider)
  values (v_same_user_id::text, v_same_user_id, jsonb_build_object('email', v_email), 'email');
  perform admin_private.bind_invite(v_same_operation_id, v_same_user_id, true);
  insert into auth.sessions(id, user_id, created_at, updated_at, aal)
  values (v_old_session_id, v_same_user_id, clock_timestamp(), clock_timestamp(), 'aal1');
  update admin_private.invitations set expires_at = clock_timestamp() - interval '1 minute'
  where operation_id = v_same_operation_id;

  v_replacement := admin_private.reserve_bootstrap(v_replacement_email);
  if v_replacement->>'email' <> v_replacement_email or not exists (
      select 1 from admin_private.invitations where operation_id = v_same_operation_id and cancelled_at is not null
    ) or not exists (
      select 1 from public.admin_users where user_id = v_same_user_id and employee_status = 'revoked'
    ) or not exists (
      select 1 from auth.users where id = v_same_user_id and email = v_email and confirmation_token = ''
    ) or exists (
      select 1 from auth.sessions where id = v_old_session_id
    ) or not exists (
      select 1 from admin_private.audit_log where target_user_id = v_same_user_id
        and action = 'bootstrap_invite_expired' and actor_user_id is null
    ) then
    raise exception 'Expired different-email bootstrap replacement did not retire the previous reservation, token, and sessions';
  end if;
  begin
    perform admin_private.bind_invite(v_same_operation_id, v_same_user_id, true);
    raise exception 'A replaced bootstrap invite could be bound again';
  exception when sqlstate '40001' then
    if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
  end;
  begin
    perform admin_private.reserve_bootstrap(v_email);
    raise exception 'A retired bootstrap email could be reserved again';
  exception when sqlstate '40001' then
    if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
  end;

  insert into auth.users(id, instance_id, aud, role, email, invited_at, email_confirmed_at,
    raw_user_meta_data, created_at, updated_at)
  values (v_replacement_user_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    v_replacement_email, clock_timestamp(), clock_timestamp(),
    jsonb_build_object('myoon_employee_invite', v_replacement->>'deliveryNonce'), clock_timestamp(), clock_timestamp());
  insert into auth.identities(provider_id, user_id, identity_data, provider)
  values (v_replacement_user_id::text, v_replacement_user_id, jsonb_build_object('email', v_replacement_email), 'email');
  perform admin_private.bind_invite((v_replacement->>'operationId')::uuid, v_replacement_user_id, true);

  -- Genuine dedicated expired regular employee invitation can be replaced, while old op stays refused.
  insert into admin_private.invitations(email, role, reason, actor_user_id, authorized_at, created_at, expires_at)
  values (v_expired_emp_email, 'verification_officer', 'Initial regular invite', v_replacement_user_id,
    clock_timestamp(), clock_timestamp(), clock_timestamp() + interval '1 minute')
  returning operation_id, delivery_nonce into v_expired_emp_op, v_expired_emp_nonce;
  insert into auth.users(id, instance_id, aud, role, email, invited_at, confirmation_token, raw_user_meta_data, created_at, updated_at)
  values (v_expired_emp_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    v_expired_emp_email, clock_timestamp(), 'old-emp-token',
    jsonb_build_object('myoon_employee_invite', v_expired_emp_nonce::text),
    clock_timestamp(), clock_timestamp());
  insert into auth.identities(provider_id, user_id, identity_data, provider)
  values (v_expired_emp_id::text, v_expired_emp_id, jsonb_build_object('email', v_expired_emp_email), 'email');
  insert into public.admin_users(user_id, role, is_active, employee_email, employee_status,
    employee_revision, employee_auth_after)
  values (v_expired_emp_id, 'verification_officer', false, v_expired_emp_email, 'pending', 1, clock_timestamp());
  update admin_private.invitations set user_id = v_expired_emp_id, expires_at = clock_timestamp() - interval '1 minute'
  where operation_id = v_expired_emp_op;

  begin
    perform public.admin_prepare_employee_invite(v_expired_emp_op);
    raise exception 'Invite prepare replayed an expired regular invite';
  exception when sqlstate '40001' then
    if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
  end;
  begin
    perform public.admin_bind_employee_invite(v_expired_emp_op, v_expired_emp_id);
    raise exception 'Invite bind replayed an expired regular invite';
  exception when sqlstate '40001' then
    if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
  end;

  v_replaced_emp := admin_private.reserve_invite(v_expired_emp_email, 'approval_manager', 'Replacement after expiry', v_replacement_user_id, null);
  if v_replaced_emp.operation_id = v_expired_emp_op
      or v_replaced_emp.user_id is not null
      or v_replaced_emp.delivery_nonce = v_expired_emp_nonce
      or v_replaced_emp.role <> 'approval_manager'
      or not exists (
        select 1 from admin_private.invitations where operation_id = v_expired_emp_op and cancelled_at is not null
      ) or exists (
        select 1 from auth.users where id = v_expired_emp_id
      ) or not exists (
        select 1 from admin_private.audit_log where target_user_id = v_expired_emp_id
          and action = 'employee_invite_expired'
      ) then
    raise exception 'Expired regular employee invitation replacement did not retire old invite cleanly';
  end if;

  -- Non-dedicated customer collision, consumed, and revoked invitations must remain blocked.
  insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  values (v_other_user_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    v_other_email, clock_timestamp(), clock_timestamp());
  insert into public.admin_users(user_id, role, is_active, employee_email, employee_status,
    employee_revision, employee_auth_after)
  values (v_other_user_id, 'verification_officer', false, v_other_email, 'pending', 1, clock_timestamp());
  insert into admin_private.invitations(email, role, reason, actor_user_id, authorized_at, user_id,
    created_at, expires_at)
  values (v_other_email, 'verification_officer', 'SQL invite check', v_regular_actor, clock_timestamp(),
    v_other_user_id, clock_timestamp(), clock_timestamp() + interval '1 minute')
  returning operation_id into v_regular_operation_id;

  foreach v_state in array array['expired', 'consumed', 'revoked'] loop
    update admin_private.invitations set
      expires_at = case when v_state = 'expired' then clock_timestamp() - interval '1 minute'
        else clock_timestamp() + interval '1 minute' end,
      consumed_at = case when v_state = 'consumed' then clock_timestamp() else null end
    where operation_id = v_regular_operation_id;
    if v_state = 'revoked' then
      update public.admin_users set employee_status = 'revoked' where user_id = v_other_user_id;
    end if;

    begin
      perform admin_private.reserve_invite(v_other_email, 'verification_officer', 'SQL invite check', v_regular_actor, null);
      raise exception 'Invite reserve replayed a % invite', v_state;
    exception when sqlstate '40001' then
      if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
    end;
    begin
      perform public.admin_prepare_employee_invite(v_regular_operation_id);
      raise exception 'Invite prepare replayed a % invite', v_state;
    exception when sqlstate '40001' then
      if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
    end;
    begin
      perform public.admin_bind_employee_invite(v_regular_operation_id, v_other_user_id);
      raise exception 'Invite bind replayed a % invite', v_state;
    exception when sqlstate '40001' then
      if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
    end;
  end loop;

  update admin_private.invitations set consumed_at = clock_timestamp()
  where operation_id = (v_replacement->>'operationId')::uuid;
  begin
    perform admin_private.reserve_bootstrap('sql-new-' || gen_random_uuid() || '@myoon-admin.test');
    raise exception 'Initial bootstrap could be repeated after consumption';
  exception when sqlstate '40001' then
    if sqlerrm <> 'INVITE_CONFLICT' then raise; end if;
  end;

  update public.admin_users set role = 'super_admin', employee_status = 'active', employee_factor_id = gen_random_uuid()
  where user_id in (v_replacement_user_id, v_other_user_id);

  -- An active employee must not accept an unapproved password update outside recovery_pending.
  begin
    update auth.users set encrypted_password = 'unauthorized-password-reset' where id = v_replacement_user_id;
    set constraints all immediate;
    raise exception 'An active employee accepted an unapproved password update';
  exception when sqlstate '42501' then null;
  end;

  -- v_other_user_id lacks is_dedicated_identity; make it a real dedicated identity so 2 active super admins block owner recovery.
  update auth.users set invited_at = clock_timestamp(), email_confirmed_at = clock_timestamp() where id = v_other_user_id;
  insert into auth.identities(provider_id, user_id, identity_data, provider)
  values (v_other_user_id::text, v_other_user_id, jsonb_build_object('email', v_other_email), 'email');

  begin
    perform admin_private.reserve_owner_recovery(v_replacement_email, 'Verify local operator eligibility');
    raise exception 'Operator recovery was allowed despite another active Super Admin';
  exception when sqlstate '42501' then null;
  end;

  update public.admin_users set employee_status = 'recovery_pending', employee_factor_id = null
  where user_id = v_other_user_id;
  v_recovery := admin_private.reserve_owner_recovery(v_replacement_email, 'Verify local operator eligibility');
  if v_recovery->>'userId' is distinct from v_replacement_user_id::text then
    raise exception 'A different recovery_pending Super Admin blocked operator recovery';
  end if;
end;
$$;

rollback;
