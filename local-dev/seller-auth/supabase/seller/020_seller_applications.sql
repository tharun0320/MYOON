-- LOCAL ONLY (Step 03B). Loaded as a seed by this workdir's config.toml; never a deployable
-- migration. Owner-approved decisions D1-D16 (docs/backend-learning/03A_SELLER_BUSINESS_REGISTRATION_PLAN.md).
--
-- Seller business registration (onboarding Screens 2-7): one application per seller, saved screen
-- by screen, submitted once with a versioned seller agreement. Submitting NEVER creates a store,
-- membership, approval or any selling privilege; only a future admin decision (Proposal 030) can.
-- Every change goes through SECURITY DEFINER functions keyed by the session (auth.uid()).

-- ---------------------------------------------------------------------------------------------
-- Seller agreement (D8). The local row is a clearly temporary test text, not legal terms.
-- ---------------------------------------------------------------------------------------------
create table if not exists public.seller_agreements (
  version text primary key check (version ~ '^[A-Za-z0-9._-]{1,40}$'),
  title text not null check (char_length(title) between 1 and 200),
  body text not null check (char_length(body) between 1 and 20000),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  is_current boolean not null default false,
  is_temporary boolean not null default true,
  published_at timestamptz not null default now()
);
create unique index if not exists seller_agreements_one_current on public.seller_agreements (is_current) where is_current;
alter table public.seller_agreements enable row level security;
alter table public.seller_agreements force row level security;
revoke all on table public.seller_agreements from public, anon, authenticated;
grant select on table public.seller_agreements to authenticated;
drop policy if exists seller_agreements_read on public.seller_agreements;
create policy seller_agreements_read on public.seller_agreements for select to authenticated using (true);

insert into public.seller_agreements (version, title, body, sha256, is_current, is_temporary)
select v.version, v.title, v.body, encode(extensions.digest(v.body, 'sha256'), 'hex'), true, true
from (values (
  'LOCAL-DRAFT-0',
  'TEMPORARY LOCAL TEST AGREEMENT - NOT LEGAL TERMS',
  'This is a temporary placeholder used only to test MYOON''s seller onboarding on a developer''s computer. '
  || 'It is not the MYOON seller agreement, sets no fees or obligations, and has no legal effect. '
  || 'The real agreement and fees will be provided by MYOON''s legal team before any seller can apply for real.'
)) as v(version, title, body)
where not exists (select 1 from public.seller_agreements);

