-- LOCAL ONLY (Step 04B.1). Load after the seller seeds that create store_staff and seller_accounts.
-- Session and MFA checks below use the installed GoTrue v2.198.0 database representation.

begin;

create schema if not exists admin_private;
revoke all on schema admin_private from public, anon, authenticated, service_role;

-- Compatible with Orders Proposal 011. Employee rows must keep the legacy Orders flag off.
create table if not exists public.admin_users (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  role text not null default 'support_admin',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.admin_users
  add column if not exists employee_email text,
  add column if not exists employee_status text,
  add column if not exists employee_revision integer,
  add column if not exists employee_auth_after timestamptz,
  add column if not exists employee_factor_id uuid,
  drop constraint if exists admin_users_role_check,
  drop constraint if exists admin_users_membership_check;

alter table public.admin_users add constraint admin_users_membership_check check (
  (
    employee_email is null and employee_status is null and employee_revision is null
    and employee_auth_after is null and employee_factor_id is null and role in ('super_admin', 'support_admin')
  ) or (
    employee_email is not null and employee_email = lower(employee_email)
    and employee_status is not null and employee_status in ('pending', 'active', 'recovery_pending', 'revoked')
    and employee_revision is not null and employee_revision > 0 and employee_auth_after is not null
    and (employee_status = 'active') = (employee_factor_id is not null)
    and role in ('super_admin', 'verification_officer', 'approval_manager') and not is_active
  )
);

create unique index if not exists admin_users_employee_email_idx
  on public.admin_users(employee_email) where employee_email is not null;
alter table public.admin_users enable row level security;
alter table public.admin_users force row level security;
revoke all on public.admin_users from public, anon, authenticated, service_role;

-- A session ID is retained after logout and expiry so it cannot bootstrap a second admin session.
create table if not exists admin_private.sessions (
  session_id uuid primary key,
  user_id uuid not null,
  started_at timestamptz not null,
  last_seen_at timestamptz not null,
  expires_at timestamptz not null,
  ended_at timestamptz
);
create index if not exists admin_sessions_live_user_idx
  on admin_private.sessions(user_id) where ended_at is null;

create table if not exists admin_private.invitations (
  operation_id uuid primary key default gen_random_uuid(),
  delivery_nonce uuid not null unique default gen_random_uuid(),
  email text not null,
  role text not null,
  reason text not null,
  actor_user_id uuid,
  actor_session_id uuid,
  actor_revision integer,
  authorized_at timestamptz not null,
  user_id uuid unique,
  created_at timestamptz not null,
  expires_at timestamptz not null,
  cancelled_at timestamptz,
  consumed_at timestamptz
);
create unique index if not exists admin_invitations_open_email_idx
  on admin_private.invitations(email) where cancelled_at is null;

create table if not exists admin_private.recoveries (
  operation_id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  actor_user_id uuid,
  expected_revision integer not null,
  reason text not null,
  created_at timestamptz not null,
  expires_at timestamptz not null,
  password_changed_at timestamptz,
  consumed_at timestamptz,
  unique (user_id, expected_revision)
);
alter table admin_private.recoveries
  add column if not exists password_changed_at timestamptz,
  alter column actor_user_id drop not null;

-- Keep only retained IDs and sanitized reason text. Auth deletion cannot erase audit history.
create table if not exists admin_private.audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid,
  actor_role text,
  action text not null,
  target_user_id uuid,
  reason text not null,
  created_at timestamptz not null default clock_timestamp()
);
alter table admin_private.audit_log add column if not exists actor_role text;
create index if not exists admin_audit_created_at_idx on admin_private.audit_log(created_at desc, id desc);

alter table admin_private.sessions enable row level security;
alter table admin_private.invitations enable row level security;
alter table admin_private.recoveries enable row level security;
alter table admin_private.audit_log enable row level security;
revoke all on all tables in schema admin_private from public, anon, authenticated, service_role;

create or replace function admin_private.prevent_audit_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'AUDIT_IMMUTABLE' using errcode = '42501';
end;
$$;

drop trigger if exists admin_audit_no_row_change on admin_private.audit_log;
create trigger admin_audit_no_row_change before update or delete on admin_private.audit_log
for each row execute function admin_private.prevent_audit_change();
drop trigger if exists admin_audit_no_truncate on admin_private.audit_log;
create trigger admin_audit_no_truncate before truncate on admin_private.audit_log
for each statement execute function admin_private.prevent_audit_change();

create or replace function admin_private.stamp_audit_actor_role()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  select e.role into new.actor_role from public.admin_users e
  where e.user_id = new.actor_user_id and e.employee_email is not null;
  return new;
end;
$$;

drop trigger if exists admin_audit_actor_role on admin_private.audit_log;
create trigger admin_audit_actor_role before insert on admin_private.audit_log
for each row execute function admin_private.stamp_audit_actor_role();

-- Membership-changing transactions take this lock before any employee or admin-session row.
create or replace function admin_private.lock_employees()
returns void
language sql
set search_path = ''
as $$
  select pg_advisory_xact_lock(40801, 1);
$$;

create or replace function admin_private.email_input(p_email text)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_email text := lower(btrim(p_email));
begin
  if v_email is null or char_length(v_email) > 254
      or v_email !~ '^[a-z0-9][a-z0-9._+-]*@myoon-admin[.]test$' then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;
  return v_email;
