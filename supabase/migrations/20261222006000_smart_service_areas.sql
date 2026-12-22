-- Smart service areas (Sherwin, 2026-12-22): "smart way for serviceable areas
-- of rider/merchant and all services".
-- * Each area says which services it serves (food, pasalubong, express) and,
--   optionally, its hours (Manila time; closing past midnight is allowed).
-- * Each store has a delivery limit by ROAD distance (default 7 km). The road
--   distance is the OSRM distance on the fee quote, never straight-line.
-- * Riders go online with their location (heartbeat). The job pool shows only
--   jobs whose pick-up is near the rider.
-- * When no rider is online in the pick-up's area, new orders pause with a
--   clear message (admin can turn this off).

-- ------------------------------------------------------------ area rules
alter table core.service_areas
  add column services core.service_kind[] not null default '{food,pasalubong,express}',
  add column opens_at time,
  add column closes_at time,
  add constraint service_areas_services_check check (cardinality(services) between 1 and 3),
  add constraint service_areas_hours_check check ((opens_at is null) = (closes_at is null) and (opens_at is null or opens_at <> closes_at));

-- ------------------------------------------------------------ store limit
alter table food.stores
  add column delivery_limit_m int not null default 7000
    constraint stores_delivery_limit_check check (delivery_limit_m between 1000 and 20000);
-- The owner sets it in Store settings (row access stays under the existing owner policy).
grant update (delivery_limit_m) on food.stores to authenticated;

-- ------------------------------------------------------------ settings
create table core.dispatch_settings (
  id boolean primary key default true check (id),
  pause_without_riders boolean not null default true,
  rider_job_radius_m int not null default 5000 check (rider_job_radius_m between 1000 and 30000),
  rider_fresh_minutes smallint not null default 10 check (rider_fresh_minutes between 2 and 60),
  updated_at timestamptz not null default now()
);
insert into core.dispatch_settings default values;
alter table core.dispatch_settings enable row level security;
create policy dispatch_settings_read on core.dispatch_settings for select to authenticated using (true);
grant select on core.dispatch_settings to authenticated;
grant all on core.dispatch_settings to service_role;

