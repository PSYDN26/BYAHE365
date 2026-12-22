-- ENH-003 place search, Phase A (approved by Sherwin 2026-12-22).
-- Our own index of named places in Mindoro, from OpenStreetMap (ODbL,
-- "© OpenStreetMap contributors"). Loaded monthly by the places-import
-- workflow. Community places (Phase B) will live in their OWN table and are
-- never merged into these rows (OSMF Collective Database guideline).
-- Private saved addresses are never part of search.

create table core.osm_places (
  id text primary key check (id ~ '^[nwr][0-9]+$'),          -- n123 / w456 / r789
  name text not null check (char_length(name) between 2 and 120),
  name_norm text generated always as (lower(name)) stored,
  alt_names text check (char_length(alt_names) <= 300),      -- alt/old/short names, " | " separated
  alt_norm text generated always as (lower(coalesce(alt_names, ''))) stored,
  category text not null check (category ~ '^[a-z_]{2,40}$'),
  location extensions.geography(point, 4326) not null,
  town text check (char_length(town) <= 80),                 -- nearest city/town, for the subtitle
  imported_at timestamptz not null default now()
);

create index osm_places_name_trgm_idx on core.osm_places using gin (name_norm extensions.gin_trgm_ops);
create index osm_places_alt_trgm_idx on core.osm_places using gin (alt_norm extensions.gin_trgm_ops);
create index osm_places_location_idx on core.osm_places using gist (location);

-- No direct reads: apps call core.search_places().
alter table core.osm_places enable row level security;
grant all on core.osm_places to service_role;

-- Loading area for the import job. Swapped in one transaction.
create unlogged table core.osm_places_import (like core.osm_places including defaults);
alter table core.osm_places_import drop column name_norm, drop column alt_norm;
alter table core.osm_places_import add primary key (id);
alter table core.osm_places_import enable row level security;

-- Adds one batch of rows (JSON array) to the loading area.
create or replace function core.osm_places_load(p_rows jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  insert into core.osm_places_import (id, name, alt_names, category, location)
  select r ->> 'id', left(trim(r ->> 'name'), 120), nullif(left(trim(coalesce(r ->> 'alt', '')), 300), ''),
    r ->> 'category',
    extensions.st_setsrid(extensions.st_makepoint((r ->> 'lng')::float8, (r ->> 'lat')::float8), 4326)::extensions.geography
  from jsonb_array_elements(p_rows) r
  where (r ->> 'lat')::float8 between 4 and 22 and (r ->> 'lng')::float8 between 116 and 127
    and char_length(trim(coalesce(r ->> 'name', ''))) >= 2
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Replaces the live index with the loading area. Refuses a load that is far
-- smaller than the live index (a broken download must not empty search).
create or replace function core.osm_places_swap(p_min_ratio numeric default 0.5)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  live int;
  fresh int;
begin
  select count(*) into live from core.osm_places;
  select count(*) into fresh from core.osm_places_import;
  if fresh = 0 or (live > 0 and fresh < live * p_min_ratio) then
    raise exception 'import_too_small: % new rows vs % live', fresh, live using errcode = '22023';
  end if;
  delete from core.osm_places;
  insert into core.osm_places (id, name, alt_names, category, location, imported_at)
  select id, name, alt_names, category, location, now() from core.osm_places_import;
  truncate core.osm_places_import;
  -- Subtitle: nearest city or town within 40 km.
  update core.osm_places p set town = (
    select c.name from core.osm_places c
    where c.category in ('city', 'town') and c.id <> p.id
      and extensions.st_dwithin(c.location, p.location, 40000)
    order by c.location operator(extensions.<->) p.location
    limit 1
  );
  return fresh;
end;
$$;

revoke all on table core.osm_places_import from public, anon, authenticated;
grant all on table core.osm_places_import to service_role;
revoke all on function core.osm_places_load(jsonb) from public, anon, authenticated;
revoke all on function core.osm_places_swap(numeric) from public, anon, authenticated;
grant execute on function core.osm_places_load(jsonb) to service_role;
grant execute on function core.osm_places_swap(numeric) to service_role;

-- Search: typo-tolerant name match, ranked by text match then distance from
-- the given point. Only places inside an active service area.
create or replace function core.search_places(
  p_query text,
  p_lat double precision default null,
  p_lng double precision default null,
  p_limit int default 8
)
returns table (
  id text, name text, category text, subtitle text,
  lat double precision, lng double precision, distance_m int, source text
)
language plpgsql
stable
security definer
set search_path = ''
-- Lower than the 0.6 default so short typos ("jolibe", "lalod") still match.
set pg_trgm.word_similarity_threshold = 0.45
as $$
declare
  q text := lower(regexp_replace(trim(coalesce(p_query, '')), '\s+', ' ', 'g'));
  here extensions.geography;
  lim int := least(greatest(coalesce(p_limit, 8), 1), 20);
begin
  if char_length(q) < 2 or char_length(q) > 80 then
    return;
  end if;
  if p_lat between 4 and 22 and p_lng between 116 and 127 then
    here := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;
  return query
    with hits as (
      select p.*,
        greatest(extensions.word_similarity(q, p.name_norm), extensions.word_similarity(q, p.alt_norm)) as sim
      from core.osm_places p
      where p.name_norm like '%' || q || '%'
         or p.alt_norm like '%' || q || '%'
         or q operator(extensions.<%) p.name_norm
         or q operator(extensions.<%) p.alt_norm
    )
    select h.id, h.name, h.category,
      nullif(concat_ws(', ', initcap(replace(h.category, '_', ' ')), h.town), ''),
      extensions.st_y(h.location::extensions.geometry), extensions.st_x(h.location::extensions.geometry),
      case when here is null then null else extensions.st_distance(h.location, here)::int end,
      'osm'::text
    from hits h
    where exists (
      select 1 from core.service_areas a
      where a.is_active and extensions.st_covers(a.area, h.location)
    )
    order by (h.name_norm = q) desc,
      (h.name_norm like q || '%') desc,
      round(h.sim::numeric, 1) desc,
      case when here is null then 0 else extensions.st_distance(h.location, here) end,
      h.name
    limit lim;
end;
$$;

revoke all on function core.search_places(text, double precision, double precision, int) from public, anon;
grant execute on function core.search_places(text, double precision, double precision, int) to authenticated;