end;
$$;

create or replace function admin_private.reason_input(p_reason text)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_reason text := btrim(p_reason);
  v_compact text := regexp_replace(v_reason, '[^[:alnum:]]', '', 'g');
begin
  if v_reason is null or char_length(v_reason) not between 3 and 160
      or v_reason ~ '[[:cntrl:]@]'
      or v_compact ~* '[a-z]{5}[0-9]{4}[a-z]|[0-9]{10,}' then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;
  return v_reason;
end;
$$;

create or replace function admin_private.is_dedicated_identity(
  p_user_id uuid, p_email text, p_require_confirmation boolean
)
returns boolean
language sql stable
set search_path = ''
as $$
  select exists (
    select 1 from auth.users u
    where u.id = p_user_id and lower(u.email) = p_email and u.invited_at is not null
      and u.deleted_at is null and not u.is_anonymous and not u.is_sso_user
      and (u.banned_until is null or u.banned_until <= statement_timestamp())
      and nullif(u.phone, '') is null and u.phone_confirmed_at is null
      and (not p_require_confirmation or u.email_confirmed_at is not null)
      and exists (
        select 1 from auth.identities i
        where i.user_id = u.id and i.provider = 'email' and i.email = p_email
      )
      and not exists (
        select 1 from auth.identities i
        where i.user_id = u.id and i.provider <> 'email'
      )
      and not exists (select 1 from public.seller_accounts a where a.user_id = u.id)
      and not exists (select 1 from public.store_staff s where s.user_id = u.id)
  );
$$;

-- GoTrue derives AMR timestamps from the latest auth.mfa_amr_claims.updated_at, rounded down
-- to seconds. Match that live evidence to the signed claim, including for ordinary reads.
create or replace function admin_private.password_session(p_require_totp boolean)
returns table(
  user_id uuid, session_id uuid, auth_created_at timestamptz, auth_not_after timestamptz,
  factor_id uuid, factor_created_at timestamptz, totp_at timestamptz
)
language plpgsql
set search_path = ''
as $$
declare
  v_jwt jsonb := auth.jwt();
  v_session_id text := v_jwt->>'session_id';
  v_user_id uuid := auth.uid();
  v_amr jsonb := v_jwt->'amr';
begin
  if v_user_id is null or v_jwt->>'role' is distinct from 'authenticated'
      or v_session_id is null or not pg_input_is_valid(v_session_id, 'uuid')
      or jsonb_typeof(v_amr) is distinct from 'array'
      or (p_require_totp and v_jwt->>'aal' is distinct from 'aal2') then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  return query
  select s.user_id, s.id, s.created_at, s.not_after, f.id, f.created_at, totp.updated_at
  from auth.sessions s
  join auth.users u on u.id = s.user_id and nullif(u.encrypted_password, '') is not null
  join auth.mfa_amr_claims pwd on pwd.session_id = s.id and pwd.authentication_method = 'password'
  left join auth.mfa_amr_claims totp on totp.session_id = s.id and totp.authentication_method = 'totp'
  left join auth.mfa_factors f on f.id = s.factor_id and f.user_id = s.user_id
    and f.factor_type = 'totp' and f.status = 'verified'
  where s.id = v_session_id::uuid and s.user_id = v_user_id
    and s.oauth_client_id is null and s.created_at is not null
    and (s.not_after is null or s.not_after > clock_timestamp())
    and exists (
      select 1 from jsonb_array_elements(v_amr) claim
      where claim->>'method' = 'password'
        and claim->>'timestamp' = floor(extract(epoch from pwd.updated_at))::text
    )
    and (
      not p_require_totp or (
        s.aal = 'aal2' and f.id is not null
        and totp.updated_at >= f.created_at and totp.updated_at <= clock_timestamp()
        and exists (
          select 1 from jsonb_array_elements(v_amr) claim
          where claim->>'method' = 'totp'
            and claim->>'timestamp' = floor(extract(epoch from totp.updated_at))::text
        )
      )
    );

  if not found then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
end;
$$;

create or replace function admin_private.capabilities(p_role text)
returns text[]
language sql immutable
set search_path = ''
as $$
  select case p_role
    when 'super_admin' then array['employees.manage', 'audit.view']
    when 'verification_officer' then array['applications.read', 'applications.verify', 'applications.request_corrections']
    when 'approval_manager' then array['applications.read', 'applications.request_corrections', 'applications.decide']
    else array[]::text[]
  end;
$$;

create or replace function admin_private.session_context(p_capability text, p_fresh_totp boolean)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_auth record;
  v_employee public.admin_users;
  v_expires_at timestamptz;
  v_capabilities text[];