-- ---------------------------------------------------------------------------------------------
-- The application (D1, D2: typed columns, mirroring packages/contracts seller-application.ts)
-- ---------------------------------------------------------------------------------------------
create table if not exists public.seller_applications (
  id uuid primary key default gen_random_uuid(),
  applicant_user_id uuid not null references public.seller_accounts(user_id) on delete cascade,
  status text not null default 'draft'
    check (status in ('draft', 'submitted', 'changes_requested', 'approved', 'rejected', 'withdrawn')),
  revision integer not null default 1 check (revision >= 1),

  -- Store profile (Screen 3)
  store_name text not null default '' check (char_length(store_name) <= 120),
  contact_name text not null default '' check (char_length(contact_name) <= 100),
  business_type text not null default ''
    check (business_type in ('', 'sole_proprietorship', 'partnership', 'llp', 'private_limited', 'other')),
  store_categories text[] not null default '{}' check (store_categories <@ array[
    'fashion_apparel', 'footwear', 'accessories', 'jewellery', 'bags_luggage', 'beauty_personal_care',
    'health_wellness', 'electronics', 'home_living', 'kitchen_dining', 'kids_baby', 'toys_games',
    'sports_fitness', 'books_stationery', 'grocery_gourmet', 'handicrafts_art']::text[]),
  -- Legacy /apply fields (kept for contract compatibility; not required by the seven screens)
  category_label text not null default '' check (char_length(category_label) <= 80),
  fashion_groups text[] not null default '{}'
    check (fashion_groups <@ array['womenswear', 'menswear', 'streetwear', 'footwear', 'luxury', 'accessories']::text[]),
  description text not null default '' check (char_length(description) <= 2000),
  trade_name text not null default '' check (char_length(trade_name) <= 200),
  registration_number text not null default ''
    check (registration_number = '' or registration_number ~ '^[A-Za-z0-9][A-Za-z0-9/-]{3,49}$'),
  logo_tone smallint check (logo_tone between 0 and 5),
  cover_tone smallint check (cover_tone between 0 and 5),

  -- Business and tax (Screen 2). GSTIN is a public business identifier; PAN lives elsewhere, encrypted.
  legal_name text not null default '' check (char_length(legal_name) <= 200),
  taxpayer_type text not null default '' check (taxpayer_type in ('', 'regular', 'composition', 'unregistered', 'sez')),
  gstin text not null default '' check (gstin = '' or checkout_private.validate_gstin(gstin)),

  -- Location (Screen 4)
  address_line1 text not null default '' check (char_length(address_line1) <= 200),
  address_line2 text not null default '' check (char_length(address_line2) <= 200),
  landmark text not null default '' check (char_length(landmark) <= 100),
  city text not null default '' check (char_length(city) <= 100),
  state_code text not null default '' check (state_code = '' or state_code in (
    '01','02','03','04','05','06','07','08','09','10','11','12','13','14','15','16','17','18','19','20',
    '21','22','23','24','26','27','29','30','31','32','33','34','35','36','37','38')),
  postal_code text not null default '' check (postal_code = '' or postal_code ~ '^[1-9][0-9]{5}$'),

  -- Verified contact details, copied from 02B data (D: reuse, never typed by the seller)
  contact_email text not null default '' check (char_length(contact_email) <= 254),
  contact_phone text not null default '' check (char_length(contact_phone) <= 30),

  -- Seller agreement accepted at submit (D8)
  agreement_version text references public.seller_agreements(version),
  agreement_sha256 text,
  agreement_accepted_at timestamptz,

  -- REVIEWER-ONLY: no applicant function writes these.
  gstin_verification text not null default 'unverified' check (gstin_verification in ('unverified', 'verified', 'rejected')),
  location_verification text not null default 'not_verified' check (location_verification in ('not_verified', 'verified')),
  enrolment_verification text not null default 'unverified' check (enrolment_verification in ('unverified', 'verified', 'rejected')),
  feedback_decision text check (feedback_decision in ('changes_requested', 'approved', 'rejected')),
  feedback_message text check (char_length(feedback_message) between 1 and 1000),
  feedback_field_issues jsonb not null default '[]'::jsonb,
  reviewer_user_id uuid references auth.users(id),
  decided_at timestamptz,
  resulting_store_id text references public.stores(id),

  withdraw_reason text check (char_length(withdraw_reason) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  submitted_at timestamptz,
  withdrawn_at timestamptz,

  check (not (taxpayer_type = 'unregistered' and gstin <> '')),
  -- Anything past draft carries the agreement it was submitted under.
  check (status in ('draft', 'withdrawn') or (submitted_at is not null and agreement_version is not null and agreement_accepted_at is not null)),
  -- D9: a seller without GST can never be approved until their GST Enrolment ID is verified.
  check (status <> 'approved' or taxpayer_type <> 'unregistered' or enrolment_verification = 'verified'),
  -- A store can only be linked by an approval.
  check (resulting_store_id is null or status = 'approved')
);
-- One live application per seller.
create unique index if not exists seller_applications_one_live
  on public.seller_applications (applicant_user_id) where status in ('draft', 'submitted', 'changes_requested');
create index if not exists seller_applications_applicant_idx on public.seller_applications (applicant_user_id, created_at desc);
create index if not exists seller_applications_gstin_idx on public.seller_applications (gstin) where gstin <> '';

alter table public.seller_applications enable row level security;
alter table public.seller_applications force row level security;
revoke all on table public.seller_applications from public, anon, authenticated;
grant select on table public.seller_applications to authenticated;
drop policy if exists seller_applications_read_own on public.seller_applications;
create policy seller_applications_read_own on public.seller_applications for select
  to authenticated using (applicant_user_id = (select auth.uid()));

-- Opening hours, the same shape as public.store_hours so approval can copy them 1:1.
create table if not exists public.seller_application_hours (
  application_id uuid not null references public.seller_applications(id) on delete cascade,
  iso_weekday smallint not null check (iso_weekday between 1 and 7),
  opens_at time not null,
  closes_at time not null,
  primary key (application_id, iso_weekday, opens_at),
  check (opens_at <> closes_at)
);
alter table public.seller_application_hours enable row level security;
alter table public.seller_application_hours force row level security;
revoke all on table public.seller_application_hours from public, anon, authenticated;
grant select on table public.seller_application_hours to authenticated;
drop policy if exists seller_application_hours_read_own on public.seller_application_hours;
create policy seller_application_hours_read_own on public.seller_application_hours for select to authenticated
  using (exists (select 1 from public.seller_applications a where a.id = application_id and a.applicant_user_id = (select auth.uid())));

-- Status history: append-only.
create table if not exists public.seller_application_events (
  id bigint generated always as identity primary key,
  application_id uuid not null references public.seller_applications(id) on delete cascade,
  from_status text,
  to_status text not null,
  actor text not null check (actor in ('applicant', 'myoon_reviewer')),
  actor_user_id uuid,
  note text check (char_length(note) <= 1000),
  created_at timestamptz not null default now()
);
alter table public.seller_application_events enable row level security;
alter table public.seller_application_events force row level security;
revoke all on table public.seller_application_events from public, anon, authenticated;
grant select on table public.seller_application_events to authenticated;
drop policy if exists seller_application_events_read_own on public.seller_application_events;
create policy seller_application_events_read_own on public.seller_application_events for select to authenticated
  using (exists (select 1 from public.seller_applications a where a.id = application_id and a.applicant_user_id = (select auth.uid())));
create or replace function seller_private.forbid_event_change() returns trigger language plpgsql set search_path = '' as $$
begin
  -- The only allowed removal is the database's own cascade when the whole application is deleted
  -- (account deletion, retention clean-up). That runs inside the foreign-key trigger (depth > 1);
  -- a direct UPDATE or DELETE (depth 1) is always refused.
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 then
    return old;
  end if;
  raise exception 'seller_application_events is append-only' using errcode = '42501';
end;
$$;
drop trigger if exists seller_application_events_append_only on public.seller_application_events;
create trigger seller_application_events_append_only before update or delete on public.seller_application_events
  for each row execute function seller_private.forbid_event_change();

-- PAN for sellers without GST (D5): one per seller, ENCRYPTED by the seller-tax-identity Edge Function
-- (AES-256-GCM, unique nonce, key versioned) plus a keyed HMAC for duplicate detection. No plaintext.
create table if not exists seller_private.applicant_tax_identity (
  user_id uuid primary key references public.seller_accounts(user_id) on delete cascade,
  revision integer not null default 1 check (revision >= 1),
  name_as_per_pan text not null check (char_length(btrim(name_as_per_pan)) between 1 and 200),
  pan_ciphertext bytea not null check (octet_length(pan_ciphertext) = 26),   -- 10 bytes + 16-byte GCM tag
  pan_nonce bytea not null check (octet_length(pan_nonce) = 12),
  pan_key_version integer not null check (pan_key_version >= 1),
  pan_hmac bytea not null check (octet_length(pan_hmac) = 32),
  pan_hmac_key_version integer not null check (pan_hmac_key_version >= 1),
  -- Step 03D: only the last FOUR characters are kept for the mask (••••••234F).
  pan_last4 text not null check (pan_last4 ~ '^[0-9]{3}[A-Z]$'),
  enrolment_id text not null default '' check (enrolment_id = '' or enrolment_id ~ '^[A-Z0-9]{1,20}$'),
  -- Step 03D: explicit non-GST eligibility declaration (provisional local wording, pending CA/legal).
  eligibility_declaration_version text check (eligibility_declaration_version ~ '^[A-Za-z0-9._-]{1,40}$'),
  eligibility_declared_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (pan_nonce),
  check ((eligibility_declaration_version is null) = (eligibility_declared_at is null))
);
alter table seller_private.applicant_tax_identity enable row level security;
alter table seller_private.applicant_tax_identity force row level security;
revoke all on table seller_private.applicant_tax_identity from public, anon, authenticated, service_role;

-- Step 03D: the PAN details AS SUBMITTED, kept per application. The working copy above may later be
-- replaced or removed (for example when the seller switches to GST), but what a submitted application
-- relied on is retained here for the reviewer, duplicate checks and approval rules.
create table if not exists seller_private.application_tax_snapshots (
  application_id uuid primary key references public.seller_applications(id) on delete cascade,
  name_as_per_pan text not null,
  pan_ciphertext bytea not null,
  pan_nonce bytea not null,
  pan_key_version integer not null,
  pan_hmac bytea not null,
  pan_hmac_key_version integer not null,
  pan_last4 text not null check (pan_last4 ~ '^[0-9]{3}[A-Z]$'),
  enrolment_id text not null default '',
  eligibility_declaration_version text,
  eligibility_declared_at timestamptz,
  captured_at timestamptz not null default now()
);
create index if not exists application_tax_snapshots_hmac_idx on seller_private.application_tax_snapshots (pan_hmac);
alter table seller_private.application_tax_snapshots enable row level security;
alter table seller_private.application_tax_snapshots force row level security;
revoke all on table seller_private.application_tax_snapshots from public, anon, authenticated, service_role;

create index if not exists seller_application_events_application_idx on public.seller_application_events (application_id);

-- Duplicate-click protection and rate limiting (one row per request id per seller).
create table if not exists seller_private.application_requests (
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  operation text not null,
  fingerprint text not null,
  response jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id, request_id)
);
create index if not exists application_requests_recent on seller_private.application_requests (user_id, created_at);
alter table seller_private.application_requests enable row level security;
alter table seller_private.application_requests force row level security;
revoke all on table seller_private.application_requests from public, anon, authenticated, service_role;

