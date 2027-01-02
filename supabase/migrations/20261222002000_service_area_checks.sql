-- ENH-002: service-area (geofence) checks.
-- * Pick-up and drop-off are checked one by one, with their own error codes.
-- * Apps read the active area shapes (GeoJSON) to warn before the server call.
-- * New stores must be inside an active area.
-- * Admin managers (staff level 2+) add, edit and turn areas on/off; audited.

-- -------------------------------------------------------------- lookups
-- Name of the active area that covers a point, or null.
create or replace function core.service_area_at(p_lat double precision, p_lng double precision)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select a.name from core.service_areas a
  where a.is_active
    and p_lat between -90 and 90 and p_lng between -180 and 180
    and extensions.st_covers(a.area,
      extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography)
  order by a.id
  limit 1
$$;

revoke all on function core.service_area_at(double precision, double precision) from public, anon;
grant execute on function core.service_area_at(double precision, double precision) to authenticated, service_role;

-- Active area outlines for the apps (only shapes and names, nothing private).
create or replace function core.service_area_shapes()
returns table (id smallint, name text, geojson jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  select a.id, a.name, extensions.st_asgeojson(a.area::extensions.geometry, 6)::jsonb
  from core.service_areas a
  where a.is_active
  order by a.id
$$;

revoke all on function core.service_area_shapes() from public, anon;
grant execute on function core.service_area_shapes() to authenticated;

-- ------------------------------------------------------------ fee quotes
-- Same as before, but says which point is outside.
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
  if core.service_area_at(p_pickup_lat, p_pickup_lng) is null then
    raise exception 'pickup_outside_service_area' using errcode = '22023';
  end if;
  if core.service_area_at(p_dropoff_lat, p_dropoff_lng) is null then
    raise exception 'dropoff_outside_service_area' using errcode = '22023';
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

-- ------------------------------------------------------------ new stores
create or replace function food.create_my_store(
  p_name text,
  p_kind food.store_kind,
  p_barangay_code text,
  p_street text,
  p_lat double precision,
  p_lng double precision,
  p_phone text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  new_id uuid;
begin
  if not exists (
    select 1 from core.profiles where id = uid and role = 'merchant' and status in ('active', 'pending_review')
  ) then
    raise exception 'not_merchant' using errcode = '42501';
  end if;
  if p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  if core.service_area_at(p_lat, p_lng) is null then
    raise exception 'outside_service_area' using errcode = '22023';
  end if;
  insert into food.stores (owner_id, kind, status, name, phone, barangay_code, street, location)
  values (uid, p_kind, 'pending_review', trim(p_name), nullif(p_phone, ''), p_barangay_code, trim(p_street),
    extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography)
  returning id into new_id;
  return new_id;
end;
$$;

revoke all on function food.create_my_store(text, food.store_kind, text, text, double precision, double precision, text)
  from public, anon;
grant execute on function food.create_my_store(text, food.store_kind, text, text, double precision, double precision, text)
  to authenticated;

-- ------------------------------------------------------------ admin
-- All areas (active or not) for the admin screen.
create or replace function core.admin_service_areas()
returns table (id smallint, name text, is_active boolean, geojson jsonb, area_km2 numeric)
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
      round((extensions.st_area(a.area) / 1e6)::numeric, 1)
    from core.service_areas a
    order by a.id;
end;
$$;

revoke all on function core.admin_service_areas() from public, anon;
grant execute on function core.admin_service_areas() to authenticated;

-- Add (p_id null) or change an area. p_geojson is a GeoJSON Polygon or
-- MultiPolygon in WGS84. Rules: valid shape, inside the Philippines box,
-- at most 25,000 km2 (so a slip cannot open the whole country).
create or replace function core.admin_save_service_area(
  p_id smallint,
  p_name text,
  p_geojson jsonb,
  p_is_active boolean default true
)
returns smallint
language plpgsql
security definer
set search_path = ''
as $$
declare
  g extensions.geometry;
  shape extensions.geography;
  km2 numeric;
  saved smallint;
  clean_name text := trim(coalesce(p_name, ''));
begin
  perform core.require_staff(2);
  if length(clean_name) not between 2 and 80 then
    raise exception 'bad_name' using errcode = '22023';
  end if;
  if p_geojson is null or p_geojson ->> 'type' not in ('Polygon', 'MultiPolygon') then
    raise exception 'bad_shape' using errcode = '22023';
  end if;
  begin
    g := extensions.st_setsrid(extensions.st_geomfromgeojson(p_geojson::text), 4326);
  exception when others then
    raise exception 'bad_shape' using errcode = '22023';
  end;
  if not extensions.st_isvalid(g) or extensions.st_isempty(g) then
    raise exception 'bad_shape' using errcode = '22023';
  end if;
  if not extensions.st_within(g, extensions.st_makeenvelope(116, 4, 127, 22, 4326)) then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  shape := extensions.st_multi(g)::extensions.geography;
  km2 := extensions.st_area(shape) / 1e6;
  if km2 > 25000 then
    raise exception 'area_too_large' using errcode = '22023';
  end if;

  if p_id is null then
    insert into core.service_areas (name, area, is_active)
    values (clean_name, shape, coalesce(p_is_active, true))
    returning id into saved;
  else
    if p_is_active is false and not exists (
      select 1 from core.service_areas where is_active and id <> p_id
    ) then
      raise exception 'last_active_area' using errcode = '23514';
    end if;
    update core.service_areas
    set name = clean_name, area = shape, is_active = coalesce(p_is_active, is_active)
    where id = p_id
    returning id into saved;
    if saved is null then
      raise exception 'not_found' using errcode = 'P0002';
    end if;
  end if;

  perform core.audit('service_area.save', 'service_area', saved::text,
    jsonb_build_object('name', clean_name, 'active', p_is_active, 'km2', round(km2, 1), 'new', p_id is null));
  return saved;
end;
$$;

revoke all on function core.admin_save_service_area(smallint, text, jsonb, boolean) from public, anon;
grant execute on function core.admin_save_service_area(smallint, text, jsonb, boolean) to authenticated;

-- Turn an area on or off. The last active area cannot be turned off
-- (that would stop every delivery); add or turn on another one first.
create or replace function core.admin_set_service_area_active(p_id smallint, p_is_active boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  perform 1 from core.service_areas where id = p_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if not p_is_active and not exists (
    select 1 from core.service_areas where is_active and id <> p_id
  ) then
    raise exception 'last_active_area' using errcode = '23514';
  end if;
  update core.service_areas set is_active = p_is_active where id = p_id;
  perform core.audit('service_area.active', 'service_area', p_id::text,
    jsonb_build_object('active', p_is_active));
end;
$$;

revoke all on function core.admin_set_service_area_active(smallint, boolean) from public, anon;
grant execute on function core.admin_set_service_area_active(smallint, boolean) to authenticated;
