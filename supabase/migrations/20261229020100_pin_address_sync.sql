-- B365-071: the map pin and the address must agree.
-- * core.address_at(lat, lng): house number, street, barangay, city and nearest
--   landmark of a pin, from our own data (no paid map API).
-- * core.barangay_center(code): where to open the map for a chosen barangay.
-- * core.pin_in_barangay(code, point): the server check, used for saved
--   addresses and new stores.

-- ------------------------------------------------------------ street data
-- Named roads and mapped house numbers from OpenStreetMap (ODbL), loaded by the
-- places-import workflow like core.osm_places. No direct reads.
create table core.osm_streets (
  id text primary key check (id ~ '^w[0-9]+$'),
  name text not null check (char_length(name) between 2 and 120),
  line extensions.geography(linestring, 4326) not null
);
create index osm_streets_line_idx on core.osm_streets using gist (line);

create table core.osm_house_numbers (
  id text primary key check (id ~ '^[nwr][0-9]+$'),
  house_number text not null check (char_length(house_number) between 1 and 20),
  street text check (char_length(street) <= 120),
  location extensions.geography(point, 4326) not null
);
create index osm_house_numbers_location_idx on core.osm_house_numbers using gist (location);

create unlogged table core.osm_streets_import (like core.osm_streets including all);
create unlogged table core.osm_house_numbers_import (like core.osm_house_numbers including all);

alter table core.osm_streets enable row level security;
alter table core.osm_house_numbers enable row level security;
alter table core.osm_streets_import enable row level security;
alter table core.osm_house_numbers_import enable row level security;
revoke all on core.osm_streets, core.osm_house_numbers, core.osm_streets_import, core.osm_house_numbers_import
  from public, anon, authenticated;
grant all on core.osm_streets, core.osm_house_numbers, core.osm_streets_import, core.osm_house_numbers_import
  to service_role;