begin
  select * into strict v_auth from admin_private.password_session(true);
  select * into v_employee from public.admin_users e
  where e.user_id = v_auth.user_id and e.employee_status = 'active'
  for share;

  if not found or v_auth.auth_created_at < v_employee.employee_auth_after
      or v_auth.factor_id is distinct from v_employee.employee_factor_id
      or not admin_private.is_dedicated_identity(v_auth.user_id, v_employee.employee_email, true) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  v_capabilities := admin_private.capabilities(v_employee.role);
  if p_capability is not null and not p_capability = any(v_capabilities) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  update admin_private.sessions s set last_seen_at = greatest(s.last_seen_at, clock_timestamp())
  where s.session_id = v_auth.session_id and s.user_id = v_auth.user_id and s.ended_at is null
    and least(s.last_seen_at + interval '15 minutes', s.expires_at,
      v_auth.auth_created_at + interval '8 hours', v_auth.auth_not_after) > clock_timestamp()
  returning least(s.last_seen_at + interval '15 minutes', s.expires_at,
      v_auth.auth_created_at + interval '8 hours', v_auth.auth_not_after)
  into v_expires_at;

  if not found then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  if p_fresh_totp and v_auth.totp_at <= clock_timestamp() - interval '5 minutes' then
    raise exception 'MFA_FRESH_REQUIRED' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'userId', v_employee.user_id, 'email', v_employee.employee_email, 'role', v_employee.role,
    'capabilities', v_capabilities, 'expiresAt', v_expires_at
  );
end;
$$;

create or replace function admin_private.invalidate_sessions(p_user_id uuid, p_now timestamptz)
returns void
language plpgsql
set search_path = ''
as $$
begin
  update admin_private.sessions set ended_at = p_now where user_id = p_user_id and ended_at is null;
  -- GoTrue's FK cascades to refresh_tokens and mfa_amr_claims for each session.
  delete from auth.sessions where user_id = p_user_id;
end;
$$;

create or replace function admin_private.require_another_super_admin(p_target public.admin_users)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if p_target.role = 'super_admin' and p_target.employee_status = 'active'
      and not exists (
        select 1 from public.admin_users e
        where e.user_id <> p_target.user_id and e.employee_status = 'active' and e.role = 'super_admin'
          and admin_private.is_dedicated_identity(e.user_id, e.employee_email, true)
      ) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.admin_login_eligible()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_auth record;
begin
  select * into strict v_auth from admin_private.password_session(false);
  if not exists (
    select 1 from public.admin_users e
    where e.user_id = v_auth.user_id and v_auth.auth_created_at >= e.employee_auth_after
      and v_auth.auth_created_at + interval '8 hours' > clock_timestamp()
      and admin_private.is_dedicated_identity(e.user_id, e.employee_email, true)
      and (
        (e.employee_status = 'active' and exists (
          select 1 from auth.mfa_factors f where f.id = e.employee_factor_id and f.user_id = e.user_id
            and f.factor_type = 'totp' and f.status = 'verified'
        ))
        or (e.employee_status = 'pending' and exists (
          select 1 from admin_private.invitations i
          where i.user_id = e.user_id and i.cancelled_at is null and i.consumed_at is null
            and i.expires_at > clock_timestamp()
        ))
        or (e.employee_status = 'recovery_pending' and exists (
          select 1 from admin_private.recoveries r
          where r.user_id = e.user_id and r.expected_revision = e.employee_revision - 1
            and r.consumed_at is null and r.expires_at > clock_timestamp()
            and v_auth.auth_created_at >= r.password_changed_at
        ))
      )
  ) or exists (
    select 1 from admin_private.sessions s where s.session_id = v_auth.session_id
      and (s.ended_at is not null or least(s.last_seen_at + interval '15 minutes', s.expires_at) <= clock_timestamp())
  ) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  return jsonb_build_object('eligible', true);
end;
$$;

create or replace function public.admin_session_start()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_auth record;
  v_employee public.admin_users;
  v_now timestamptz;
  v_expires_at timestamptz;
begin
  perform admin_private.lock_employees();
  select * into strict v_auth from admin_private.password_session(true);
  select * into v_employee from public.admin_users e
  where e.user_id = v_auth.user_id and e.employee_status in ('active', 'pending', 'recovery_pending')
  for update;
  v_now := clock_timestamp();
  v_expires_at := least(v_auth.auth_created_at + interval '8 hours', v_auth.auth_not_after);

  if not found or v_auth.auth_created_at < v_employee.employee_auth_after or v_expires_at <= v_now
      or not admin_private.is_dedicated_identity(v_auth.user_id, v_employee.employee_email, true) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  if v_employee.employee_status = 'pending' then
    update admin_private.invitations set consumed_at = v_now
    where user_id = v_employee.user_id and email = v_employee.employee_email
      and expires_at > v_now and consumed_at is null and cancelled_at is null
      and v_auth.factor_created_at >= created_at;
    if not found then
      raise exception 'ACCESS_DENIED' using errcode = '42501';
    end if;
    insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
    values (v_employee.user_id, 'employee_activated', v_employee.user_id, 'Invitation accepted with password and TOTP');
  elsif v_employee.employee_status = 'recovery_pending' then
    update admin_private.recoveries r set consumed_at = v_now
    where r.user_id = v_employee.user_id and r.expected_revision = v_employee.employee_revision - 1
      and r.expires_at > v_now and r.consumed_at is null
      and v_auth.auth_created_at >= r.password_changed_at and v_auth.factor_created_at >= r.password_changed_at;
    if not found then
      raise exception 'ACCESS_DENIED' using errcode = '42501';
    end if;
    insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
    values (v_employee.user_id, 'employee_recovered', v_employee.user_id, 'New password and TOTP session verified');
  end if;

  if v_employee.employee_status <> 'active' then
    update public.admin_users set employee_status = 'active', employee_revision = employee_revision + 1,
      employee_factor_id = v_auth.factor_id, updated_at = v_now where user_id = v_employee.user_id;
  end if;

  insert into admin_private.sessions(session_id, user_id, started_at, last_seen_at, expires_at)
  values (v_auth.session_id, v_auth.user_id, v_now, v_now, v_expires_at)
  on conflict (session_id) do nothing;
  if found then
    insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
    values (v_employee.user_id, 'session_started', v_employee.user_id, 'Employee session started');
  end if;

  return admin_private.session_context(null, false);
