-- B365-101: find a typed address on the map, without the phone's location.
-- core.find_address(text, barangay, landmark): spots to choose from, out of our
-- own data (mapped house numbers, streets, places). No paid map API. It only
-- suggests: the person confirms the pin, and the checks of D48 and the service
-- area stay as they are.

create index osm_streets_name_trgm_idx on core.osm_streets using gin (lower(name) extensions.gin_trgm_ops);

create function core.find_address(
  p_text text,
  p_barangay text default null,
  p_landmark text default null,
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
set pg_trgm.word_similarity_threshold = 0.6
as $$
declare
  raw text := lower(regexp_replace(trim(coalesce(p_text, '')), '\s+', ' ', 'g'));
  mark text := lower(regexp_replace(trim(coalesce(p_landmark, '')), '\s+', ' ', 'g'));
  v_num text;      -- the typed house number
  v_street text;   -- the typed street without number and general words
  zone extensions.geography;
  here extensions.geography;
  lim int := least(greatest(coalesce(p_limit, 8), 1), 20);
begin
  if char_length(raw) > 160 or char_length(mark) > 160 then
    return;
  end if;
  v_num := substring(raw from '^(?:(?:no\.?|house|unit|#)\s*)*(\d{1,5}(?:\s?-\s?\w{1,4}|[a-z])?)(?=$|[\s,.])');
  v_num := replace(v_num, ' ', '');
  v_street := trim(regexp_replace(regexp_replace(raw, '[^a-z0-9ñ]+', ' ', 'g'),
    '\m(\d+[a-z]?|no|house|unit|blk|block|lot|phase|st|street|str|rd|road|ave|avenue|brgy|barangay|corner|cor)\M', ' ', 'g'));
  v_street := regexp_replace(v_street, '\s+', ' ', 'g');
  mark := trim(regexp_replace(mark, '^(near|beside|behind|across|in front of|next to|malapit sa|katabi ng|tabi ng|harap ng|tapat ng|likod ng)\s+(the\s+)?', ''));

  if p_barangay is not null then
    select b.area, extensions.st_pointonsurface(b.area::extensions.geometry)::extensions.geography
      into zone, here
    from core.barangay_shapes b where b.code = p_barangay;
    if zone is null then
      return;
    end if;
  elsif p_lat between 4 and 22 and p_lng between 116 and 127 then
    here := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;

  return query
  with streets as (
    select s.id, s.name,
      -- The middle of the street, or its part nearest to the barangay's middle.
      case when here is null
        then extensions.st_lineinterpolatepoint(s.line::extensions.geometry, 0.5)
        else extensions.st_closestpoint(s.line::extensions.geometry, here::extensions.geometry)
      end::extensions.geography as at,
      extensions.word_similarity(v_street, lower(s.name)) as sim
    from core.osm_streets s
    where char_length(v_street) >= 3
      and (lower(s.name) like '%' || v_street || '%' or v_street operator(extensions.<%) lower(s.name))
      and (zone is null or extensions.st_dwithin(s.line, zone, 150))
  ), houses as (
    select h.id, h.house_number || ' ' || h.street as name, h.location as at
    from core.osm_house_numbers h
    where v_num is not null and lower(replace(h.house_number, ' ', '')) = v_num
      and char_length(v_street) >= 3
      and (lower(h.street) like '%' || v_street || '%' or v_street operator(extensions.<%) lower(h.street))
  ), words as (
    select raw as q where char_length(raw) between 2 and 80
    union
    select mark where char_length(mark) between 2 and 80
  ), hits as (
    select h.id, h.name, 'house'::text as category, null::text as subtitle, h.at,
      1::real as sim, 0 as rank, 'street'::text as src
    from houses h
    union all
    select s.id, s.name, 'street', null, s.at, s.sim, 1, 'street' from streets s
    union all
    select p.id, p.name, p.category, p.subtitle,
      extensions.st_setsrid(extensions.st_makepoint(p.lng, p.lat), 4326)::extensions.geography,
      extensions.word_similarity(w.q, lower(p.name)), 2, p.source
    from words w
    cross join lateral core.search_places(w.q,
      extensions.st_y(here::extensions.geometry), extensions.st_x(here::extensions.geometry), 20) p
  ), placed as (
    select h.*, b.code as brgy, b.label,
      case when here is null then null else extensions.st_distance(h.at, here) end as dist
    from hits h
    left join lateral (
      select x.code, n.name || ', ' || c.name as label
      from core.barangay_shapes x
      join core.psgc n on n.code = x.code
      join core.psgc c on c.code = n.parent_code
      where extensions.st_dwithin(x.area, h.at, 150)
      order by (x.code = p_barangay) desc nulls last, extensions.st_distance(x.area, h.at), x.code
      limit 1
    ) b on true
    where (zone is null or extensions.st_dwithin(h.at, zone, 150))
      and core.service_area_at(extensions.st_y(h.at::extensions.geometry), extensions.st_x(h.at::extensions.geometry)) is not null
  ), best as (
    -- A street is many pieces on the map: one line for each barangay.
    select distinct on (p.src, case when p.src = 'street' then lower(p.name) || coalesce(p.brgy, '') else p.id end) p.*
    from placed p
    order by p.src, case when p.src = 'street' then lower(p.name) || coalesce(p.brgy, '') else p.id end, p.dist, p.id
  )
  select b.id, b.name, b.category,
    nullif(concat_ws(', ', case when b.category = 'house' then null when b.src = 'street' then 'Street'
      else initcap(replace(b.category, '_', ' ')) end, b.label), ''),
    extensions.st_y(b.at::extensions.geometry), extensions.st_x(b.at::extensions.geometry),
    b.dist::int, b.src
  from best b
  -- A mapped house first, then the best names, near ones first.
  order by (b.rank = 0) desc, (lower(b.name) = raw) desc, round(b.sim::numeric, 1) desc, b.dist nulls last, b.rank, b.name
  limit lim;
end;
$$;

revoke all on function core.find_address(text, text, text, double precision, double precision, int) from public, anon;
grant execute on function core.find_address(text, text, text, double precision, double precision, int)
  to authenticated, service_role;
