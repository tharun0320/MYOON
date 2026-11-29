-- PROPOSAL ONLY: owner approval required before any remote application.
-- Applied as a single migration; the migration runner supplies the
-- transaction, so there is no explicit BEGIN/COMMIT here.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- NULL is allowed; otherwise at most 120 characters and not blank or
  -- whitespace-only (spaces, tabs and newlines all count as blank).
  constraint profiles_display_name_valid check (
    display_name is null
    or (char_length(display_name) <= 120 and display_name ~ '[^[:space:]]')
  )
);

-- Owner-only access. Supabase grants anon/authenticated broad table
-- privileges by default, so remove them before granting the minimum.
alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;

create policy profiles_select_own on public.profiles
  for select to authenticated
  using ((select auth.uid()) = id);

create policy profiles_update_own on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- No insert or delete policies: rows are created only by the signup trigger
-- and removed only when the auth user is deleted (cascade).

create function public.set_profile_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Supabase also grants EXECUTE on new public functions to anon and
-- authenticated, so revoke from them explicitly as well as from PUBLIC.
revoke execute on function public.set_profile_updated_at()
  from public, anon, authenticated;

create trigger profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_profile_updated_at();

create function public.create_customer_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Metadata is client-supplied and used only as display text. Trim all
  -- leading/trailing whitespace and cap at 120 characters; anything left
  -- blank becomes NULL so signup never fails the display-name check.
  insert into public.profiles (id, display_name)
  values (
    new.id,
    nullif(
      left(
        regexp_replace(
          coalesce(new.raw_user_meta_data ->> 'display_name', ''),
          '^[[:space:]]+|[[:space:]]+$',
          '',
          'g'
        ),
        120
      ),
      ''
    )
  );
  return new;
end;
$$;

revoke execute on function public.create_customer_profile()
  from public, anon, authenticated;

create trigger customer_profile_created
  after insert on auth.users
  for each row execute function public.create_customer_profile();