end;
$$;

create or replace function public.admin_context()
returns jsonb
language sql security definer
set search_path = ''
as $$
  select admin_private.session_context(null, false);
$$;

create or replace function public.admin_session_end()
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_auth record;
begin
  select * into strict v_auth from admin_private.password_session(false);
  update admin_private.sessions set ended_at = clock_timestamp()
  where session_id = v_auth.session_id and user_id = v_auth.user_id and ended_at is null;
  if found then
    insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
    values (v_auth.user_id, 'session_ended', v_auth.user_id, 'Employee session ended');
    delete from auth.sessions where id = v_auth.session_id and user_id = v_auth.user_id;
  end if;
end;
$$;

create or replace function admin_private.employee_json(p_employee public.admin_users)
returns jsonb
language sql immutable
set search_path = ''
as $$
  select jsonb_build_object('userId', p_employee.user_id, 'email', p_employee.employee_email,
    'role', p_employee.role, 'status', p_employee.employee_status, 'revision', p_employee.employee_revision);
$$;

create or replace function public.admin_employees_list()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
begin
  perform admin_private.session_context('employees.manage', false);
  return jsonb_build_object('employees', coalesce((
    select jsonb_agg(admin_private.employee_json(e) order by e.employee_email)
    from public.admin_users e where e.employee_email is not null
  ), '[]'::jsonb));
end;
$$;

create or replace function public.admin_employee_change(
  p_user_id uuid, p_expected_revision integer, p_role text, p_action text, p_reason text
)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_target public.admin_users;
  v_now timestamptz;
  v_reason text;
begin
  perform admin_private.lock_employees();
  perform admin_private.session_context('employees.manage', true);
  v_reason := admin_private.reason_input(p_reason);
  if p_user_id is null or p_expected_revision is null or p_expected_revision < 1
      or p_action is null or p_action not in ('set_role', 'revoke')
      or (p_action = 'set_role' and (p_role is null
        or p_role not in ('super_admin', 'verification_officer', 'approval_manager'))) then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;
  if p_user_id = v_actor then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  select * into v_target from public.admin_users
  where user_id = p_user_id and employee_email is not null for update;
  if not found then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  if v_target.employee_revision <> p_expected_revision or v_target.employee_status = 'revoked'
      or (p_action = 'set_role' and v_target.employee_status <> 'active') then
    raise exception 'REVISION_CONFLICT' using errcode = '40001';
  end if;
  if p_action = 'set_role' and p_role = v_target.role then
    return admin_private.employee_json(v_target);
  end if;

  perform admin_private.require_another_super_admin(v_target);
  v_now := clock_timestamp();
  update public.admin_users set
    role = case when p_action = 'set_role' then p_role else role end,
    employee_status = case when p_action = 'revoke' then 'revoked' else employee_status end,
    employee_factor_id = case when p_action = 'revoke' then null else employee_factor_id end,
    employee_revision = employee_revision + 1, updated_at = v_now, employee_auth_after = v_now
  where user_id = p_user_id returning * into v_target;
  perform admin_private.invalidate_sessions(p_user_id, v_now);
  insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
  values (v_actor, case when p_action = 'revoke' then 'employee_revoked' else 'employee_role_changed' end,
    p_user_id, v_reason);
  return admin_private.employee_json(v_target);
end;
$$;

create or replace function public.admin_audit_log_list()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
begin
  perform admin_private.session_context('audit.view', false);
  return jsonb_build_object('events', coalesce((
    select jsonb_agg(jsonb_build_object('id', a.id, 'actorUserId', a.actor_user_id, 'actorRole', a.actor_role,
      'action', a.action, 'targetUserId', a.target_user_id, 'reason', a.reason, 'createdAt', a.created_at)
      order by a.created_at desc, a.id desc)
    from (select * from admin_private.audit_log order by created_at desc, id desc limit 200) a
  ), '[]'::jsonb));
end;
$$;

-- Resolve a GoTrue-created candidate. The worker-only nonce corroborates provenance;
-- entitlement still comes exclusively from the transactionally bound invitation.
create or replace function admin_private.invite_candidate(
  p_invite admin_private.invitations, p_requested_user uuid
)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_user auth.users;
begin
  select * into v_user from auth.users u
  where lower(u.email) = p_invite.email and not u.is_sso_user;
  if not found then
    if p_requested_user is not null or exists (
      select 1 from auth.users u where lower(u.email) = p_invite.email
    ) then
      raise exception 'INVITE_CONFLICT' using errcode = '40001';
    end if;
    return null;
  end if;
  if (p_requested_user is not null and p_requested_user <> v_user.id)
      or v_user.created_at is null or v_user.created_at < p_invite.created_at
      or v_user.invited_at is null or v_user.invited_at < p_invite.created_at
      or v_user.raw_user_meta_data->>'myoon_employee_invite' is distinct from p_invite.delivery_nonce::text
      or not admin_private.is_dedicated_identity(v_user.id, p_invite.email, false) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;
  return v_user.id;
