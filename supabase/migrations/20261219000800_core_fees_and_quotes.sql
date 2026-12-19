-- Phase 1 task 6: fee quotes. The SERVER decides every fee (Maps and routing §4).
-- Fee = cheapest road route (D22) from OSRM profile moto-cheapest.

create type core.service_kind as enum ('food', 'pasalubong', 'express');
create type core.parcel_size as enum ('small', 'medium', 'large');

-- Versioned fare rules. Edit by adding a new version; old quotes keep theirs.
-- Values below are the prototype numbers and need Sherwin's final check.
create table core.fare_configs (
  service core.service_kind not null,
  version int not null check (version > 0),
  base_fee_centavos int not null check (base_fee_centavos >= 0),
  base_distance_m int not null check (base_distance_m >= 0),
  per_km_centavos int not null check (per_km_centavos >= 0),
  -- Express only: add-on per parcel size.
  size_addon_centavos jsonb not null default '{"small":0,"medium":0,"large":0}'::jsonb,
  -- Rider's share of the delivery fee, in basis points (10000 = 100%).
  rider_share_bp int not null default 8000 check (rider_share_bp between 0 and 10000),
  max_distance_m int not null default 30000,
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (service, version)
);

create unique index fare_configs_one_active_idx on core.fare_configs (service) where is_active;

insert into core.fare_configs
  (service, version, base_fee_centavos, base_distance_m, per_km_centavos, size_addon_centavos, is_active)
values
  ('food',       1, 4900, 2000, 1200, '{"small":0,"medium":0,"large":0}', true),
  ('pasalubong', 1, 4900, 2000, 1200, '{"small":0,"medium":0,"large":0}', true),
  ('express',    1, 4900, 2000, 1200, '{"small":0,"medium":2000,"large":5000}', true);

alter table core.fare_configs enable row level security;
create policy fare_configs_read on core.fare_configs for select to anon, authenticated using (is_active);
grant select on core.fare_configs to anon, authenticated;
grant all on core.fare_configs to service_role;

-- Where we deliver. Pilot polygon: Oriental Mindoro (rough outline, refine later).
create table core.service_areas (
  id smallint generated always as identity primary key,
  name text not null unique,
  area extensions.geography(multipolygon, 4326) not null,
  is_active boolean not null default true
);

create index service_areas_area_idx on core.service_areas using gist (area);

insert into core.service_areas (name, area) values (
  'Oriental Mindoro',
  extensions.st_geogfromtext(
    'SRID=4326;MULTIPOLYGON(((121.02 13.56, 121.30 13.56, 121.62 13.10, 121.58 12.60, 121.35 12.22, 121.05 12.20, 120.95 12.60, 121.00 13.10, 120.85 13.50, 121.02 13.56)))'
  )
);

alter table core.service_areas enable row level security;
create policy service_areas_read on core.service_areas for select to anon, authenticated using (is_active);
grant select on core.service_areas to anon, authenticated;
grant all on core.service_areas to service_role;

-- Pure fee rule: base fee covers base distance; each extra km (rounded up to
-- 0.1 km) costs per_km; total rounded UP to the whole peso.
create or replace function core.compute_fee(
  p_service core.service_kind,
  p_distance_m int,
  p_size core.parcel_size default 'small',
  out fee_centavos int,
  out fare_version int,
  out rider_pay_centavos int
)
language plpgsql
stable
set search_path = ''
as $$
declare
  c core.fare_configs%rowtype;
  extra_tenths int;
  raw int;
begin
  select * into c from core.fare_configs where service = p_service and is_active;
  if not found then
    raise exception 'no active fare for %', p_service using errcode = 'P0002';
  end if;
  if p_distance_m < 0 or p_distance_m > c.max_distance_m then
    raise exception 'distance_out_of_range' using errcode = '22023';
  end if;

  extra_tenths := ceil(greatest(p_distance_m - c.base_distance_m, 0) / 100.0)::int;
  raw := c.base_fee_centavos + (extra_tenths * c.per_km_centavos + 9) / 10;
  fee_centavos := ceil(raw / 100.0)::int * 100
    + coalesce((c.size_addon_centavos ->> p_size::text)::int, 0);
  fare_version := c.version;
  rider_pay_centavos := (fee_centavos * c.rider_share_bp) / 10000;
end;
$$;

grant execute on function core.compute_fee(core.service_kind, int, core.parcel_size) to authenticated, service_role;

-- Route cache: key = pickup H3 r10 + drop-off H3 r10 + profile. 24 h.
create table core.route_cache (
  cache_key text primary key,
  distance_m int not null,
  duration_s int not null,
  polyline6 text not null,
  created_at timestamptz not null default now()
);

alter table core.route_cache enable row level security;
grant all on core.route_cache to service_role;

select cron.schedule(
  'purge-route-cache',
  '41 * * * *',
  $$delete from core.route_cache where created_at < now() - interval '24 hours'$$
);

-- Quotes. An order must use a quote id; the server ignores any app fee.
create table core.fee_quotes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  service core.service_kind not null,
  parcel_size core.parcel_size not null default 'small',
  pickup extensions.geography(point, 4326) not null,
  dropoff extensions.geography(point, 4326) not null,
  distance_m int not null,
  duration_s int not null,
  fee_centavos int not null,
  rider_pay_centavos int not null,
  fare_version int not null,
  polyline6 text not null,
  h3_r9_cells text[] not null default '{}',
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '10 minutes'
);

create index fee_quotes_user_created_idx on core.fee_quotes (user_id, created_at desc);

alter table core.fee_quotes enable row level security;
create policy fee_quotes_owner_read on core.fee_quotes
  for select to authenticated using (user_id = (select auth.uid()));
grant select on core.fee_quotes to authenticated;
grant all on core.fee_quotes to service_role;

select cron.schedule(
  'purge-fee-quotes',
  '7 4 * * *',
  $$delete from core.fee_quotes where expires_at < now() - interval '7 days'$$
);

-- Called by the quote-create Edge Function (service role) after OSRM.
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
begin
  if not exists (
    select 1 from core.service_areas a
    where a.is_active and extensions.st_covers(a.area, pickup) and extensions.st_covers(a.area, dropoff)
  ) then
    raise exception 'outside_service_area' using errcode = '22023';
  end if;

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

revoke all on function core.create_fee_quote(uuid, core.service_kind, core.parcel_size, double precision, double precision, double precision, double precision, int, int, text, text[]) from public, anon, authenticated;
grant execute on function core.create_fee_quote(uuid, core.service_kind, core.parcel_size, double precision, double precision, double precision, double precision, int, int, text, text[]) to service_role;