-- D11: same GSTIN or PAN on another seller's application is FLAGGED for the future reviewer, never auto-rejected.
create table if not exists seller_private.application_review_flags (
  id bigint generated always as identity primary key,
  application_id uuid not null references public.seller_applications(id) on delete cascade,
  kind text not null check (kind in ('duplicate_gstin', 'duplicate_pan')),
  other_application_id uuid references public.seller_applications(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (application_id, kind, other_application_id)
);
alter table seller_private.application_review_flags enable row level security;
alter table seller_private.application_review_flags force row level security;
revoke all on table seller_private.application_review_flags from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Helpers (no client access)
-- ---------------------------------------------------------------------------------------------

-- LOCAL TEST GUARD (remove for hosted): only synthetic identities are accepted on this machine.
-- A real PAN's 4th letter is its holder type (P, C, H, F, A, T, B, L, J, G); 'Z' never is, so
-- 'ABCZE1234F' can't be a real PAN. The same letter is the GSTIN's 6th character.
create or replace function seller_private.local_synthetic_gstin(p_gstin text) returns boolean
language sql immutable set search_path = '' as $$ select p_gstin = '' or substr(p_gstin, 6, 1) = 'Z' $$;

-- A registered seller with a proven phone session, or null.
create or replace function seller_private.current_applicant() returns uuid
language sql stable security definer set search_path = '' as $$
  select a.user_id from public.seller_accounts a
  where a.user_id = auth.uid() and a.status = 'registered' and seller_private.has_phone_session();
$$;

create or replace function seller_private.app_error(p_code text, p_issues jsonb default null) returns jsonb
language sql immutable set search_path = '' as $$
  select jsonb_strip_nulls(jsonb_build_object('result', 'error', 'code', p_code, 'issues', p_issues));
$$;

-- Serialises every change by one seller (two tabs, double clicks, parallel requests), then applies
-- duplicate-click protection and the rate limit (D13: 60 changes per 10 minutes).
create or replace function seller_private.request_begin(p_user uuid, p_request_id uuid, p_operation text, p_fingerprint text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_existing seller_private.application_requests%rowtype;
begin
  perform pg_advisory_xact_lock(hashtextextended('seller_application:' || p_user::text, 0));
  if p_request_id is null then
    return seller_private.app_error('REQUEST_ID_REQUIRED');
  end if;
  select * into v_existing from seller_private.application_requests where user_id = p_user and request_id = p_request_id;
  if found then
    if v_existing.operation = p_operation and v_existing.fingerprint = p_fingerprint then
      return v_existing.response;   -- the same request again: same answer, no second effect
    end if;
    return seller_private.app_error('IDEMPOTENCY_KEY_REUSED');
  end if;
  if (select count(*) from seller_private.application_requests r
      where r.user_id = p_user and r.created_at > now() - interval '10 minutes') >= 60 then
    return seller_private.app_error('RATE_LIMITED');
  end if;
  return null;
end;
$$;

create or replace function seller_private.request_finish(p_user uuid, p_request_id uuid, p_operation text, p_fingerprint text, p_response jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  insert into seller_private.application_requests (user_id, request_id, operation, fingerprint, response)
  values (p_user, p_request_id, p_operation, p_fingerprint, p_response);
  return p_response;
end;
$$;

-- The application in the shape of packages/contracts SellerApplicationSchema (v2).
create or replace function seller_private.application_json(p_id uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'applicationId', a.id,
    'status', a.status,
    'revision', a.revision,
    'content', jsonb_build_object(
      'storeName', a.store_name, 'categoryLabel', a.category_label, 'fashionGroups', to_jsonb(a.fashion_groups),
      'description', a.description, 'contactName', a.contact_name,
      'contactEmail', coalesce(nullif(a.contact_email, ''), acc.business_email, ''),
      'contactPhone', coalesce(nullif(a.contact_phone, ''), case when u.phone is null or u.phone = '' then '' else '+' || u.phone end),
      'addressLine1', a.address_line1, 'addressLine2', a.address_line2, 'city', a.city, 'stateCode', a.state_code,
      'postalCode', a.postal_code, 'legalName', a.legal_name, 'tradeName', a.trade_name, 'businessType', a.business_type,
      'registrationNumber', a.registration_number, 'taxpayerType', a.taxpayer_type, 'gstin', a.gstin,
      'logoTone', a.logo_tone, 'coverTone', a.cover_tone, 'declarationAccepted', a.agreement_accepted_at is not null,
      'storeCategories', to_jsonb(a.store_categories), 'landmark', a.landmark,
      'weeklyHours', coalesce((
        select jsonb_agg(jsonb_build_object('isoWeekday', h.iso_weekday, 'opensAt', to_char(h.opens_at, 'HH24:MI'),
                                            'closesAt', to_char(h.closes_at, 'HH24:MI')) order by h.iso_weekday, h.opens_at)
        from public.seller_application_hours h where h.application_id = a.id), '[]'::jsonb)
    ),
    'gstinVerification', a.gstin_verification,
    'locationVerification', a.location_verification,
    'enrolmentVerification', a.enrolment_verification,
    'contactVerified', acc.business_email_verified_at is not null and u.phone_confirmed_at is not null,
    'agreementVersion', a.agreement_version,
    'feedback', case when a.feedback_decision is null then null else jsonb_build_object(
      'decision', a.feedback_decision, 'message', a.feedback_message, 'fieldIssues', a.feedback_field_issues,
      'decidedAt', to_char(a.decided_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')) end,
    'history', coalesce((
      select jsonb_agg(jsonb_build_object('id', e.id::text, 'status', e.to_status, 'actor', e.actor, 'note', e.note,
        'at', to_char(e.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')) order by e.id)
      from public.seller_application_events e where e.application_id = a.id), '[]'::jsonb),
    'resultingStoreId', a.resulting_store_id,
    'createdAt', to_char(a.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'updatedAt', to_char(a.updated_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'submittedAt', to_char(a.submitted_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'decidedAt', to_char(a.decided_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
  )
  from public.seller_applications a
  join public.seller_accounts acc on acc.user_id = a.applicant_user_id
  join auth.users u on u.id = a.applicant_user_id
  where a.id = p_id;
$$;

-- Weekly hours check (mirrors validateWeeklyHours): valid times, open <> close, no overlaps;
-- a closing time earlier than the opening time runs past midnight.
create or replace function seller_private.hours_issues(p_hours jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  v_item jsonb;
  v_segments int4range[] := array[]::int4range[];
  v_day int; v_open int; v_close int; v_start int; v_end int;
  v_seg int4range;
  v_week constant int := 7 * 1440;
begin
  if jsonb_typeof(p_hours) <> 'array' then
    return jsonb_build_array(jsonb_build_object('field', 'weeklyHours', 'message', 'Opening hours must be a list.'));
  end if;
  if jsonb_array_length(p_hours) > 28 then
    return jsonb_build_array(jsonb_build_object('field', 'weeklyHours', 'message', 'Too many opening-hour rows.'));
  end if;
  for v_item in select * from jsonb_array_elements(p_hours) loop
    if jsonb_typeof(v_item) <> 'object' or coalesce(v_item->>'isoWeekday', '') !~ '^[1-7]$'
       or coalesce(v_item->>'opensAt', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9])?$'
       or coalesce(v_item->>'closesAt', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9])?$' then
      return jsonb_build_array(jsonb_build_object('field', 'weeklyHours', 'message', 'Enter valid 24-hour opening and closing times.'));
    end if;
    v_day := (v_item->>'isoWeekday')::int;
    v_open := extract(hour from (v_item->>'opensAt')::time)::int * 60 + extract(minute from (v_item->>'opensAt')::time)::int;
    v_close := extract(hour from (v_item->>'closesAt')::time)::int * 60 + extract(minute from (v_item->>'closesAt')::time)::int;
    if v_open = v_close then
      return jsonb_build_array(jsonb_build_object('field', 'weeklyHours', 'message', 'Opening and closing times cannot be the same.'));
    end if;
    v_start := (v_day - 1) * 1440 + v_open;
    v_end := (v_day - 1) * 1440 + (case when v_close < v_open then 1440 + v_close else v_close end);
    for v_seg in select unnest(case when v_end <= v_week then array[int4range(v_start, v_end)]
                                    else array[int4range(v_start, v_week), int4range(0, v_end - v_week)] end) loop
      if exists (select 1 from unnest(v_segments) s where s && v_seg) then
        return jsonb_build_array(jsonb_build_object('field', 'weeklyHours', 'message', 'Opening hours overlap. Check each day''s times.'));
      end if;
      v_segments := v_segments || v_seg;
    end loop;
  end loop;
  return '[]'::jsonb;
end;
$$;

-- The rules every save applies ("draft" mode: present values must be well formed).
create or replace function seller_private.content_issues(a public.seller_applications, p_hours jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_issues jsonb := '[]'::jsonb;
  v_state text;
  v_address text;
begin
  if a.gstin <> '' and not checkout_private.validate_gstin(a.gstin) then
    v_issues := v_issues || jsonb_build_object('field', 'gstin', 'message', 'Enter a valid 15-character GSTIN.');
  elsif not seller_private.local_synthetic_gstin(a.gstin) then
    v_issues := v_issues || jsonb_build_object('field', 'gstin', 'message', 'Local testing accepts only synthetic GSTINs (6th character Z).');
  end if;
  if a.taxpayer_type = 'unregistered' and a.gstin <> '' then
    v_issues := v_issues || jsonb_build_object('field', 'gstin', 'message', 'Remove the GSTIN or choose a GST-registered type.');
  end if;
  if a.postal_code <> '' and a.postal_code !~ '^[1-9][0-9]{5}$' then
    v_issues := v_issues || jsonb_build_object('field', 'postalCode', 'message', 'Enter a 6-digit PIN code.');
  end if;
  if a.registration_number <> '' and a.registration_number !~ '^[A-Za-z0-9][A-Za-z0-9/-]{3,49}$' then
    v_issues := v_issues || jsonb_build_object('field', 'registrationNumber', 'message', 'Use 4-50 letters, digits, "/" or "-".');
  end if;
  if cardinality(a.store_categories) <> (select count(distinct c) from unnest(a.store_categories) c) then
    v_issues := v_issues || jsonb_build_object('field', 'storeCategories', 'message', 'Choose each category once.');
  end if;
  if cardinality(a.fashion_groups) <> (select count(distinct g) from unnest(a.fashion_groups) g) then
    v_issues := v_issues || jsonb_build_object('field', 'fashionGroups', 'message', 'Choose each group once.');
  end if;
  -- Same string formatStoreAddress builds; public.stores.address allows 240 characters.
  v_state := (select s.name from (values ('01','Jammu and Kashmir'),('02','Himachal Pradesh'),('03','Punjab'),('04','Chandigarh'),
    ('05','Uttarakhand'),('06','Haryana'),('07','Delhi'),('08','Rajasthan'),('09','Uttar Pradesh'),('10','Bihar'),('11','Sikkim'),
    ('12','Arunachal Pradesh'),('13','Nagaland'),('14','Manipur'),('15','Mizoram'),('16','Tripura'),('17','Meghalaya'),('18','Assam'),
    ('19','West Bengal'),('20','Jharkhand'),('21','Odisha'),('22','Chhattisgarh'),('23','Madhya Pradesh'),('24','Gujarat'),
    ('26','Dadra and Nagar Haveli and Daman and Diu'),('27','Maharashtra'),('29','Karnataka'),('30','Goa'),('31','Lakshadweep'),
    ('32','Kerala'),('33','Tamil Nadu'),('34','Puducherry'),('35','Andaman and Nicobar Islands'),('36','Telangana'),
    ('37','Andhra Pradesh'),('38','Ladakh')) as s(code, name) where s.code = a.state_code);
  v_address := concat_ws(', ', nullif(btrim(a.address_line1), ''), nullif(btrim(a.address_line2), ''), nullif(btrim(a.city), ''),
    nullif(btrim(concat_ws(' ', v_state, nullif(btrim(a.postal_code), ''))), ''));
  if char_length(coalesce(v_address, '')) > 240 then
    v_issues := v_issues || jsonb_build_object('field', case when btrim(a.address_line2) <> '' then 'addressLine2' else 'addressLine1' end,
      'message', 'The full address can have at most 240 characters. Shorten the street or area.');
  end if;
  if p_hours is not null then
    v_issues := v_issues || seller_private.hours_issues(p_hours);
  end if;
  return v_issues;
end;
$$;

-- Submit rules v2 for the seven screens (mirrors applicationSubmitIssuesV2 in the contract).
create or replace function seller_private.submit_issues(a public.seller_applications) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_issues jsonb := seller_private.content_issues(a, null);
  v_registered boolean := a.taxpayer_type <> 'unregistered' and a.gstin <> '';
  v_add jsonb;
begin
  for v_add in select jsonb_build_object('field', f, 'message', m) from (values
      ('taxpayerType', a.taxpayer_type <> 'unregistered' and a.gstin = '', 'Tell us whether your business is GST-registered, and add your GSTIN if it is.'),
      ('legalName', btrim(a.legal_name) = '' and v_registered, 'Enter your legal business name.'),
      ('gstin', v_registered and a.state_code <> '' and substr(a.gstin, 1, 2) <> a.state_code, 'The GSTIN state code does not match the state of your store address.'),
      ('storeName', btrim(a.store_name) = '', 'Enter your store name.'),
      ('contactName', btrim(a.contact_name) = '', 'Enter the store owner''s full name.'),
      ('businessType', a.business_type = '', 'Choose your business type.'),
      ('storeCategories', cardinality(a.store_categories) = 0, 'Choose at least one category.'),
      ('addressLine1', btrim(a.address_line1) = '', 'Enter the building, street or premises.'),
      ('city', btrim(a.city) = '', 'Enter the city or town.'),
      ('stateCode', a.state_code = '', 'Choose the state.'),
      ('postalCode', a.postal_code = '', 'Enter the PIN code.'),
      ('weeklyHours', not exists (select 1 from public.seller_application_hours h where h.application_id = a.id), 'Add opening hours for at least one day.'),
      ('pan', a.taxpayer_type = 'unregistered' and not exists (select 1 from seller_private.applicant_tax_identity t where t.user_id = a.applicant_user_id),
        'Add your PAN details. They are required for businesses without GST.')
    ) as r(f, bad, m) where r.bad loop
    v_issues := v_issues || v_add;
  end loop;
  return v_issues;
end;
$$;

-- Copies a content JSON object onto an application row. Unknown keys and wrong types are refused;
-- keys that are absent keep their current value. Status, reviewer and store fields are not content.
create or replace function seller_private.apply_content(a public.seller_applications, p_content jsonb)
returns public.seller_applications language plpgsql stable set search_path = '' as $$
declare
  v_key text;
  v_text_keys constant text[] := array['storeName','categoryLabel','description','contactName','contactEmail','contactPhone',
    'addressLine1','addressLine2','city','stateCode','postalCode','legalName','tradeName','businessType','registrationNumber',
    'taxpayerType','gstin','landmark'];
  v_allowed constant text[] := v_text_keys || array['fashionGroups','storeCategories','weeklyHours','logoTone','coverTone','declarationAccepted'];
begin
  if jsonb_typeof(p_content) <> 'object' then raise exception 'content must be an object' using errcode = '22023'; end if;
  for v_key in select jsonb_object_keys(p_content) loop
    if not v_key = any(v_allowed) then raise exception 'unknown content key %', v_key using errcode = '22023'; end if;
    if v_key = any(v_text_keys) and jsonb_typeof(p_content->v_key) <> 'string' then raise exception '% must be text', v_key using errcode = '22023'; end if;
  end loop;
  if p_content ? 'storeName' then a.store_name := btrim(p_content->>'storeName'); end if;
  if p_content ? 'categoryLabel' then a.category_label := btrim(p_content->>'categoryLabel'); end if;
  if p_content ? 'description' then a.description := btrim(p_content->>'description'); end if;
  if p_content ? 'contactName' then a.contact_name := btrim(p_content->>'contactName'); end if;
  -- contactEmail / contactPhone are accepted for contract compatibility but IGNORED: the verified
  -- business email and login phone are used instead (they are never typed by the seller).
  if p_content ? 'addressLine1' then a.address_line1 := btrim(p_content->>'addressLine1'); end if;
  if p_content ? 'addressLine2' then a.address_line2 := btrim(p_content->>'addressLine2'); end if;
  if p_content ? 'landmark' then a.landmark := btrim(p_content->>'landmark'); end if;
  if p_content ? 'city' then a.city := btrim(p_content->>'city'); end if;
  if p_content ? 'stateCode' then a.state_code := btrim(p_content->>'stateCode'); end if;
  if p_content ? 'postalCode' then a.postal_code := btrim(p_content->>'postalCode'); end if;
  if p_content ? 'legalName' then a.legal_name := btrim(p_content->>'legalName'); end if;
  if p_content ? 'tradeName' then a.trade_name := btrim(p_content->>'tradeName'); end if;
  if p_content ? 'businessType' then a.business_type := btrim(p_content->>'businessType'); end if;
  if p_content ? 'registrationNumber' then a.registration_number := btrim(p_content->>'registrationNumber'); end if;
  if p_content ? 'taxpayerType' then a.taxpayer_type := btrim(p_content->>'taxpayerType'); end if;
  if p_content ? 'gstin' then a.gstin := upper(btrim(p_content->>'gstin')); end if;
  if p_content ? 'fashionGroups' then
    if jsonb_typeof(p_content->'fashionGroups') <> 'array' then raise exception 'fashionGroups must be a list' using errcode = '22023'; end if;
    a.fashion_groups := array(select jsonb_array_elements_text(p_content->'fashionGroups'));
  end if;
  if p_content ? 'storeCategories' then
    if jsonb_typeof(p_content->'storeCategories') <> 'array' then raise exception 'storeCategories must be a list' using errcode = '22023'; end if;
    a.store_categories := array(select jsonb_array_elements_text(p_content->'storeCategories'));
  end if;
  if p_content ? 'logoTone' then a.logo_tone := (p_content->>'logoTone')::smallint; end if;
  if p_content ? 'coverTone' then a.cover_tone := (p_content->>'coverTone')::smallint; end if;
  -- declarationAccepted is decided at submit with the agreement version, never by a save.
  return a;
end;
$$;

revoke all on function seller_private.forbid_event_change() from public, anon, authenticated;
revoke all on function seller_private.local_synthetic_gstin(text) from public, anon, authenticated;
revoke all on function seller_private.current_applicant() from public, anon, authenticated;
revoke all on function seller_private.app_error(text, jsonb) from public, anon, authenticated;
revoke all on function seller_private.request_begin(uuid, uuid, text, text) from public, anon, authenticated, service_role;
revoke all on function seller_private.request_finish(uuid, uuid, text, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function seller_private.application_json(uuid) from public, anon, authenticated, service_role;
revoke all on function seller_private.hours_issues(jsonb) from public, anon, authenticated;
revoke all on function seller_private.content_issues(public.seller_applications, jsonb) from public, anon, authenticated, service_role;
revoke all on function seller_private.submit_issues(public.seller_applications) from public, anon, authenticated, service_role;
revoke all on function seller_private.apply_content(public.seller_applications, jsonb) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Step 03D: verification rules enforced by the database itself (any code path, any caller)
-- ---------------------------------------------------------------------------------------------
create or replace function seller_private.nongst_declaration_current() returns text
language sql immutable set search_path = '' as $$ select 'LOCAL-NONGST-0' $$;

-- The Enrolment ID an application relies on: its submitted snapshot, else the seller's working copy.
create or replace function seller_private.enrolment_id_of(p_application uuid, p_user uuid) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select s.enrolment_id from seller_private.application_tax_snapshots s where s.application_id = p_application),
    (select t.enrolment_id from seller_private.applicant_tax_identity t where t.user_id = p_user),
    '');
$$;

create or replace function seller_private.application_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    -- Verified business identity changed: the old verification no longer applies.
    if (new.gstin, new.taxpayer_type, new.legal_name) is distinct from (old.gstin, old.taxpayer_type, old.legal_name) then
      new.gstin_verification := 'unverified';
    end if;
    if (new.address_line1, new.address_line2, new.landmark, new.city, new.state_code, new.postal_code)
       is distinct from (old.address_line1, old.address_line2, old.landmark, old.city, old.state_code, old.postal_code) then
      new.location_verification := 'not_verified';
    end if;
    if new.taxpayer_type is distinct from old.taxpayer_type then
      new.enrolment_verification := 'unverified';
    end if;
  end if;
  -- D9: a seller without GST needs a non-blank Enrolment ID before it can be verified or approved.
  if new.taxpayer_type = 'unregistered' and (new.enrolment_verification = 'verified' or new.status = 'approved')
     and btrim(seller_private.enrolment_id_of(new.id, new.applicant_user_id)) = '' then
    raise exception 'a seller without GST needs a GST Enrolment ID before verification or approval' using errcode = '23514';
  end if;
  -- Reviewer messages are shown to the seller: they must never contain a PAN (or a GSTIN, which embeds one).
  if coalesce(new.feedback_message, '') ~* '[a-z]{5}[0-9]{4}[a-z]' or new.feedback_field_issues::text ~* '[a-z]{5}[0-9]{4}[a-z]' then
    raise exception 'reviewer messages must not contain a PAN or GSTIN' using errcode = '23514';
  end if;
  return new;
end;
$$;
drop trigger if exists seller_applications_guard on public.seller_applications;
create trigger seller_applications_guard before insert or update on public.seller_applications
  for each row execute function seller_private.application_guard();

-- A changed, replaced or removed PAN / Enrolment ID / PAN name voids enrolment verification on the
-- seller's open applications (submitted and approved ones are locked from tax changes anyway).
create or replace function seller_private.tax_identity_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := coalesce(new.user_id, old.user_id);
begin
  if tg_op = 'UPDATE' and (new.pan_hmac, new.enrolment_id, new.name_as_per_pan) is not distinct from (old.pan_hmac, old.enrolment_id, old.name_as_per_pan) then
    return null;
  end if;
  update public.seller_applications set enrolment_verification = 'unverified'
  where applicant_user_id = v_user and status in ('draft', 'changes_requested') and enrolment_verification <> 'unverified';
  return null;
end;
$$;
drop trigger if exists applicant_tax_identity_guard on seller_private.applicant_tax_identity;
create trigger applicant_tax_identity_guard after insert or update or delete on seller_private.applicant_tax_identity
  for each row execute function seller_private.tax_identity_guard();

revoke all on function seller_private.nongst_declaration_current() from public, anon, authenticated;
revoke all on function seller_private.enrolment_id_of(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function seller_private.application_guard() from public, anon, authenticated, service_role;
revoke all on function seller_private.tax_identity_guard() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Applicant functions. All return { result: 'ok' | 'error', ... } so request records commit.
-- ---------------------------------------------------------------------------------------------

create or replace function public.seller_agreement_current() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('result', 'ok', 'agreement', (
    select jsonb_build_object('version', g.version, 'title', g.title, 'body', g.body, 'sha256', g.sha256, 'isTemporary', g.is_temporary)
    from public.seller_agreements g where g.is_current));
$$;

create or replace function public.seller_application_get() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_user uuid := seller_private.current_applicant();
  v_id uuid;
begin
  if v_user is null then return seller_private.app_error('NOT_REGISTERED'); end if;
  select a.id into v_id from public.seller_applications a where a.applicant_user_id = v_user order by a.created_at desc limit 1;
  return jsonb_build_object('result', 'ok', 'application', case when v_id is null then null else seller_private.application_json(v_id) end);
end;
$$;

create or replace function public.seller_application_save(p_application_id uuid, p_expected_revision integer, p_content jsonb, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user uuid := seller_private.current_applicant();
  v_fp text := encode(extensions.digest(coalesce(p_application_id::text, '-') || '|' || coalesce(p_expected_revision::text, '-') || '|' || coalesce(p_content::text, ''), 'sha256'), 'hex');
  v_early jsonb;
  v_app public.seller_applications%rowtype;
  v_issues jsonb;
  v_hours jsonb := p_content->'weeklyHours';
begin
  if v_user is null then return seller_private.app_error('NOT_REGISTERED'); end if;
  v_early := seller_private.request_begin(v_user, p_request_id, 'save', v_fp);
  if v_early is not null then return v_early; end if;

  if p_application_id is null then
    if exists (select 1 from public.store_staff s where s.user_id = v_user and s.is_active) then
      return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('EXISTING_SELLER'));
    end if;
    if exists (select 1 from public.seller_applications a where a.applicant_user_id = v_user and a.status = 'approved') then
      return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('ALREADY_APPROVED'));
    end if;
    if exists (select 1 from public.seller_applications a where a.applicant_user_id = v_user and a.status in ('draft', 'submitted', 'changes_requested')) then
      return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('LIVE_APPLICATION_EXISTS'));
    end if;
    v_app.id := gen_random_uuid();
  else
    select * into v_app from public.seller_applications a where a.id = p_application_id and a.applicant_user_id = v_user for update;
    if not found then return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('NOT_FOUND')); end if;
    if v_app.status = 'submitted' then return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('APPLICATION_UNDER_REVIEW')); end if;
    if v_app.status not in ('draft', 'changes_requested') then return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('APPLICATION_FINALIZED')); end if;
    if p_expected_revision is distinct from v_app.revision then
      return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('REVISION_MISMATCH'));
    end if;
  end if;

  begin
    if p_application_id is null then
      insert into public.seller_applications (id, applicant_user_id) values (v_app.id, v_user) returning * into v_app;
      v_app.revision := 0;
    end if;
    v_app := seller_private.apply_content(v_app, p_content);
    -- A seller without GST has no separate legal business name (the PAN name is used): never keep a stale one.
    if v_app.taxpayer_type = 'unregistered' then v_app.legal_name := ''; end if;
  exception when sqlstate '22023' or sqlstate '22P02' or sqlstate '22003' then
    return seller_private.request_finish(v_user, p_request_id, 'save', v_fp,
      seller_private.app_error('INVALID_CONTENT', jsonb_build_array(jsonb_build_object('field', 'content', 'message', 'Some details are not in the expected form.'))));
  end;
  v_issues := seller_private.content_issues(v_app, v_hours);
  if jsonb_array_length(v_issues) > 0 then
    if p_application_id is null then delete from public.seller_applications where id = v_app.id; end if;
    return seller_private.request_finish(v_user, p_request_id, 'save', v_fp, seller_private.app_error('INVALID_CONTENT', v_issues));
  end if;

  begin
    update public.seller_applications set
      store_name = v_app.store_name, contact_name = v_app.contact_name, business_type = v_app.business_type,
      store_categories = v_app.store_categories, category_label = v_app.category_label, fashion_groups = v_app.fashion_groups,
      description = v_app.description, trade_name = v_app.trade_name, registration_number = v_app.registration_number,
      logo_tone = v_app.logo_tone, cover_tone = v_app.cover_tone, legal_name = v_app.legal_name, taxpayer_type = v_app.taxpayer_type,
      gstin = v_app.gstin, address_line1 = v_app.address_line1, address_line2 = v_app.address_line2, landmark = v_app.landmark,
      city = v_app.city, state_code = v_app.state_code, postal_code = v_app.postal_code,
      revision = v_app.revision + 1, updated_at = now()
    where id = v_app.id;
    if v_hours is not null then
      delete from public.seller_application_hours where application_id = v_app.id;
      insert into public.seller_application_hours (application_id, iso_weekday, opens_at, closes_at)
      select v_app.id, (h->>'isoWeekday')::smallint, (h->>'opensAt')::time, (h->>'closesAt')::time from jsonb_array_elements(v_hours) h;
    end if;
    if p_application_id is null then
      insert into public.seller_application_events (application_id, from_status, to_status, actor, actor_user_id)
      values (v_app.id, null, 'draft', 'applicant', v_user);
    end if;
    -- GST-registered now: the working PAN copy is obsolete. Removed in this same transaction; anything a
    -- previous submission relied on is kept in application_tax_snapshots.
    if v_app.taxpayer_type <> 'unregistered' and v_app.gstin <> '' then
      delete from seller_private.applicant_tax_identity where user_id = v_user;
    end if;
  exception when check_violation or not_null_violation or foreign_key_violation then
    -- A database rule caught something the friendly checks missed: undo this save completely.
    if p_application_id is null then delete from public.seller_applications where id = v_app.id; end if;
    return seller_private.request_finish(v_user, p_request_id, 'save', v_fp,
      seller_private.app_error('INVALID_CONTENT', jsonb_build_array(jsonb_build_object('field', 'content', 'message', 'Some details are not valid.'))));
  end;
  return seller_private.request_finish(v_user, p_request_id, 'save', v_fp,
    jsonb_build_object('result', 'ok', 'application', seller_private.application_json(v_app.id)));
end;
$$;

create or replace function public.seller_application_submit(p_application_id uuid, p_expected_revision integer, p_agreement_version text, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user uuid := seller_private.current_applicant();
  v_fp text := encode(extensions.digest(coalesce(p_application_id::text, '-') || '|' || coalesce(p_expected_revision::text, '-') || '|' || coalesce(p_agreement_version, '-'), 'sha256'), 'hex');
  v_early jsonb;
  v_app public.seller_applications%rowtype;
  v_agreement public.seller_agreements%rowtype;
  v_issues jsonb;
  v_account public.seller_accounts%rowtype;
  v_phone text;
  v_hmac bytea;
  v_tax seller_private.applicant_tax_identity%rowtype;
begin
  if v_user is null then return seller_private.app_error('NOT_REGISTERED'); end if;
  v_early := seller_private.request_begin(v_user, p_request_id, 'submit', v_fp);
  if v_early is not null then return v_early; end if;

  select * into v_app from public.seller_applications a where a.id = p_application_id and a.applicant_user_id = v_user for update;
  if not found then return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('NOT_FOUND')); end if;
  if v_app.status = 'submitted' then return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('APPLICATION_UNDER_REVIEW')); end if;
  if v_app.status not in ('draft', 'changes_requested') then return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('APPLICATION_FINALIZED')); end if;
  if p_expected_revision is distinct from v_app.revision then return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('REVISION_MISMATCH')); end if;

  select * into v_agreement from public.seller_agreements g where g.is_current;
  if not found or p_agreement_version is distinct from v_agreement.version then
    return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('AGREEMENT_NOT_CURRENT'));
  end if;
  v_issues := seller_private.submit_issues(v_app);
  if v_app.taxpayer_type = 'unregistered' then
    select * into v_tax from seller_private.applicant_tax_identity t where t.user_id = v_user;
    if v_tax.user_id is not null and v_tax.eligibility_declaration_version is distinct from seller_private.nongst_declaration_current() then
      v_issues := v_issues || jsonb_build_object('field', 'pan', 'message', 'Confirm that your business can sell without GST registration.');
    end if;
  end if;
  if jsonb_array_length(v_issues) > 0 then
    return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('APPLICATION_INCOMPLETE', v_issues));
  end if;
  select * into v_account from public.seller_accounts where user_id = v_user;
  select '+' || u.phone into v_phone from auth.users u where u.id = v_user and u.phone_confirmed_at is not null;
  if v_account.business_email_verified_at is null or v_phone is null then
    return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp, seller_private.app_error('CONTACT_NOT_VERIFIED'));
  end if;

  update public.seller_applications set
    status = 'submitted', revision = revision + 1, updated_at = now(), submitted_at = now(),
    contact_email = v_account.business_email, contact_phone = v_phone,
    agreement_version = v_agreement.version, agreement_sha256 = v_agreement.sha256, agreement_accepted_at = now()
  where id = v_app.id;
  insert into public.seller_application_events (application_id, from_status, to_status, actor, actor_user_id, note)
  values (v_app.id, v_app.status, 'submitted', 'applicant', v_user, 'Agreement ' || v_agreement.version);

  -- Step 03D: keep exactly what this submission relied on; remove an obsolete working PAN for GST sellers.
  if v_app.taxpayer_type = 'unregistered' then
    insert into seller_private.application_tax_snapshots (application_id, name_as_per_pan, pan_ciphertext, pan_nonce, pan_key_version,
      pan_hmac, pan_hmac_key_version, pan_last4, enrolment_id, eligibility_declaration_version, eligibility_declared_at, captured_at)
    values (v_app.id, v_tax.name_as_per_pan, v_tax.pan_ciphertext, v_tax.pan_nonce, v_tax.pan_key_version, v_tax.pan_hmac,
      v_tax.pan_hmac_key_version, v_tax.pan_last4, v_tax.enrolment_id, v_tax.eligibility_declaration_version, v_tax.eligibility_declared_at, now())
    on conflict (application_id) do update set
      name_as_per_pan = excluded.name_as_per_pan, pan_ciphertext = excluded.pan_ciphertext, pan_nonce = excluded.pan_nonce,
      pan_key_version = excluded.pan_key_version, pan_hmac = excluded.pan_hmac, pan_hmac_key_version = excluded.pan_hmac_key_version,
      pan_last4 = excluded.pan_last4, enrolment_id = excluded.enrolment_id,
      eligibility_declaration_version = excluded.eligibility_declaration_version,
      eligibility_declared_at = excluded.eligibility_declared_at, captured_at = excluded.captured_at;
  else
    delete from seller_private.applicant_tax_identity where user_id = v_user;
  end if;

  -- D11: flag (never block) another seller's application with the same GSTIN or PAN. Step 03D: flags are
  -- recalculated on every (re)submission, so a corrected GSTIN or PAN does not keep an old flag.
  delete from seller_private.application_review_flags where application_id = v_app.id;
  insert into seller_private.application_review_flags (application_id, kind, other_application_id)
  select v_app.id, 'duplicate_gstin', o.id from public.seller_applications o
  where v_app.gstin <> '' and o.gstin = v_app.gstin and o.applicant_user_id <> v_user and o.status <> 'withdrawn'
  on conflict do nothing;
  v_hmac := v_tax.pan_hmac;
  if v_app.taxpayer_type = 'unregistered' and v_hmac is not null then
    -- shortcut: matches only PANs protected with the same HMAC key version; multi-version matching is a
    -- tracked requirement before key rotation or real admin decisions (03C item 7).
    insert into seller_private.application_review_flags (application_id, kind, other_application_id)
    select v_app.id, 'duplicate_pan', s.application_id
    from seller_private.application_tax_snapshots s
    join public.seller_applications o on o.id = s.application_id
    -- A snapshot kept only as history (the application later switched to GST) is not compared.
    where s.pan_hmac = v_hmac and o.applicant_user_id <> v_user and o.status <> 'withdrawn' and o.taxpayer_type = 'unregistered'
    on conflict do nothing;
  end if;

  return seller_private.request_finish(v_user, p_request_id, 'submit', v_fp,
    jsonb_build_object('result', 'ok', 'application', seller_private.application_json(v_app.id)));