end;
$$;

create or replace function admin_private.invitation_is_pending(p_invite admin_private.invitations, p_now timestamptz)
returns boolean
language sql stable
set search_path = ''
as $$
  select p_invite.cancelled_at is null and p_invite.consumed_at is null and p_invite.expires_at > p_now
    and (p_invite.user_id is null or exists (
      select 1 from public.admin_users e
      where e.user_id = p_invite.user_id and e.employee_email = p_invite.email
        and e.role = p_invite.role and e.employee_status = 'pending'
        and admin_private.is_dedicated_identity(e.user_id, e.employee_email, false)
    ));
$$;

create or replace function admin_private.retire_expired_invite(
  p_invite admin_private.invitations, p_actor uuid, p_reason text, p_now timestamptz, p_same_email boolean
)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_old_user_id uuid;
begin
  if p_invite.cancelled_at is not null or p_invite.consumed_at is not null
      or p_invite.expires_at > p_now or (p_actor is null) is distinct from (p_invite.actor_user_id is null) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  if p_invite.user_id is null then
    if exists (select 1 from public.admin_users e where e.employee_email = p_invite.email) then
      raise exception 'INVITE_CONFLICT' using errcode = '40001';
    end if;
  elsif not exists (
    select 1 from public.admin_users e
    where e.user_id = p_invite.user_id and e.employee_email = p_invite.email and e.employee_status = 'pending'
  ) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  v_old_user_id := admin_private.invite_candidate(p_invite, p_invite.user_id);
  if v_old_user_id is not null and (
    exists (select 1 from admin_private.sessions s where s.user_id = v_old_user_id)
    or exists (select 1 from public.seller_applications sa where sa.reviewer_user_id = v_old_user_id)
    or exists (select 1 from public.customer_carts c where c.user_id = v_old_user_id)
    or exists (select 1 from public.checkout_quotes q where q.user_id = v_old_user_id)
    or exists (select 1 from public.reviews r where r.author_id = v_old_user_id)
  ) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  update admin_private.invitations set cancelled_at = p_now where operation_id = p_invite.operation_id;

  if p_same_email then
    if v_old_user_id is not null then
      perform admin_private.invalidate_sessions(v_old_user_id, p_now);
      delete from auth.users where id = v_old_user_id and lower(email) = p_invite.email;
    end if;
  else
    if v_old_user_id is not null then
      update auth.users set encrypted_password = null, confirmation_token = '', confirmation_sent_at = null,
        recovery_token = '', recovery_sent_at = null, reauthentication_token = '', reauthentication_sent_at = null,
        updated_at = p_now
      where id = v_old_user_id and lower(email) = p_invite.email;
      perform admin_private.invalidate_sessions(v_old_user_id, p_now);
      delete from auth.one_time_tokens where user_id = v_old_user_id;
      delete from auth.mfa_factors where user_id = v_old_user_id;
    end if;
    update public.admin_users set employee_status = 'revoked', employee_revision = employee_revision + 1,
      employee_factor_id = null, employee_auth_after = p_now, updated_at = p_now
    where user_id = coalesce(p_invite.user_id, v_old_user_id) and employee_email = p_invite.email
      and employee_status = 'pending';
  end if;

  insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
  values (
    p_actor,
    case when p_actor is null then 'bootstrap_invite_expired' else 'employee_invite_expired' end,
    coalesce(p_invite.user_id, v_old_user_id),
    p_reason
  );
end;
$$;

create or replace function admin_private.reserve_invite(
  p_email text, p_role text, p_reason text, p_actor uuid, p_session_id uuid
)
returns admin_private.invitations
language plpgsql
set search_path = ''
as $$
declare
  v_invite admin_private.invitations;
  v_actor_revision integer;
  v_now timestamptz := clock_timestamp();
begin
  select employee_revision into v_actor_revision from public.admin_users where user_id = p_actor;
  select * into v_invite from admin_private.invitations i
  where i.email = p_email and i.cancelled_at is null for update;
  if found then
    if v_invite.consumed_at is null and v_invite.expires_at <= v_now then
      perform admin_private.retire_expired_invite(
        v_invite, p_actor,
        case when p_actor is null then 'Local operator replaced expired initial invitation' else p_reason end,
        v_now, true
      );
    else
      if not admin_private.invitation_is_pending(v_invite, v_now)
          or v_invite.actor_user_id is distinct from p_actor
          or v_invite.role <> p_role or v_invite.reason <> p_reason then
        raise exception 'INVITE_CONFLICT' using errcode = '40001';
      end if;
      update admin_private.invitations set actor_session_id = p_session_id, actor_revision = v_actor_revision,
        authorized_at = v_now
      where operation_id = v_invite.operation_id returning * into v_invite;
      return v_invite;
    end if;
  end if;

  if exists (
    select 1 from admin_private.invitations i
    where i.email = p_email and (i.cancelled_at is null or i.consumed_at is not null)
  ) or exists (select 1 from auth.users u where lower(u.email) = p_email)
    or exists (select 1 from public.admin_users e where e.employee_email = p_email) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  insert into admin_private.invitations(email, role, reason, actor_user_id, actor_session_id,
    actor_revision, authorized_at, created_at, expires_at)
  values (p_email, p_role, p_reason, p_actor, p_session_id, v_actor_revision, v_now, v_now,
    v_now + interval '1 hour') returning * into v_invite;
  insert into admin_private.audit_log(actor_user_id, action, reason)
  values (p_actor, case when p_actor is null then 'bootstrap_reserved' else 'employee_invite_reserved' end, p_reason);
  return v_invite;