create function core.osm_streets_load(p_rows jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  insert into core.osm_streets_import (id, name, line)
  select r ->> 'id', left(trim(r ->> 'name'), 120),
    extensions.st_setsrid(extensions.st_geomfromgeojson(
      jsonb_build_object('type', 'LineString', 'coordinates', r -> 'line')), 4326)::extensions.geography
  from jsonb_array_elements(p_rows) r
  where char_length(trim(coalesce(r ->> 'name', ''))) >= 2 and jsonb_array_length(r -> 'line') >= 2
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;

create function core.osm_house_numbers_load(p_rows jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  insert into core.osm_house_numbers_import (id, house_number, street, location)
  select r ->> 'id', left(trim(r ->> 'number'), 20), nullif(left(trim(coalesce(r ->> 'street', '')), 120), ''),
    extensions.st_setsrid(extensions.st_makepoint((r ->> 'lng')::float8, (r ->> 'lat')::float8), 4326)::extensions.geography
  from jsonb_array_elements(p_rows) r
  where trim(coalesce(r ->> 'number', '')) <> ''
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Swaps refuse a load far smaller than the live data (a broken download).
create function core.osm_streets_swap(p_min_ratio numeric default 0.5)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  live int := (select count(*) from core.osm_streets);
  fresh int := (select count(*) from core.osm_streets_import);
begin
  if fresh = 0 or fresh < live * p_min_ratio then
    raise exception 'import_too_small: % new rows vs % live', fresh, live using errcode = '22023';
  end if;
  delete from core.osm_streets where true;
  insert into core.osm_streets select * from core.osm_streets_import;
  truncate core.osm_streets_import;
  return fresh;
end;
$$;

create function core.osm_house_numbers_swap(p_min_ratio numeric default 0.5)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  live int := (select count(*) from core.osm_house_numbers);
  fresh int := (select count(*) from core.osm_house_numbers_import);
begin
  if fresh = 0 or fresh < live * p_min_ratio then
    raise exception 'import_too_small: % new rows vs % live', fresh, live using errcode = '22023';
  end if;
  delete from core.osm_house_numbers where true;
  insert into core.osm_house_numbers select * from core.osm_house_numbers_import;
  truncate core.osm_house_numbers_import;
  return fresh;
end;
$$;

revoke all on function core.osm_streets_load(jsonb), core.osm_house_numbers_load(jsonb),
  core.osm_streets_swap(numeric), core.osm_house_numbers_swap(numeric) from public, anon, authenticated;
grant execute on function core.osm_streets_load(jsonb), core.osm_house_numbers_load(jsonb),
  core.osm_streets_swap(numeric), core.osm_house_numbers_swap(numeric) to service_role;

-- ---------------------------------------------------------------- lookups
-- What is at a pin. Null when it is not on or near (300 m) land we have
-- outlines for. `barangays` = every barangay within the 150 m margin: the
-- outlines are not exact, so people near an edge may pick the neighbour.
create function core.address_at(p_lat double precision, p_lng double precision)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  here extensions.geography;
  v_brgy text;
  v_barangays jsonb;
  v_street text;
  v_number text;
  v_number_street text;
  v_near text;
begin
  if p_lat is null or p_lng is null or p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    return null;
  end if;
  here := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;

  select b.code into v_brgy from core.barangay_shapes b
  where extensions.st_dwithin(b.area, here, 300)
  order by extensions.st_distance(b.area, here), b.code
  limit 1;
  if v_brgy is null then
    return null;
  end if;

  select jsonb_agg(b.code order by b.code) into v_barangays from core.barangay_shapes b
  where b.code = v_brgy or extensions.st_dwithin(b.area, here, 150);

  select h.house_number, h.street into v_number, v_number_street from core.osm_house_numbers h
  where extensions.st_dwithin(h.location, here, 15)
  order by extensions.st_distance(h.location, here), h.id
  limit 1;

  select s.name into v_street from core.osm_streets s
  where extensions.st_dwithin(s.line, here, 60)
  order by extensions.st_distance(s.line, here), s.id
  limit 1;

  -- Public places only (the same lists as search); settlements are not landmarks.
  select n.name into v_near from (
    select p.name, extensions.st_distance(p.location, here) as d from core.osm_places p
    where extensions.st_dwithin(p.location, here, 80)
      and p.category not in ('city', 'town', 'village', 'hamlet', 'suburb', 'neighbourhood', 'quarter', 'island')
      and not exists (select 1 from core.osm_place_hidden x where x.osm_id = p.id)
    union all
    select c.name, extensions.st_distance(c.location, here) from core.community_places c
    where not c.hidden and extensions.st_dwithin(c.location, here, 80)
  ) n order by n.d, n.name limit 1;

  return (
    select jsonb_build_object(
      'barangay_code', b.code, 'barangay', b.name,
      'city_code', c.code, 'city', c.name,
      'in_service', b.in_service and c.in_service,
      'house_number', v_number,
      'street', coalesce(v_number_street, v_street),
      'near', v_near,
      'barangays', v_barangays)
    from core.psgc b join core.psgc c on c.code = b.parent_code
    where b.code = v_brgy
  );
end;
$$;

-- A point inside the barangay, to open the map there.
create function core.barangay_center(p_code text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('lat', extensions.st_y(p.g), 'lng', extensions.st_x(p.g))
  from (select extensions.st_pointonsurface(b.area::extensions.geometry) as g
        from core.barangay_shapes b where b.code = p_code) p
$$;

-- True when the pin is in the barangay or within the 150 m margin. Also true
-- without a pin, or for a barangay we have no outline for.
create function core.pin_in_barangay(p_code text, p_at extensions.geography)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_at is null
    or not exists (select 1 from core.barangay_shapes b where b.code = p_code)
    or exists (select 1 from core.barangay_shapes b
               where b.code = p_code and extensions.st_dwithin(b.area, p_at, 150))
$$;

revoke all on function core.address_at(double precision, double precision), core.barangay_center(text),
  core.pin_in_barangay(text, extensions.geography) from public, anon;
grant execute on function core.address_at(double precision, double precision), core.barangay_center(text),
  core.pin_in_barangay(text, extensions.geography) to authenticated, service_role;

-- ----------------------------------------------------------------- checks
-- Saved addresses: checked when the pin or the barangay is set or changed.
-- Rows saved before this stay usable until someone edits them.
create function core.addresses_pin_check()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not core.pin_in_barangay(new.barangay_code, new.location) then
    raise exception 'pin_address_mismatch' using errcode = '22023',
      hint = 'The pin is not in the chosen barangay.';
  end if;
  return new;
end;
$$;

create trigger addresses_pin_check
  before insert or update of barangay_code, location on core.addresses
  for each row execute function core.addresses_pin_check();

-- Stores: the same rule for every way a store gets its place (new store, move).
create trigger stores_pin_check
  before insert or update of barangay_code, location on food.stores
  for each row execute function core.addresses_pin_check();

-- Move my store (B365-070): refused when it is asked for, not only on approval.
create function food.store_moves_pin_check()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not core.pin_in_barangay(new.new_barangay_code, new.new_location) then
    raise exception 'pin_address_mismatch' using errcode = '22023',
      hint = 'The pin is not in the chosen barangay.';
  end if;
  return new;
end;
$$;
revoke all on function food.store_moves_pin_check() from public, anon, authenticated;

create trigger store_moves_pin_check
  before insert on food.store_moves
  for each row execute function food.store_moves_pin_check();
