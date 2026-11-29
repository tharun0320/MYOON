-- PROPOSAL ONLY. Apply atomically after owner approval; no hosted execution here.
-- Depends on existing profiles/auth foundation; 007 is not a dependency.
-- No delivery eligibility, quote, payment, order, or guest-upload behavior.
create schema address_private;
revoke all on schema address_private from public,anon,authenticated;
grant usage on schema address_private to authenticated;

create table public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  recipient_name text not null check (char_length(btrim(recipient_name)) between 1 and 100 and recipient_name !~ '[[:cntrl:]]'),
  contact_mobile text not null check (contact_mobile ~ '^[6-9][0-9]{9}$'),
  line1 text not null check (char_length(btrim(line1)) between 1 and 200 and line1 !~ '[[:cntrl:]]'),
  line2 text check (line2 is null or (char_length(btrim(line2)) between 1 and 200 and line2 !~ '[[:cntrl:]]')),
  city text not null check (char_length(btrim(city)) between 1 and 100 and city !~ '[[:cntrl:]]'),
  state text not null check (char_length(btrim(state)) between 1 and 100 and state !~ '[[:cntrl:]]'),
  postal_code text not null check (postal_code ~ '^[1-9][0-9]{5}$'),
  label text check (label in ('home','work','other')),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index customer_addresses_owner_idx on public.customer_addresses(user_id,created_at,id);
create unique index customer_addresses_one_default on public.customer_addresses(user_id) where is_default;
alter table public.customer_addresses enable row level security;
revoke all on public.customer_addresses from public,anon,authenticated;
grant select on public.customer_addresses to authenticated;
create policy customer_addresses_read_own on public.customer_addresses for select
  to authenticated using ((select auth.uid())=user_id);

-- Private definers are necessary: clients have SELECT only. All identity comes
-- from auth.uid(), never from payload. Every operation takes the same row lock,
-- including empty-book snapshots, so concurrent first saves/defaults serialize.
create function address_private.lock_owner() returns uuid
language plpgsql security definer set search_path='' as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Sign in to access addresses' using errcode='42501'; end if;
  perform 1 from public.profiles where id=v_user for update;
  if not found then raise exception 'Customer profile is unavailable' using errcode='42501'; end if;
  return v_user;
end $$;