end;
$$;

create or replace function public.admin_reserve_employee_invite(p_email text, p_role text, p_reason text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_invite admin_private.invitations;
begin
  perform admin_private.lock_employees();
  perform admin_private.session_context('employees.manage', true);
  if p_role is null or p_role not in ('super_admin', 'verification_officer', 'approval_manager') then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;
  v_invite := admin_private.reserve_invite(admin_private.email_input(p_email), p_role,
    admin_private.reason_input(p_reason), auth.uid(), (auth.jwt()->>'session_id')::uuid);
  return jsonb_build_object('operationId', v_invite.operation_id, 'email', v_invite.email, 'userId', v_invite.user_id);
end;
$$;

create or replace function admin_private.require_invitation(p_operation_id uuid, p_operator_bootstrap boolean)
returns admin_private.invitations
language plpgsql
set search_path = ''
as $$
declare
  v_invite admin_private.invitations;
  v_now timestamptz := clock_timestamp();
begin
  select * into v_invite from admin_private.invitations
  where operation_id = p_operation_id and cancelled_at is null for update;
  if not found or p_operator_bootstrap is distinct from (v_invite.actor_user_id is null)
      or not admin_private.invitation_is_pending(v_invite, v_now) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  if not p_operator_bootstrap and (
    v_invite.authorized_at <= v_now - interval '5 minutes' or not exists (
      select 1 from public.admin_users e
      join admin_private.sessions a on a.session_id = v_invite.actor_session_id and a.user_id = e.user_id
      join auth.sessions s on s.id = a.session_id and s.user_id = e.user_id and s.aal = 'aal2'
      join auth.mfa_factors f on f.id = s.factor_id and f.id = e.employee_factor_id and f.user_id = e.user_id
        and f.factor_type = 'totp' and f.status = 'verified'
      join auth.mfa_amr_claims totp on totp.session_id = s.id and totp.authentication_method = 'totp'
      where e.user_id = v_invite.actor_user_id and e.employee_status = 'active' and e.role = 'super_admin'
        and e.employee_revision = v_invite.actor_revision and s.created_at >= e.employee_auth_after
        and admin_private.is_dedicated_identity(e.user_id, e.employee_email, true)
        and a.ended_at is null
        and least(a.last_seen_at + interval '15 minutes', a.expires_at, s.not_after) > v_now
        and totp.updated_at > v_now - interval '5 minutes'
        and totp.updated_at >= f.created_at and totp.updated_at <= v_now
    )
  ) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  return v_invite;
end;
$$;

create or replace function admin_private.reserve_bootstrap(p_email text)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_email text := admin_private.email_input(p_email);
  v_invite admin_private.invitations;
  v_previous admin_private.invitations;
  v_now timestamptz;
  v_user_id uuid;
begin
  perform admin_private.lock_employees();
  v_now := clock_timestamp();
  if exists (
    select 1 from admin_private.invitations i where i.actor_user_id is null and i.consumed_at is not null
  ) or (
    exists (select 1 from admin_private.invitations i where i.email = v_email)
    and not exists (
      select 1 from admin_private.invitations i where i.email = v_email and i.actor_user_id is null
        and i.cancelled_at is null and i.consumed_at is null
    )
  ) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  if exists (
    select 1 from admin_private.invitations i
    where i.actor_user_id is null and i.cancelled_at is null and i.email <> v_email
      and i.expires_at > v_now
  ) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  -- Only an expired, unconsumed initial setup can be replaced. Keep its old
  -- email reservation and Auth account separate from a different approved identity.
  for v_previous in
    select * from admin_private.invitations i
    where i.actor_user_id is null and i.cancelled_at is null and i.consumed_at is null
      and i.email <> v_email and i.expires_at <= v_now
    order by i.operation_id for update
  loop
    perform admin_private.retire_expired_invite(
      v_previous, null, 'Local operator replaced expired initial invitation', v_now, false
    );
  end loop;

  if exists (
    select 1 from public.admin_users e where e.employee_status <> 'revoked' and e.employee_email <> v_email
  ) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  v_invite := admin_private.reserve_invite(v_email, 'super_admin', 'Local operator initial bootstrap', null, null);
  v_user_id := coalesce(v_invite.user_id, admin_private.invite_candidate(v_invite, null));
  return jsonb_build_object('operationId', v_invite.operation_id, 'email', v_invite.email,
    'userId', v_user_id, 'deliveryNonce', v_invite.delivery_nonce);
end;
$$;

create or replace function public.admin_prepare_employee_invite(p_operation_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_invite admin_private.invitations;
  v_user_id uuid;
begin
  perform admin_private.lock_employees();
  v_invite := admin_private.require_invitation(p_operation_id, false);
  v_user_id := coalesce(v_invite.user_id, admin_private.invite_candidate(v_invite, null));
  return jsonb_build_object('operationId', v_invite.operation_id, 'email', v_invite.email,
    'userId', v_user_id, 'deliveryNonce', v_invite.delivery_nonce);
end;
$$;

create or replace function admin_private.bind_invite(
  p_operation_id uuid, p_user_id uuid, p_operator_bootstrap boolean
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_invite admin_private.invitations;
  v_user_id uuid;
begin
  perform admin_private.lock_employees();
  v_invite := admin_private.require_invitation(p_operation_id, p_operator_bootstrap);
  if v_invite.user_id is not null then
    if p_user_id is not null and p_user_id <> v_invite.user_id then
      raise exception 'INVITE_CONFLICT' using errcode = '40001';
    end if;
    return jsonb_build_object('operationId', p_operation_id, 'email', v_invite.email, 'userId', v_invite.user_id);
  end if;

  v_user_id := admin_private.invite_candidate(v_invite, p_user_id);
  if v_user_id is null or exists (
    select 1 from public.admin_users e where e.user_id = v_user_id or e.employee_email = v_invite.email
  ) or (p_operator_bootstrap and exists (
    select 1 from public.admin_users e where e.employee_status <> 'revoked'
  )) then
    raise exception 'INVITE_CONFLICT' using errcode = '40001';
  end if;

  insert into public.admin_users(user_id, role, is_active, employee_email, employee_status,
    employee_revision, employee_auth_after)
  values (v_user_id, v_invite.role, false, v_invite.email, 'pending', 1, v_invite.created_at);
  update admin_private.invitations set user_id = v_user_id where operation_id = p_operation_id;
  insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
  values (v_invite.actor_user_id, 'employee_invite_bound', v_user_id, v_invite.reason);
  return jsonb_build_object('operationId', p_operation_id, 'email', v_invite.email, 'userId', v_user_id);
end;
$$;

create or replace function public.admin_bind_employee_invite(p_operation_id uuid, p_user_id uuid)
returns jsonb
language sql security definer
set search_path = ''
as $$
  select admin_private.bind_invite(p_operation_id, p_user_id, false);
$$;

-- The caller has already taken the employee transaction lock and locked the target row.
create or replace function admin_private.reserve_recovery(
  p_target public.admin_users, p_expected_revision integer, p_reason text, p_actor uuid
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_user_id uuid := p_target.user_id;
  v_recovery admin_private.recoveries;
  v_now timestamptz := clock_timestamp();
begin
  if not admin_private.is_dedicated_identity(v_user_id, p_target.employee_email, true) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  -- A retry after SMTP failure reuses the authorized request without resetting newer credentials.
  if p_target.employee_status = 'recovery_pending' then
    select * into v_recovery from admin_private.recoveries r
    where r.user_id = v_user_id and r.expected_revision = p_target.employee_revision - 1
      and r.expires_at > v_now and r.consumed_at is null;
    if found then
      if (p_expected_revision <> v_recovery.expected_revision
          and p_expected_revision <> p_target.employee_revision)
          or v_recovery.actor_user_id is distinct from p_actor or v_recovery.reason <> p_reason then
        raise exception 'REVISION_CONFLICT' using errcode = '40001';
      end if;
      return jsonb_build_object('operationId', v_recovery.operation_id, 'email', p_target.employee_email,
        'userId', v_user_id);
    end if;
  end if;

  if p_target.employee_revision <> p_expected_revision
      or p_target.employee_status not in ('active', 'recovery_pending') then
    raise exception 'REVISION_CONFLICT' using errcode = '40001';
  end if;

  -- The account stays recovery_pending through delivery failures. A fresh password login
  -- and a newly enrolled TOTP grant the next session only after the mailbox recovery step.
  update auth.users set encrypted_password = null, confirmation_token = '', confirmation_sent_at = null,
    recovery_token = '', recovery_sent_at = null,
    reauthentication_token = '', reauthentication_sent_at = null, email_change = '',
    email_change_token_current = '', email_change_token_new = '', email_change_sent_at = null,
    email_change_confirm_status = 0, phone_change = '', phone_change_token = '', phone_change_sent_at = null,
    updated_at = v_now
  where id = v_user_id and lower(email) = p_target.employee_email;
  if not found then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  perform admin_private.invalidate_sessions(v_user_id, v_now);
  delete from auth.one_time_tokens where user_id = v_user_id;
  delete from auth.mfa_factors where user_id = v_user_id;

  update public.admin_users set employee_status = 'recovery_pending', employee_revision = employee_revision + 1,
    employee_factor_id = null, updated_at = v_now, employee_auth_after = v_now where user_id = v_user_id;
  insert into admin_private.recoveries(user_id, actor_user_id, expected_revision, reason, created_at, expires_at)
  values (v_user_id, p_actor, p_expected_revision, p_reason, v_now, v_now + interval '1 hour')
  returning * into v_recovery;
  insert into admin_private.audit_log(actor_user_id, action, target_user_id, reason)
  values (p_actor, case when p_actor is null then 'owner_recovery_started' else 'employee_recovery_started' end,
    v_user_id, p_reason);
  return jsonb_build_object('operationId', v_recovery.operation_id, 'email', p_target.employee_email,
    'userId', v_user_id);
end;
$$;

create or replace function public.admin_reserve_employee_recovery(p_user_id uuid, p_expected_revision integer, p_reason text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_target public.admin_users;
  v_reason text;
begin
  perform admin_private.lock_employees();
  perform admin_private.session_context('employees.manage', true);
  v_reason := admin_private.reason_input(p_reason);
  if p_user_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;
  if p_user_id = v_actor then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  select * into v_target from public.admin_users
  where user_id = p_user_id and employee_email is not null for update;
  if not found then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  perform admin_private.require_another_super_admin(v_target);
  return admin_private.reserve_recovery(v_target, p_expected_revision, v_reason, v_actor);
end;
$$;

-- Local operator recovery when another active Super Admin is unavailable.
create or replace function admin_private.reserve_owner_recovery(p_email text, p_reason text)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_email text;
  v_reason text;
  v_target public.admin_users;
begin
  if session_user <> 'postgres' or current_user <> 'postgres' then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  v_email := admin_private.email_input(p_email);
  v_reason := admin_private.reason_input(p_reason);
  perform admin_private.lock_employees();
  select * into v_target from public.admin_users e
  where e.employee_email = v_email and e.role = 'super_admin'
    and e.employee_status in ('active', 'recovery_pending') for update;
  if not found or exists (
    select 1 from public.admin_users e where e.user_id <> v_target.user_id and e.role = 'super_admin'
      and e.employee_status = 'active' and admin_private.is_dedicated_identity(e.user_id, e.employee_email, true)
  ) then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  return admin_private.reserve_recovery(v_target, v_target.employee_revision, v_reason, null);
end;
$$;

-- GoTrue updates the password, clears the delivery timestamp, and deletes every other
-- Auth session in one transaction. Check the surviving session at commit. An in-flight
-- password request authenticated before recovery cannot leave a qualifying session, and
-- unapproved password changes on active, revoked, or expired-pending employees are refused.
create or replace function admin_private.record_recovery_password()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_employee public.admin_users;
  v_now timestamptz := clock_timestamp();
begin
  select * into v_employee from public.admin_users e
  where e.user_id = new.id and e.employee_email is not null;
  if not found then
    return null;
  end if;

  if v_employee.employee_status = 'pending' then
    if not exists (
      select 1 from admin_private.invitations i
      where i.user_id = new.id and i.email = v_employee.employee_email
        and i.cancelled_at is null and i.consumed_at is null and i.expires_at > v_now
    ) or not admin_private.is_dedicated_identity(new.id, lower(new.email), true) then
      raise exception 'ACCESS_DENIED' using errcode = '42501';
    end if;
    return null;
  end if;

  if v_employee.employee_status <> 'recovery_pending' then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;

  update admin_private.recoveries r set password_changed_at = v_now
  where r.user_id = new.id and r.expected_revision = v_employee.employee_revision - 1
    and r.consumed_at is null and r.expires_at > v_now
    and (old.recovery_sent_at >= r.created_at or r.password_changed_at is not null)
    and admin_private.is_dedicated_identity(new.id, lower(new.email), true)
    and exists (
      select 1 from auth.sessions s
      join auth.mfa_amr_claims a on a.session_id = s.id and a.authentication_method in ('otp', 'recovery')
      where s.user_id = new.id and s.created_at >= r.created_at and s.oauth_client_id is null
        and (s.not_after is null or s.not_after > v_now)
        and not exists (select 1 from auth.sessions other where other.user_id = new.id and other.id <> s.id)
    );
  if not found then
    raise exception 'ACCESS_DENIED' using errcode = '42501';
  end if;
  return null;
end;
$$;

-- The seed role has TRIGGER on auth.users but GoTrue owns the table.
do $$
begin
  if not exists (
    select 1 from pg_trigger
    where tgrelid = 'auth.users'::regclass and tgname = 'myoon_record_employee_recovery_password'
  ) then
    create constraint trigger myoon_record_employee_recovery_password
      after update of encrypted_password on auth.users deferrable initially deferred
      for each row
      when (old.encrypted_password is distinct from new.encrypted_password
        and nullif(new.encrypted_password, '') is not null)
      execute function admin_private.record_recovery_password();
  end if;
end;
$$;

revoke all on all functions in schema admin_private from public, anon, authenticated, service_role;
revoke all on function
  public.admin_login_eligible(), public.admin_session_start(), public.admin_context(), public.admin_session_end(),
  public.admin_employees_list(), public.admin_employee_change(uuid, integer, text, text, text),
  public.admin_audit_log_list(), public.admin_reserve_employee_invite(text, text, text),
  public.admin_reserve_employee_recovery(uuid, integer, text),
  public.admin_prepare_employee_invite(uuid), public.admin_bind_employee_invite(uuid, uuid)
from public, anon, authenticated, service_role;
grant execute on function
  public.admin_login_eligible(), public.admin_session_start(), public.admin_context(), public.admin_session_end(),
  public.admin_employees_list(), public.admin_employee_change(uuid, integer, text, text, text),
  public.admin_audit_log_list(), public.admin_reserve_employee_invite(text, text, text),
  public.admin_reserve_employee_recovery(uuid, integer, text)
to authenticated;
grant execute on function public.admin_prepare_employee_invite(uuid), public.admin_bind_employee_invite(uuid, uuid)
to service_role;

commit;
