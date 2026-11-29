-- PROPOSED ONLY. Owner approval required before any hosted application.
-- Correct date-exception/overnight composition in the existing Home helper.
-- No table, policy, grants, seed or get_home signature changes.
create or replace function public.store_open_state(
  p_store_id text,
  p_at timestamptz default now()
)
returns text
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_tz text;
  v_local timestamp;
  v_date date;
  v_time time;
  v_dow smallint;
  v_exc public.store_hour_exceptions%rowtype;
  v_previous public.store_hour_exceptions%rowtype;
  v_previous_has_exception boolean;
begin
  select time_zone into v_tz from public.stores where id = p_store_id;
  if v_tz is null then return 'unknown'; end if;
  v_local := p_at at time zone v_tz;
  v_date := v_local::date;
  v_time := v_local::time;
  v_dow := extract(isodow from v_local)::smallint;

  -- Today's explicit exception overrides the whole date. An overnight
  -- exception starts this evening; its tail belongs to tomorrow, not today.
  select * into v_exc from public.store_hour_exceptions
    where store_id = p_store_id and local_date = v_date;
  if found then
    if v_exc.is_closed then return 'closed'; end if;
    return case when v_time >= v_exc.opens_at and
      (v_exc.closes_at <= v_exc.opens_at or v_time < v_exc.closes_at)
      then 'open' else 'closed' end;
  end if;

  -- Yesterday's exception replaces yesterday's weekly schedule, including
  -- any overnight tail. A closed/shortened exception cannot leak weekly hours.
  select * into v_previous from public.store_hour_exceptions
    where store_id = p_store_id and local_date = v_date - 1;
  v_previous_has_exception := found;
  if v_previous_has_exception and not v_previous.is_closed
    and v_previous.closes_at <= v_previous.opens_at
    and v_time < v_previous.closes_at then
    return 'open';
  end if;

  if not exists (select 1 from public.store_hours where store_id = p_store_id)
  then return 'unknown'; end if;

  if exists (
    select 1 from public.store_hours h
    where h.store_id = p_store_id and (
      (h.iso_weekday = v_dow and v_time >= h.opens_at and
        (h.closes_at <= h.opens_at or v_time < h.closes_at))
      or (not v_previous_has_exception
        and h.iso_weekday = (case when v_dow = 1 then 7 else v_dow - 1 end)
        and h.closes_at <= h.opens_at and v_time < h.closes_at)
    )
  ) then return 'open'; end if;
  return 'closed';
end;
$$;