end;
$$;

create or replace function public.seller_application_withdraw(p_application_id uuid, p_expected_revision integer, p_reason text, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user uuid := seller_private.current_applicant();
  v_fp text := encode(extensions.digest(coalesce(p_application_id::text, '-') || '|' || coalesce(p_expected_revision::text, '-') || '|' || coalesce(p_reason, '-'), 'sha256'), 'hex');
  v_early jsonb;
  v_app public.seller_applications%rowtype;
begin
  if v_user is null then return seller_private.app_error('NOT_REGISTERED'); end if;
  v_early := seller_private.request_begin(v_user, p_request_id, 'withdraw', v_fp);
  if v_early is not null then return v_early; end if;
  select * into v_app from public.seller_applications a where a.id = p_application_id and a.applicant_user_id = v_user for update;
  if not found then return seller_private.request_finish(v_user, p_request_id, 'withdraw', v_fp, seller_private.app_error('NOT_FOUND')); end if;
  if v_app.status not in ('draft', 'submitted', 'changes_requested') then return seller_private.request_finish(v_user, p_request_id, 'withdraw', v_fp, seller_private.app_error('APPLICATION_FINALIZED')); end if;
  if p_expected_revision is distinct from v_app.revision then return seller_private.request_finish(v_user, p_request_id, 'withdraw', v_fp, seller_private.app_error('REVISION_MISMATCH')); end if;
  if char_length(coalesce(p_reason, '')) > 500 then return seller_private.request_finish(v_user, p_request_id, 'withdraw', v_fp, seller_private.app_error('INVALID_CONTENT')); end if;
  update public.seller_applications set status = 'withdrawn', revision = revision + 1, updated_at = now(), withdrawn_at = now(),
    withdraw_reason = nullif(btrim(coalesce(p_reason, '')), '') where id = v_app.id;
  insert into public.seller_application_events (application_id, from_status, to_status, actor, actor_user_id, note)
  values (v_app.id, v_app.status, 'withdrawn', 'applicant', v_user, nullif(btrim(coalesce(p_reason, '')), ''));
  return seller_private.request_finish(v_user, p_request_id, 'withdraw', v_fp,
    jsonb_build_object('result', 'ok', 'application', seller_private.application_json(v_app.id)));
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- PAN (tax identity). Masked reads only; writes only through the seller-tax-identity Edge Function.
-- ---------------------------------------------------------------------------------------------
create or replace function seller_private.tax_identity_json(p_user uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('nameAsPerPan', t.name_as_per_pan, 'maskedPan', '••••••' || t.pan_last4,
                            'enrolmentId', t.enrolment_id, 'revision', t.revision,
                            'eligibilityDeclarationVersion', t.eligibility_declaration_version)
  from seller_private.applicant_tax_identity t where t.user_id = p_user;
$$;
revoke all on function seller_private.tax_identity_json(uuid) from public, anon, authenticated, service_role;

-- Tax identity may change only while the seller has no application under review or decided.
create or replace function seller_private.tax_identity_locked(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.seller_applications a where a.applicant_user_id = p_user and a.status in ('submitted', 'approved'));
$$;
revoke all on function seller_private.tax_identity_locked(uuid) from public, anon, authenticated, service_role;

create or replace function public.seller_tax_identity_get() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_user uuid := seller_private.current_applicant();
begin
  if v_user is null then return seller_private.app_error('NOT_REGISTERED'); end if;
  return jsonb_build_object('result', 'ok', 'taxIdentity', seller_private.tax_identity_json(v_user));
end;
$$;

-- SERVICE ROLE ONLY: called by the Edge Function after it verified the caller's phone session and
-- encrypted the PAN. Null PAN fields keep the PAN already stored. Same ownership, lock, revision,
-- idempotency and rate rules as every application change.
create or replace function public.seller_tax_identity_put(
  p_user uuid, p_expected_revision integer, p_request_id uuid, p_name_as_per_pan text,
  p_pan_ciphertext bytea, p_pan_nonce bytea, p_pan_key_version integer, p_pan_hmac bytea, p_pan_hmac_key_version integer,
  p_pan_last4 text, p_enrolment_id text, p_eligibility_declaration_version text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_fp text := encode(extensions.digest(coalesce(p_expected_revision::text, '-') || '|' || coalesce(p_name_as_per_pan, '') || '|'
    || coalesce(encode(p_pan_hmac, 'hex'), 'keep') || '|' || coalesce(p_enrolment_id, '') || '|' || coalesce(p_eligibility_declaration_version, '-'), 'sha256'), 'hex');
  v_early jsonb;
  v_current seller_private.applicant_tax_identity%rowtype;
  v_new_pan boolean := p_pan_ciphertext is not null;
begin
  if not exists (select 1 from public.seller_accounts a where a.user_id = p_user and a.status = 'registered')
     or not seller_private.phone_only_identity(p_user) then
    return seller_private.app_error('NOT_REGISTERED');
  end if;
  v_early := seller_private.request_begin(p_user, p_request_id, 'tax_identity_put', v_fp);
  if v_early is not null then return v_early; end if;
  if seller_private.tax_identity_locked(p_user) then
    return seller_private.request_finish(p_user, p_request_id, 'tax_identity_put', v_fp, seller_private.app_error('APPLICATION_UNDER_REVIEW'));
  end if;
  select * into v_current from seller_private.applicant_tax_identity where user_id = p_user for update;
  if coalesce(v_current.revision, 0) is distinct from coalesce(p_expected_revision, 0) then
    return seller_private.request_finish(p_user, p_request_id, 'tax_identity_put', v_fp, seller_private.app_error('REVISION_MISMATCH'));
  end if;
  if not v_new_pan and v_current.user_id is null then
    return seller_private.request_finish(p_user, p_request_id, 'tax_identity_put', v_fp, seller_private.app_error('PAN_REQUIRED'));
  end if;
  if char_length(btrim(coalesce(p_name_as_per_pan, ''))) not between 1 and 200
     or coalesce(p_enrolment_id, '') !~ '^([A-Z0-9]{1,20})?$'
     or (v_new_pan and (p_pan_nonce is null or p_pan_hmac is null or p_pan_key_version is null or p_pan_hmac_key_version is null
                        or coalesce(p_pan_last4, '') !~ '^[0-9]{3}[A-Z]$'))
     or (p_eligibility_declaration_version is not null and p_eligibility_declaration_version <> seller_private.nongst_declaration_current()) then
    return seller_private.request_finish(p_user, p_request_id, 'tax_identity_put', v_fp, seller_private.app_error('INVALID_CONTENT'));
  end if;

  begin
    if v_current.user_id is null then
      insert into seller_private.applicant_tax_identity (user_id, name_as_per_pan, pan_ciphertext, pan_nonce, pan_key_version, pan_hmac,
        pan_hmac_key_version, pan_last4, enrolment_id, eligibility_declaration_version, eligibility_declared_at)
      values (p_user, btrim(p_name_as_per_pan), p_pan_ciphertext, p_pan_nonce, p_pan_key_version, p_pan_hmac, p_pan_hmac_key_version,
        p_pan_last4, coalesce(p_enrolment_id, ''), p_eligibility_declaration_version,
        case when p_eligibility_declaration_version is null then null else now() end);
    else
      update seller_private.applicant_tax_identity set
        name_as_per_pan = btrim(p_name_as_per_pan),
        pan_ciphertext = coalesce(p_pan_ciphertext, pan_ciphertext), pan_nonce = coalesce(p_pan_nonce, pan_nonce),
        pan_key_version = coalesce(p_pan_key_version, pan_key_version), pan_hmac = coalesce(p_pan_hmac, pan_hmac),
        pan_hmac_key_version = coalesce(p_pan_hmac_key_version, pan_hmac_key_version), pan_last4 = coalesce(p_pan_last4, pan_last4),
        enrolment_id = coalesce(p_enrolment_id, ''),
        eligibility_declaration_version = p_eligibility_declaration_version,
        eligibility_declared_at = case when p_eligibility_declaration_version is null then null
                                       when eligibility_declaration_version is not distinct from p_eligibility_declaration_version then eligibility_declared_at
                                       else now() end,
        revision = revision + 1, updated_at = now()
      where user_id = p_user;
    end if;
  exception when check_violation or unique_violation then
    return seller_private.request_finish(p_user, p_request_id, 'tax_identity_put', v_fp, seller_private.app_error('INVALID_CONTENT'));
  end;
  return seller_private.request_finish(p_user, p_request_id, 'tax_identity_put', v_fp,
    jsonb_build_object('result', 'ok', 'taxIdentity', seller_private.tax_identity_json(p_user)));
end;
$$;

create or replace function public.seller_tax_identity_clear(p_expected_revision integer, p_request_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user uuid := seller_private.current_applicant();
  v_fp text := coalesce(p_expected_revision::text, '-');
  v_early jsonb;
  v_current seller_private.applicant_tax_identity%rowtype;
begin
  if v_user is null then return seller_private.app_error('NOT_REGISTERED'); end if;
  v_early := seller_private.request_begin(v_user, p_request_id, 'tax_identity_clear', v_fp);
  if v_early is not null then return v_early; end if;
  if seller_private.tax_identity_locked(v_user) then
    return seller_private.request_finish(v_user, p_request_id, 'tax_identity_clear', v_fp, seller_private.app_error('APPLICATION_UNDER_REVIEW'));
  end if;
  select * into v_current from seller_private.applicant_tax_identity where user_id = v_user for update;
  if found and v_current.revision is distinct from p_expected_revision then
    return seller_private.request_finish(v_user, p_request_id, 'tax_identity_clear', v_fp, seller_private.app_error('REVISION_MISMATCH'));
  end if;
  delete from seller_private.applicant_tax_identity where user_id = v_user;
  return seller_private.request_finish(v_user, p_request_id, 'tax_identity_clear', v_fp, jsonb_build_object('result', 'ok', 'taxIdentity', null));
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- seller_context(): `application` now comes from the table (shape unchanged).
-- ---------------------------------------------------------------------------------------------
create or replace function public.seller_context()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if not seller_private.has_phone_session() then
    return jsonb_build_object('userId', v_user, 'memberships', '[]'::jsonb, 'application', null, 'account', null);
  end if;
  return jsonb_build_object(
    'userId', v_user,
    'memberships', coalesce((
      select jsonb_agg(jsonb_build_object('storeId', s.id, 'storeName', s.name, 'storeStatus', s.status, 'role', ss.role,
        'isActive', ss.is_active, 'joinedAt', to_char(ss.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')) order by s.name, s.id)
      from public.store_staff ss join public.stores s on s.id = ss.store_id
      where ss.user_id = v_user and ss.is_active), '[]'::jsonb),
    'application', (
      select jsonb_build_object('status', a.status,
        'proposedStoreName', coalesce(nullif(btrim(a.store_name), ''), nullif(btrim(a.legal_name), ''), 'Store name not added yet'),
        'updatedAt', to_char(a.updated_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
      from public.seller_applications a where a.applicant_user_id = v_user order by a.created_at desc limit 1),
    'account', (select jsonb_build_object('status', a.status) from public.seller_accounts a where a.user_id = v_user)
  );
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------------------------
revoke all on function public.seller_agreement_current() from public, anon;
revoke all on function public.seller_application_get() from public, anon;
revoke all on function public.seller_application_save(uuid, integer, jsonb, uuid) from public, anon;
revoke all on function public.seller_application_submit(uuid, integer, text, uuid) from public, anon;
revoke all on function public.seller_application_withdraw(uuid, integer, text, uuid) from public, anon;
revoke all on function public.seller_tax_identity_get() from public, anon;
revoke all on function public.seller_tax_identity_clear(integer, uuid) from public, anon;
revoke all on function public.seller_tax_identity_put(uuid, integer, uuid, text, bytea, bytea, integer, bytea, integer, text, text, text) from public, anon, authenticated;
revoke execute on function public.seller_context() from public, anon;
grant execute on function public.seller_agreement_current() to authenticated;
grant execute on function public.seller_application_get() to authenticated;
grant execute on function public.seller_application_save(uuid, integer, jsonb, uuid) to authenticated;
grant execute on function public.seller_application_submit(uuid, integer, text, uuid) to authenticated;
grant execute on function public.seller_application_withdraw(uuid, integer, text, uuid) to authenticated;
grant execute on function public.seller_tax_identity_get() to authenticated;
grant execute on function public.seller_tax_identity_clear(integer, uuid) to authenticated;
grant execute on function public.seller_tax_identity_put(uuid, integer, uuid, text, bytea, bytea, integer, bytea, integer, text, text, text) to service_role;
grant execute on function public.seller_context() to authenticated;