create function address_private.snapshot(p_user uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('addresses',coalesce(jsonb_agg(jsonb_build_object(
    'id',id,'recipient_name',recipient_name,'contact_mobile',contact_mobile,
    'line1',line1,'line2',line2,'city',city,'state',state,'postal_code',postal_code,
    'label',label,'is_default',is_default) order by created_at,id),'[]'::jsonb),
    'default_id',(select id from public.customer_addresses where user_id=p_user and is_default))
  from public.customer_addresses where user_id=p_user;
$$;

create function address_private.list_owned() returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_user uuid := address_private.lock_owner();
begin return address_private.snapshot(v_user); end $$;

create function address_private.save_owned(p_address jsonb,p_address_id uuid,p_create boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_user uuid := address_private.lock_owner(); v_id uuid := p_address_id;
  v_old public.customer_addresses%rowtype; v_default boolean; v_payload jsonb;
begin
  if p_create is null or jsonb_typeof(p_address) is distinct from 'object' then
    raise exception 'Invalid address data' using errcode='22023';
  end if;
  if exists(select 1 from jsonb_object_keys(p_address) k where k not in
      ('recipient_name','contact_mobile','line1','line2','city','state','postal_code','label','is_default'))
    or exists(select 1 from jsonb_each(p_address) e where
      (e.key not in ('is_default','line2','label') and jsonb_typeof(e.value)<>'string') or
      (e.key in ('line2','label') and jsonb_typeof(e.value) not in ('string','null')) or
      (e.key='is_default' and jsonb_typeof(e.value)<>'boolean') or
      (jsonb_typeof(e.value)='string' and ((e.value#>>'{}') ~ '[[:cntrl:]]' or
        char_length(e.value#>>'{}')>case when e.key in ('line1','line2') then 200
          when e.key in ('recipient_name','city','state') then 100
          when e.key='contact_mobile' then 10 when e.key='postal_code' then 6 else 5 end))) then
    raise exception 'Invalid address fields' using errcode='22023';
  end if;
  if p_create and v_id is null then v_id := gen_random_uuid(); end if;
  if v_id is null then raise exception 'Address is unavailable' using errcode='22023'; end if;
  select * into v_old from public.customer_addresses where id=v_id;
  if found and v_old.user_id<>v_user then raise exception 'Address is unavailable' using errcode='22023'; end if;
  if not found and not p_create then raise exception 'Address is unavailable' using errcode='22023'; end if;
  v_payload := jsonb_build_object('recipient_name',btrim(p_address->>'recipient_name'),
    'contact_mobile',btrim(p_address->>'contact_mobile'),'line1',btrim(p_address->>'line1'),
    'line2',nullif(btrim(p_address->>'line2'),''),'city',btrim(p_address->>'city'),
    'state',btrim(p_address->>'state'),'postal_code',btrim(p_address->>'postal_code'),
    'label',p_address->>'label');
  -- Replayed creates never overwrite subsequent edits. UUID is a stable create
  -- identity, not an authorization token. No persistent payload journal/PII copy.
  if v_old.id is not null and p_create then
    if (to_jsonb(v_old)-array['id','user_id','is_default','created_at','updated_at'])<>v_payload then
      raise exception 'Address changed; reload before saving' using errcode='22023';
    end if;
    return address_private.snapshot(v_user);
  end if;
  v_default := coalesce((p_address->>'is_default')::boolean,false)
    or coalesce(v_old.is_default,false)
    or not exists(select 1 from public.customer_addresses where user_id=v_user);
  if v_default then update public.customer_addresses set is_default=false,updated_at=clock_timestamp()
    where user_id=v_user and is_default and id<>v_id; end if;
  begin
    insert into public.customer_addresses(id,user_id,recipient_name,contact_mobile,line1,line2,city,state,postal_code,label,is_default)
    values(v_id,v_user,v_payload->>'recipient_name',v_payload->>'contact_mobile',v_payload->>'line1',v_payload->>'line2',
      v_payload->>'city',v_payload->>'state',v_payload->>'postal_code',v_payload->>'label',v_default)
    on conflict(id) do update set recipient_name=excluded.recipient_name,contact_mobile=excluded.contact_mobile,
      line1=excluded.line1,line2=excluded.line2,city=excluded.city,state=excluded.state,
      postal_code=excluded.postal_code,label=excluded.label,is_default=excluded.is_default,updated_at=clock_timestamp()
      where public.customer_addresses.user_id=v_user and not p_create;
    -- Another owner's simultaneous create may win this globally unique UUID
    -- after the earlier lookup. Never update that row via ON CONFLICT.
    if not found then raise exception 'Address is unavailable' using errcode='22023'; end if;
  exception when check_violation or not_null_violation then
    raise exception 'Invalid address fields' using errcode='22023';
  end;
  return address_private.snapshot(v_user);
end $$;

create function address_private.change_owned(p_address_id uuid,p_delete boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_user uuid := address_private.lock_owner(); v_default boolean;
begin
  select is_default into v_default from public.customer_addresses where id=p_address_id and user_id=v_user;
  if not found then
    -- Delete is idempotent and reveals no existence/ownership information.
    if p_delete then return address_private.snapshot(v_user); end if;
    raise exception 'Address is unavailable' using errcode='22023';
  end if;
  if p_delete then
    delete from public.customer_addresses where id=p_address_id and user_id=v_user;
    if v_default then update public.customer_addresses set is_default=true,updated_at=clock_timestamp()
      where id=(select id from public.customer_addresses where user_id=v_user order by created_at,id limit 1); end if;
  else
    update public.customer_addresses set is_default=false,updated_at=clock_timestamp() where user_id=v_user and is_default;
    update public.customer_addresses set is_default=true,updated_at=clock_timestamp() where id=p_address_id and user_id=v_user;
  end if;
  return address_private.snapshot(v_user);
end $$;

create function public.address_list() returns jsonb language sql security invoker set search_path=''
as $$select address_private.list_owned()$$;
-- Expected identity is only a fail-closed assertion for clients switching
-- accounts while an HTTP request acquires its token. It never chooses owner.
create function public.address_save(p_address jsonb,p_address_id uuid default null,p_create boolean default false,
  p_expected_user_id uuid default null)
returns jsonb language plpgsql security invoker set search_path='' as $$
begin
  if p_expected_user_id is not null and p_expected_user_id is distinct from auth.uid() then
    raise exception 'Address account changed; reload before saving' using errcode='42501';
  end if;
  return address_private.save_owned(p_address,p_address_id,p_create);
end $$;
create function public.address_delete(p_address_id uuid) returns jsonb language sql security invoker set search_path=''
as $$select address_private.change_owned(p_address_id,true)$$;
create function public.address_set_default(p_address_id uuid) returns jsonb language sql security invoker set search_path=''
as $$select address_private.change_owned(p_address_id,false)$$;
revoke all on all functions in schema address_private from public,anon,authenticated;
grant execute on function address_private.list_owned(),address_private.save_owned(jsonb,uuid,boolean),
  address_private.change_owned(uuid,boolean) to authenticated;
revoke all on function public.address_list(),public.address_save(jsonb,uuid,boolean,uuid),
  public.address_delete(uuid),public.address_set_default(uuid) from public,anon,authenticated;
grant execute on function public.address_list(),public.address_save(jsonb,uuid,boolean,uuid),
  public.address_delete(uuid),public.address_set_default(uuid) to authenticated;
