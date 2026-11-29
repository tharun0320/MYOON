-- LOCAL ONLY (Step 02B). Loaded as a seed by this workdir's config.toml; never a deployable
-- migration. Approved owner decisions D1-D9 (docs/backend-learning/02A_SELLER_ACCOUNT_CREATION_PLAN.md).
--
-- Seller account creation: a phone-verified Auth user gets ONE seller_accounts row, proves a
-- business email (a contact field, never an Auth login), then becomes 'registered'.
-- Registration never creates a store, membership, application or any privilege.

create schema if not exists seller_private;
revoke all on schema seller_private from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Phone-session assurance
-- ---------------------------------------------------------------------------------------------
-- Supabase records how a session was authenticated in the JWT `amr` claim, but phone OTP and email
-- OTP both appear as method 'otp'. An 'otp' session is therefore only proved to be a *phone*
-- session when the user has no other way to receive an OTP: a confirmed phone, no email and no
-- identity other than 'phone'. Users with an email or social identity fail closed (documented
-- limitation; correction proposed in the 02B doc).
create or replace function seller_private.phone_only_identity(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
      select 1 from auth.users u
      where u.id = p_user
        and u.phone_confirmed_at is not null
        and u.email is null
        and u.deleted_at is null
        and not u.is_anonymous
    )
    and not exists (select 1 from auth.identities i where i.user_id = p_user and i.provider <> 'phone');
$$;

create or replace function seller_private.has_phone_session()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and coalesce(auth.jwt() -> 'amr', '[]'::jsonb) @> '[{"method": "otp"}]'::jsonb
    and seller_private.phone_only_identity(auth.uid());
$$;

-- ---------------------------------------------------------------------------------------------
-- Seller account (one per Auth user)
-- ---------------------------------------------------------------------------------------------
create table if not exists public.seller_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null default 'email_pending' check (status in ('email_pending', 'registered')),
  business_email text check (business_email = lower(btrim(business_email)) and char_length(business_email) <= 254),
  business_email_verified_at timestamptz,
  registered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (business_email_verified_at is null or business_email is not null),
  check (status <> 'registered' or (business_email_verified_at is not null and registered_at is not null))
);

alter table public.seller_accounts enable row level security;
alter table public.seller_accounts force row level security;
-- Status and verification timestamps are written only by the SECURITY DEFINER functions below.
revoke all on table public.seller_accounts from public, anon, authenticated;
grant select on table public.seller_accounts to authenticated;
drop policy if exists seller_accounts_read_own on public.seller_accounts;
create policy seller_accounts_read_own on public.seller_accounts for select
  to authenticated using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------------------------
-- Business-email challenges (no client access at all)
-- ---------------------------------------------------------------------------------------------
create table if not exists seller_private.business_email_challenges (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  email text not null,
  key_version integer not null,
  -- HMAC-SHA-256(Vault key, purpose | challenge id | user id | email | code). No plaintext code.
  code_mac bytea not null,
  expires_at timestamptz not null,
  attempts smallint not null default 0 check (attempts between 0 and 5),
  consumed_at timestamptz,
  superseded_at timestamptz,
  delivery_failed_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists business_email_challenges_user_idx on seller_private.business_email_challenges (user_id, created_at desc);
alter table seller_private.business_email_challenges enable row level security;
alter table seller_private.business_email_challenges force row level security;
revoke all on table seller_private.business_email_challenges from public, anon, authenticated, service_role;

-- HMAC key: 32 random bytes generated inside the database at seed time, held in Supabase Vault
-- (encrypted at rest). It is in no file, no browser, no Edge Function. Rotation: add
-- seller_email_code_hmac_v2, bump email_code_current_key_version(), drop v1 after 10 minutes.
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'seller_email_code_hmac_v1',
  'Step 02B LOCAL: HMAC key for business-email verification codes')
where not exists (select 1 from vault.secrets where name = 'seller_email_code_hmac_v1');

create or replace function seller_private.email_code_current_key_version()
returns integer language sql immutable set search_path = '' as $$ select 1 $$;

