-- LOCAL ONLY (Step 01B). Not a migration and not deployable: loaded as a seed by this workdir's
-- config.toml. Approved for local seller sign-in testing only; it does not finalise ADR-005.
--
-- public.store_staff is Proposal 011 (customer_app/supabase/proposals/011_orders_foundation.sql
-- lines 45-56) unchanged. public.seller_context() is Proposal 025, shaped exactly like
-- SellerContextSchema in packages/contracts/src/domain/roles.ts.

create table if not exists public.store_staff (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  store_id text not null references public.stores(id) on delete cascade,
  role text not null check (role in ('owner', 'manager', 'staff')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, store_id)
);
create index if not exists store_staff_user_idx on public.store_staff(user_id) where is_active;
create index if not exists store_staff_store_idx on public.store_staff(store_id) where is_active;

alter table public.store_staff enable row level security;
alter table public.store_staff force row level security;

-- Supabase grants anon/authenticated every table privilege by default. Take them all back, then
-- give signed-in users read access only. With no insert/update/delete policy and no write grant,
-- nobody can add a membership or change a role from the API.
revoke all on table public.store_staff from public, anon, authenticated;
grant select on table public.store_staff to authenticated;

-- Proposal 011's read-own policy, without the admin branch (no admin model exists locally).
drop policy if exists store_staff_read_own on public.store_staff;
create policy store_staff_read_own on public.store_staff for select
  to authenticated using (user_id = (select auth.uid()));

-- Who is signed in, and which stores they work at. Identity comes only from the JWT (auth.uid());
-- the function takes no arguments, so a caller cannot ask about anyone else.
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
    -- seller_applications (Proposal 025) is not built; the contract allows null.
    'application', null
  );
end;
$$;

revoke execute on function public.seller_context() from public, anon;
grant execute on function public.seller_context() to authenticated;