create or replace function core.admin_save_dispatch_settings(
  p_pause_without_riders boolean,
  p_rider_job_radius_m int
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  if p_pause_without_riders is null or p_rider_job_radius_m is null
     or p_rider_job_radius_m not between 1000 and 30000 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  update core.dispatch_settings set
    pause_without_riders = p_pause_without_riders,
    rider_job_radius_m = p_rider_job_radius_m,
    updated_at = now();
  perform core.audit('dispatch.settings', 'dispatch_settings', 'singleton',
    jsonb_build_object('pause_without_riders', p_pause_without_riders, 'rider_job_radius_m', p_rider_job_radius_m));
end;
$$;

revoke all on function core.admin_save_dispatch_settings(boolean, int) from public, anon;
grant execute on function core.admin_save_dispatch_settings(boolean, int) to authenticated;

-- Services and hours of one area (staff level 2+, audited).
create or replace function core.admin_set_service_area_rules(
  p_id smallint,
  p_services core.service_kind[],
  p_opens_at time,
  p_closes_at time
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  if p_services is null or cardinality(p_services) not between 1 and 3
     or (select count(distinct s) from unnest(p_services) s) <> cardinality(p_services)
     or (p_opens_at is null) <> (p_closes_at is null)
     or (p_opens_at is not null and p_opens_at = p_closes_at) then
    raise exception 'bad_rules' using errcode = '22023';
  end if;
  update core.service_areas
  set services = p_services, opens_at = p_opens_at, closes_at = p_closes_at
  where id = p_id;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  perform core.audit('service_area.rules', 'service_area', p_id::text,
    jsonb_build_object('services', p_services, 'opens_at', p_opens_at, 'closes_at', p_closes_at));
end;
$$;

revoke all on function core.admin_set_service_area_rules(smallint, core.service_kind[], time, time) from public, anon;
grant execute on function core.admin_set_service_area_rules(smallint, core.service_kind[], time, time) to authenticated;

-- Admin list gets the new columns (replaces the ENH-002 version).
drop function core.admin_service_areas();
create function core.admin_service_areas()
returns table (
  id smallint, name text, is_active boolean, geojson jsonb, area_km2 numeric,
  services core.service_kind[], opens_at time, closes_at time, riders_online int
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  return query
    select a.id, a.name, a.is_active,
      extensions.st_asgeojson(a.area::extensions.geometry, 6)::jsonb,
      round((extensions.st_area(a.area) / 1e6)::numeric, 1),
      a.services, a.opens_at, a.closes_at,
      core.riders_online_in(a.id)
    from core.service_areas a
    order by a.id;
end;
$$;

-- ------------------------------------------------------------ rider presence
create table food.rider_presence (
  rider_id uuid primary key references auth.users (id) on delete cascade,
  position extensions.geography(point, 4326) not null,
  online boolean not null default true,
  seen_at timestamptz not null default now()
);
create index rider_presence_position_idx on food.rider_presence using gist (position) where online;
-- No direct access: only through the functions below.
alter table food.rider_presence enable row level security;
grant all on food.rider_presence to service_role;

-- Online riders seen recently inside an area.
create or replace function core.riders_online_in(p_area_id smallint)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int
  from food.rider_presence r
  join core.service_areas a on a.id = p_area_id
  join core.profiles p on p.id = r.rider_id and p.role = 'delivery_rider' and p.status = 'active'
  where r.online
    and r.seen_at > now() - make_interval(mins => (select rider_fresh_minutes from core.dispatch_settings))
    and extensions.st_covers(a.area, r.position)
$$;

revoke all on function core.riders_online_in(smallint) from public, anon, authenticated;
grant execute on function core.riders_online_in(smallint) to service_role;

-- Heartbeat from the rider app while the rider is online (about every 60 s).
create or replace function food.rider_heartbeat(p_lat double precision, p_lng double precision)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if not exists (select 1 from core.profiles where id = uid and role = 'delivery_rider' and status = 'active') then
    raise exception 'not_rider' using errcode = '42501';
  end if;
  if p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  insert into food.rider_presence as r (rider_id, position, online, seen_at)
  values (uid, extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography, true, now())
  on conflict (rider_id) do update set position = excluded.position, online = true, seen_at = now();
end;
$$;

revoke all on function food.rider_heartbeat(double precision, double precision) from public, anon;
grant execute on function food.rider_heartbeat(double precision, double precision) to authenticated;

create or replace function food.rider_go_offline()
returns void
language sql
security definer
set search_path = ''
as $$
  update food.rider_presence set online = false where rider_id = (select auth.uid());
$$;

revoke all on function food.rider_go_offline() from public, anon;
grant execute on function food.rider_go_offline() to authenticated;

-- Is the caller online right now (fresh heartbeat)?
create or replace function food.rider_is_online()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select r.online and r.seen_at > now() - make_interval(mins => (select rider_fresh_minutes from core.dispatch_settings))
    from food.rider_presence r where r.rider_id = (select auth.uid())
  ), false)
$$;

revoke all on function food.rider_is_online() from public, anon;
grant execute on function food.rider_is_online() to authenticated;

-- ------------------------------------------------------------ area status
-- One answer for the apps and the server: can this service run here now?
-- code: ok | outside_service_area | service_not_offered | area_closed | no_riders
create or replace function core.area_open_now(p_opens time, p_closes time)
returns boolean
language sql
stable
set search_path = ''
as $$
  select case
    when p_opens is null then true
    when p_opens < p_closes then (now() at time zone 'Asia/Manila')::time >= p_opens
                              and (now() at time zone 'Asia/Manila')::time < p_closes
    else (now() at time zone 'Asia/Manila')::time >= p_opens
      or (now() at time zone 'Asia/Manila')::time < p_closes
  end
$$;

create or replace function core.service_status(
  p_service core.service_kind,
  p_lat double precision,
  p_lng double precision
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  a core.service_areas;
  riders int;
  pause boolean;
begin
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    return jsonb_build_object('code', 'outside_service_area');
  end if;
  select * into a from core.service_areas sa
  where sa.is_active
    and extensions.st_covers(sa.area, extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography)
  order by (p_service = any (sa.services)) desc, sa.id
  limit 1;
  if not found then
    return jsonb_build_object('code', 'outside_service_area');
  end if;
  if not (p_service = any (a.services)) then
    return jsonb_build_object('code', 'service_not_offered', 'area', a.name);
  end if;
  if not core.area_open_now(a.opens_at, a.closes_at) then
    return jsonb_build_object('code', 'area_closed', 'area', a.name,
      'opens_at', to_char(a.opens_at, 'HH24:MI'), 'closes_at', to_char(a.closes_at, 'HH24:MI'));
  end if;
  riders := core.riders_online_in(a.id);
  select pause_without_riders into pause from core.dispatch_settings;
  if pause and riders = 0 then
    return jsonb_build_object('code', 'no_riders', 'area', a.name, 'riders_online', 0);
  end if;
  return jsonb_build_object('code', 'ok', 'area', a.name, 'riders_online', riders);
end;
$$;

revoke all on function core.service_status(core.service_kind, double precision, double precision) from public;
grant execute on function core.service_status(core.service_kind, double precision, double precision) to anon, authenticated, service_role;

-- ------------------------------------------------------------ fee quotes
-- Adds the service and hours rules for both points (riders are checked
-- when the order is placed, so people can still see the fee).
create or replace function core.create_fee_quote(
  p_user_id uuid,
  p_service core.service_kind,
  p_size core.parcel_size,
  p_pickup_lat double precision,
  p_pickup_lng double precision,
  p_dropoff_lat double precision,
  p_dropoff_lng double precision,
  p_distance_m int,
  p_duration_s int,
  p_polyline6 text,
  p_h3_r9_cells text[]
)
returns core.fee_quotes
language plpgsql
set search_path = ''
as $$
declare
  pickup extensions.geography := extensions.st_setsrid(extensions.st_makepoint(p_pickup_lng, p_pickup_lat), 4326)::extensions.geography;
  dropoff extensions.geography := extensions.st_setsrid(extensions.st_makepoint(p_dropoff_lng, p_dropoff_lat), 4326)::extensions.geography;
  fee record;
  q core.fee_quotes;
  st jsonb;
begin
  if core.service_area_at(p_pickup_lat, p_pickup_lng) is null then
    raise exception 'pickup_outside_service_area' using errcode = '22023';
  end if;
  if core.service_area_at(p_dropoff_lat, p_dropoff_lng) is null then
    raise exception 'dropoff_outside_service_area' using errcode = '22023';
  end if;
  foreach st in array array[
    core.service_status(p_service, p_pickup_lat, p_pickup_lng),
    core.service_status(p_service, p_dropoff_lat, p_dropoff_lng)
  ] loop
    if st ->> 'code' in ('service_not_offered', 'area_closed', 'outside_service_area') then
      raise exception '%', st ->> 'code' using errcode = '22023';
    end if;
  end loop;

  select * into fee from core.compute_fee(p_service, p_distance_m, p_size);

  insert into core.fee_quotes (
    user_id, service, parcel_size, pickup, dropoff, distance_m, duration_s,
    fee_centavos, rider_pay_centavos, fare_version, polyline6, h3_r9_cells
  ) values (
    p_user_id, p_service, p_size, pickup, dropoff, p_distance_m, p_duration_s,
    fee.fee_centavos, fee.rider_pay_centavos, fee.fare_version, p_polyline6, p_h3_r9_cells
  ) returning * into q;
  return q;
end;
$$;

-- ------------------------------------------------------------ order guard
-- Runs inside food.place_order (same transaction). Raising here rolls back
-- the whole order, including its idempotency record.
create or replace function food.orders_dispatch_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  q core.fee_quotes;
  limit_m int;
  st jsonb;
begin
  select * into q from core.fee_quotes where id = new.quote_id;
  if new.store_id is not null then
    select delivery_limit_m into limit_m from food.stores where id = new.store_id;
    -- Road distance from the quote (OSRM), never straight-line.
    if q.distance_m > limit_m then
      raise exception 'beyond_store_limit' using errcode = '22023';
    end if;
  end if;
  st := core.service_status(q.service,
    extensions.st_y(q.pickup::extensions.geometry), extensions.st_x(q.pickup::extensions.geometry));
  if st ->> 'code' = 'no_riders' then
    raise exception 'no_riders_online' using errcode = '22023';
  elsif st ->> 'code' <> 'ok' then
    raise exception '%', st ->> 'code' using errcode = '22023';
  end if;
  return new;
end;
$$;

create trigger orders_dispatch_guard
before insert on food.orders
for each row execute function food.orders_dispatch_guard();

-- ------------------------------------------------------------ rider pool
-- Only online riders see jobs, and only jobs whose pick-up is near them.
create or replace function food.rider_pool()
returns table (
  order_id uuid, code text, service core.service_kind, status food.order_status,
  pickup_text text, pickup_lat double precision, pickup_lng double precision,
  dropoff_lat double precision, dropoff_lng double precision,
  distance_m int, rider_pay_centavos int, cash_due_centavos int, placed_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select o.id, o.code, o.service, o.status, o.pickup_text,
    extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
    extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
    q.distance_m, o.rider_pay_centavos, o.cash_due_centavos, o.placed_at
  from food.orders o
  join core.fee_quotes q on q.id = o.quote_id
  join food.rider_presence r on r.rider_id = (select auth.uid())
  cross join core.dispatch_settings ds
  where o.rider_id is null
    and ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
      or (o.flow = 'express' and o.status = 'placed'))
    and r.online
    and r.seen_at > now() - make_interval(mins => ds.rider_fresh_minutes)
    -- Pre-filter only (who sees the job); fees and pay use the road route.
    and extensions.st_dwithin(o.pickup, r.position, ds.rider_job_radius_m)
    and exists (
      select 1 from core.profiles p
      where p.id = (select auth.uid()) and p.role = 'delivery_rider' and p.status = 'active'
    )
  order by extensions.st_distance(o.pickup, r.position), o.placed_at
  limit 50;
$$;