create or replace function seller_private.email_code_mac(p_key_version integer, p_challenge uuid, p_user uuid, p_email text, p_code text)
returns bytea
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_key bytea;
begin
  select decode(s.decrypted_secret, 'hex') into v_key
  from vault.decrypted_secrets s where s.name = 'seller_email_code_hmac_v' || p_key_version::text;
  if v_key is null then
    raise exception 'business email code key % is missing', p_key_version using errcode = '55000';
  end if;
  return extensions.hmac(
    convert_to(concat_ws(chr(31), 'myoon-business-email-v1', p_challenge::text, p_user::text, p_email, p_code), 'UTF8'),
    v_key, 'sha256');
end;
$$;

-- Uniform 6-digit code from a CSPRNG (rejection sampling: no modulo bias).
create or replace function seller_private.random_six_digit_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_n bigint;
begin
  loop
    v_n := ('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint;
    exit when v_n < 4294000000;  -- largest multiple of 1,000,000 below 2^32
  end loop;
  return lpad((v_n % 1000000)::text, 6, '0');
end;
$$;

revoke all on function seller_private.phone_only_identity(uuid) from public, anon, authenticated;
revoke all on function seller_private.has_phone_session() from public, anon, authenticated;
revoke all on function seller_private.email_code_current_key_version() from public, anon, authenticated;
revoke all on function seller_private.email_code_mac(integer, uuid, uuid, text, text) from public, anon, authenticated, service_role;
revoke all on function seller_private.random_six_digit_code() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- RPCs. Every one reads identity from the session (auth.uid()), except the two service-role-only
-- functions the Edge Function calls after it has verified the caller with the Auth server.
-- Business outcomes are returned as JSON, never raised, so attempt counters always commit.
-- ---------------------------------------------------------------------------------------------

-- Starts (or resumes) registration for the phone-verified caller. Idempotent.
create or replace function public.seller_registration_start()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_account public.seller_accounts%rowtype;
  v_pending text;
begin
  if not seller_private.has_phone_session() then
    return jsonb_build_object('result', 'phone_session_required');
  end if;
  if exists (select 1 from public.store_staff ss where ss.user_id = v_user and ss.is_active) then
    return jsonb_build_object('result', 'existing_seller');
  end if;
  insert into public.seller_accounts (user_id) values (v_user) on conflict (user_id) do nothing;
  select * into v_account from public.seller_accounts where user_id = v_user;
  select c.email into v_pending from seller_private.business_email_challenges c
  where c.user_id = v_user and c.consumed_at is null and c.superseded_at is null and c.expires_at > now()
  order by c.created_at desc limit 1;
  return jsonb_build_object(
    'result', 'ok',
    'status', v_account.status,
    'email', coalesce(v_account.business_email, v_pending),
    'emailVerified', v_account.business_email_verified_at is not null
  );
end;
$$;

-- SERVICE ROLE ONLY (called by the seller-email-code Edge Function).
create or replace function public.seller_business_email_challenge_create(p_user uuid, p_email text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_account public.seller_accounts%rowtype;
  v_last timestamptz;
  v_hour integer;
  v_id uuid := gen_random_uuid();       -- challenge identity first; the MAC binds it
  v_version integer := seller_private.email_code_current_key_version();
  v_code text;
begin
  if char_length(v_email) > 254 or v_email !~ '^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+$' then
    return jsonb_build_object('result', 'invalid_email');
  end if;
  -- One lock per user serialises concurrent requests, so limits cannot be raced.
  select * into v_account from public.seller_accounts where user_id = p_user for update;
  if not found or v_account.status <> 'email_pending' then
    return jsonb_build_object('result', 'not_pending');
  end if;
  if not seller_private.phone_only_identity(p_user) then
    return jsonb_build_object('result', 'phone_identity_required');
  end if;

  select max(c.created_at) into v_last from seller_private.business_email_challenges c
  where c.user_id = p_user and c.delivery_failed_at is null;
  if v_last is not null and v_last > now() - interval '60 seconds' then
    return jsonb_build_object('result', 'too_soon',
      'retryAfterSeconds', greatest(1, ceil(60 - extract(epoch from now() - v_last)))::integer);
  end if;
  select count(*) into v_hour from seller_private.business_email_challenges c
  where c.user_id = p_user and c.created_at > now() - interval '1 hour';
  if v_hour >= 5 then
    return jsonb_build_object('result', 'hourly_limit');
  end if;

  -- A different address voids any earlier proof; older open codes stop working.
  if v_account.business_email is distinct from v_email then
    update public.seller_accounts
      set business_email = null, business_email_verified_at = null, updated_at = now()
      where user_id = p_user;
  end if;
  update seller_private.business_email_challenges
    set superseded_at = now()
    where user_id = p_user and consumed_at is null and superseded_at is null;

  v_code := seller_private.random_six_digit_code();
  insert into seller_private.business_email_challenges (id, user_id, email, key_version, code_mac, expires_at)
  values (v_id, p_user, v_email, v_version, seller_private.email_code_mac(v_version, v_id, p_user, v_email, v_code), now() + interval '10 minutes');

  -- The plaintext code leaves the database exactly once, to the Edge Function, for the email.
  return jsonb_build_object('result', 'created', 'challengeId', v_id, 'code', v_code, 'email', v_email,
    'expiresInSeconds', 600, 'resendAfterSeconds', 60);
end;
$$;

-- SERVICE ROLE ONLY: the email could not be delivered, so nobody may ever use this code.
create or replace function public.seller_business_email_challenge_delivery_failed(p_challenge uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  update seller_private.business_email_challenges
    set delivery_failed_at = now(), superseded_at = coalesce(superseded_at, now())
    where id = p_challenge and consumed_at is null;
$$;

create or replace function public.seller_business_email_verify(p_challenge uuid, p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_challenge seller_private.business_email_challenges%rowtype;
  v_expected bytea;
  v_given bytea;
begin
  if not seller_private.has_phone_session() then
    return jsonb_build_object('result', 'phone_session_required');
  end if;
  -- Same lock order as challenge creation (account row, then challenge row).
  perform 1 from public.seller_accounts where user_id = v_user and status = 'email_pending' for update;
  if not found then
    return jsonb_build_object('result', 'not_pending');
  end if;
  -- Another user's challenge id is indistinguishable from one that does not exist.
  select * into v_challenge from seller_private.business_email_challenges
  where id = p_challenge and user_id = v_user for update;
  if not found or v_challenge.consumed_at is not null or v_challenge.superseded_at is not null then
    return jsonb_build_object('result', 'invalid');
  end if;
  if v_challenge.expires_at <= now() then
    return jsonb_build_object('result', 'expired');
  end if;
  if v_challenge.attempts >= 5 then
    return jsonb_build_object('result', 'locked');
  end if;

  if coalesce(p_code, '') ~ '^[0-9]{6}$' then
    v_expected := v_challenge.code_mac;
    v_given := seller_private.email_code_mac(v_challenge.key_version, v_challenge.id, v_user, v_challenge.email, p_code);
    -- Compare digests of the MACs so the comparison does not leak where they differ.
    if extensions.digest(v_given, 'sha256') = extensions.digest(v_expected, 'sha256') then
      update seller_private.business_email_challenges set consumed_at = now() where id = v_challenge.id;
      update public.seller_accounts
        set business_email = v_challenge.email, business_email_verified_at = now(), updated_at = now()
        where user_id = v_user;
      return jsonb_build_object('result', 'verified', 'email', v_challenge.email);
    end if;
  end if;

  -- Wrong code: the counter is committed with the function's normal return (no exception).
  update seller_private.business_email_challenges set attempts = attempts + 1 where id = v_challenge.id;
  return jsonb_build_object('result', case when v_challenge.attempts + 1 >= 5 then 'locked' else 'incorrect' end,
    'attemptsRemaining', greatest(0, 4 - v_challenge.attempts));
end;
$$;

-- Finishes registration. Touches seller_accounts ONLY: no store, membership or application.
create or replace function public.seller_registration_complete(p_email text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_account public.seller_accounts%rowtype;
begin
  if not seller_private.has_phone_session() then
    return jsonb_build_object('result', 'phone_session_required');
  end if;
  select * into v_account from public.seller_accounts where user_id = v_user for update;
  if not found then
    return jsonb_build_object('result', 'not_started');
  end if;
  if v_account.status = 'registered' then
    return jsonb_build_object('result', 'registered');
  end if;
  if v_account.business_email_verified_at is null
     or v_account.business_email is distinct from lower(btrim(coalesce(p_email, ''))) then
    return jsonb_build_object('result', 'email_not_verified');
  end if;
  update public.seller_accounts
    set status = 'registered', registered_at = now(), updated_at = now()
    where user_id = v_user;
  return jsonb_build_object('result', 'registered');
end;
$$;

revoke all on function public.seller_registration_start() from public, anon;
revoke all on function public.seller_business_email_verify(uuid, text) from public, anon;
revoke all on function public.seller_registration_complete(text) from public, anon;
grant execute on function public.seller_registration_start() to authenticated;
grant execute on function public.seller_business_email_verify(uuid, text) to authenticated;
grant execute on function public.seller_registration_complete(text) to authenticated;
revoke all on function public.seller_business_email_challenge_create(uuid, text) from public, anon, authenticated;
revoke all on function public.seller_business_email_challenge_delivery_failed(uuid) from public, anon, authenticated;
grant execute on function public.seller_business_email_challenge_create(uuid, text) to service_role;
grant execute on function public.seller_business_email_challenge_delivery_failed(uuid) to service_role;

-- ---------------------------------------------------------------------------------------------
-- seller_context(): adds `account` (D4) and fails closed for non-phone sessions.
-- ---------------------------------------------------------------------------------------------
create or replace function public.seller_context()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  -- Not a proven phone session (e.g. password, email OTP, OAuth): no seller access at all.
  if not seller_private.has_phone_session() then
    return jsonb_build_object('userId', v_user, 'memberships', '[]'::jsonb, 'application', null, 'account', null);
  end if;

  return jsonb_build_object(
    'userId', v_user,
    'memberships', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'storeId', s.id,
          'storeName', s.name,
          'storeStatus', s.status,
          'role', ss.role,
          'isActive', ss.is_active,
          'joinedAt', to_char(ss.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
        )
        order by s.name, s.id
      )
      from public.store_staff ss
      join public.stores s on s.id = ss.store_id
      where ss.user_id = v_user
        and ss.is_active
    ), '[]'::jsonb),
    'application', null,
    'account', (select jsonb_build_object('status', a.status) from public.seller_accounts a where a.user_id = v_user)
  );
end;
$$;

revoke execute on function public.seller_context() from public, anon;
grant execute on function public.seller_context() to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Synthetic data: ...108 is an existing phone customer (like ...104) who will register as a seller.
-- ...107 has NO Auth user: registration must create exactly one.
-- ---------------------------------------------------------------------------------------------
insert into auth.users (
  instance_id, id, aud, role, phone, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at, is_sso_user, is_anonymous,
  confirmation_token, recovery_token, email_change_token_new, email_change, phone_change,
  phone_change_token, email_change_token_current, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', '0b000000-0000-4000-8000-000000000108', 'authenticated', 'authenticated',
  '919000000108', now(), '{"provider":"phone","providers":["phone"]}'::jsonb, '{"display_name":"Local test customer to seller"}'::jsonb,
  now(), now(), false, false, '', '', '', '', '', '', '', ''
where not exists (select 1 from auth.users where id = '0b000000-0000-4000-8000-000000000108');

insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select '0b000000-0000-4000-8000-000000000108', '0b000000-0000-4000-8000-000000000108'::uuid,
  '{"sub":"0b000000-0000-4000-8000-000000000108","phone":"919000000108","phone_verified":true}'::jsonb, 'phone', now(), now(), now()
where not exists (select 1 from auth.identities where user_id = '0b000000-0000-4000-8000-000000000108');
