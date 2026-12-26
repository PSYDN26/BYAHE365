-- ENH-004 community places, Phase B (approved by Sherwin 2026-12-22).
-- * Signed-in users suggest a missing place. Suggestions are PRIVATE and
--   PENDING until a staff member (CSR level 1+) approves them.
-- * Approved places live in core.community_places, never merged into the
--   OSM rows (OSMF Collective Database guideline). Search shows both.
-- * Free checks help staff decide (Sherwin asked for validation without a
--   paid Google API): Overture Places name match (open data, CDLA), OSM name
--   match, nearest barangay (OSM place node), submitter GPS near the pin,
--   photo, and independent suggestions of the same place by other users.
--   Staff also get an "Open in Google Maps" link (plain URL, no API).
-- * Anyone signed in can report a wrong or closed place; 3 open reports hide
--   it from search until staff check it.

-- ------------------------------------------------------------ Overture copy
-- Only for staff checks, never shown in search.
create table core.overture_places (
  id text primary key check (char_length(id) between 3 and 64),
  name text not null check (char_length(name) between 2 and 160),
  name_norm text generated always as (lower(name)) stored,
  category text check (char_length(category) <= 60),
  location extensions.geography(point, 4326) not null,
  imported_at timestamptz not null default now()
);
create index overture_places_name_trgm_idx on core.overture_places using gin (name_norm extensions.gin_trgm_ops);
create index overture_places_location_idx on core.overture_places using gist (location);
alter table core.overture_places enable row level security;
grant all on core.overture_places to service_role;

create unlogged table core.overture_places_import (
  id text primary key, name text not null, category text,
  location extensions.geography(point, 4326) not null
);
alter table core.overture_places_import enable row level security;
revoke all on table core.overture_places_import from public, anon, authenticated;
grant all on table core.overture_places_import to service_role;

create or replace function core.overture_places_load(p_rows jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  insert into core.overture_places_import (id, name, category, location)
  select r ->> 'id', left(trim(r ->> 'name'), 160), left(r ->> 'category', 60),
    extensions.st_setsrid(extensions.st_makepoint((r ->> 'lng')::float8, (r ->> 'lat')::float8), 4326)::extensions.geography
  from jsonb_array_elements(p_rows) r
  where (r ->> 'lat')::float8 between 4 and 22 and (r ->> 'lng')::float8 between 116 and 127
    and char_length(trim(coalesce(r ->> 'name', ''))) >= 2
    and char_length(coalesce(r ->> 'id', '')) between 3 and 64
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;

create or replace function core.overture_places_swap(p_min_ratio numeric default 0.5)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  live int;
  fresh int;
begin
  select count(*) into live from core.overture_places;
  select count(*) into fresh from core.overture_places_import;
  if fresh = 0 or (live > 0 and fresh < live * p_min_ratio) then
    raise exception 'import_too_small: % new rows vs % live', fresh, live using errcode = '22023';
  end if;
  delete from core.overture_places;
  insert into core.overture_places (id, name, category, location)
  select id, name, category, location from core.overture_places_import;
  truncate core.overture_places_import;
  return fresh;
end;
$$;

revoke all on function core.overture_places_load(jsonb) from public, anon, authenticated;
revoke all on function core.overture_places_swap(numeric) from public, anon, authenticated;
grant execute on function core.overture_places_load(jsonb) to service_role;
grant execute on function core.overture_places_swap(numeric) to service_role;

-- ------------------------------------------------------------ tables
create type core.suggestion_status as enum ('pending', 'approved', 'rejected', 'merged');

-- Categories a person may suggest. No homes or residences (privacy).
create or replace function core.place_category_ok(p_category text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_category = any (array[
    'restaurant', 'fast_food', 'cafe', 'bakery', 'eatery', 'sari_sari', 'convenience', 'market',
    'supermarket', 'pharmacy', 'hospital', 'clinic', 'school', 'church', 'mosque', 'government',
    'barangay_hall', 'police', 'bank', 'atm', 'fuel', 'terminal', 'port', 'hotel', 'resort',
    'tourist_spot', 'park', 'landmark', 'shop', 'office', 'other'
  ])
$$;

create table core.place_suggestions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  name_norm text generated always as (lower(name)) stored,
  category text not null check (core.place_category_ok(category)),
  location extensions.geography(point, 4326) not null,
  landmark text check (char_length(landmark) <= 200),
  photo_path text check (photo_path ~ '^[0-9a-f-]{36}/place-[A-Za-z0-9_-]{1,64}\.(webp|jpg)$'),
  gps_distance_m int,                 -- submitter's phone GPS to the pin, at send time
  checks jsonb not null default '{}', -- computed at send time (see core.place_checks)
  status core.suggestion_status not null default 'pending',
  merged_into text,                   -- 'osm:<id>' or 'community:<uuid>'
  review_note text check (char_length(review_note) <= 300),
  reviewer_id uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  place_id uuid,                      -- core.community_places.id once approved
  created_at timestamptz not null default now()
);
create index place_suggestions_user_day_idx on core.place_suggestions (user_id, created_at);
create index place_suggestions_status_idx on core.place_suggestions (status, created_at);
create index place_suggestions_location_idx on core.place_suggestions using gist (location);
create index place_suggestions_name_trgm_idx on core.place_suggestions using gin (name_norm extensions.gin_trgm_ops);

alter table core.place_suggestions enable row level security;
create policy place_suggestions_own_read on core.place_suggestions for select to authenticated
  using (user_id = (select auth.uid()));
create policy place_suggestions_staff_read on core.place_suggestions for select to authenticated
  using (core.staff_level() >= 1);
grant select on core.place_suggestions to authenticated;
grant all on core.place_suggestions to service_role;

create table core.community_places (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  name_norm text generated always as (lower(name)) stored,
  category text not null check (core.place_category_ok(category)),
  location extensions.geography(point, 4326) not null,
  landmark text check (char_length(landmark) <= 200),
  photo_path text,
  hidden boolean not null default false,
  suggestion_id uuid references core.place_suggestions (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index community_places_name_trgm_idx on core.community_places using gin (name_norm extensions.gin_trgm_ops);
create index community_places_location_idx on core.community_places using gist (location);
alter table core.community_places enable row level security;
create policy community_places_staff_read on core.community_places for select to authenticated
  using (core.staff_level() >= 1);
grant select on core.community_places to authenticated;
grant all on core.community_places to service_role;

-- Change history (who, when, before/after), written by a trigger.
create table core.community_place_history (
  id bigint generated always as identity primary key,
  place_id uuid not null references core.community_places (id) on delete cascade,
  changed_by uuid references auth.users (id) on delete set null,
  changed_at timestamptz not null default now(),
  before jsonb,
  after jsonb not null
);
alter table core.community_place_history enable row level security;
create policy community_place_history_staff_read on core.community_place_history for select to authenticated
  using (core.staff_level() >= 1);
grant select on core.community_place_history to authenticated;
grant all on core.community_place_history to service_role;

create or replace function core.community_places_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into core.community_place_history (place_id, changed_by, before, after)
  values (new.id, (select auth.uid()),
    case when tg_op = 'UPDATE' then to_jsonb(old) - 'name_norm' end,
    to_jsonb(new) - 'name_norm');
  return null;
end;
$$;

create trigger community_places_set_updated_at
before update on core.community_places
for each row execute function core.set_updated_at();

create trigger community_places_history
after insert or update on core.community_places
for each row execute function core.community_places_history();

-- Reports on any place (OSM or community). One open report per person.
create table core.place_reports (
  id bigint generated always as identity primary key,
  source text not null check (source in ('osm', 'community')),
  place_id text not null check (char_length(place_id) between 2 and 64),
  user_id uuid not null references auth.users (id) on delete cascade,
  reason text not null check (reason in ('closed', 'wrong_location', 'wrong_name', 'duplicate', 'private_home', 'other')),
  note text check (char_length(note) <= 200),
  open boolean not null default true,
  closed_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index place_reports_one_open_idx on core.place_reports (source, place_id, user_id) where open;
create index place_reports_open_idx on core.place_reports (source, place_id) where open;
alter table core.place_reports enable row level security;
create policy place_reports_staff_read on core.place_reports for select to authenticated
  using (core.staff_level() >= 1);
grant select on core.place_reports to authenticated;
grant all on core.place_reports to service_role;

-- Staff can hide an OSM place from search (wrong data) without editing OSM rows.
create table core.osm_place_hidden (
  osm_id text primary key,
  hidden_by uuid references auth.users (id) on delete set null,
  hidden_at timestamptz not null default now()
);
alter table core.osm_place_hidden enable row level security;
grant all on core.osm_place_hidden to service_role;

-- ------------------------------------------------------------ photos
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('place-photos', 'place-photos', false, 2097152, array['image/webp', 'image/jpeg'])
on conflict (id) do nothing;

create or replace function core.can_upload_place_photo(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_name ~ '^[0-9a-f-]{36}/place-[A-Za-z0-9_-]{1,64}\.(webp|jpg)$'
    and split_part(p_name, '/', 1) = (select auth.uid())::text
$$;

create or replace function core.can_read_place_photo(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.can_upload_place_photo(p_name) or core.staff_level() >= 1
$$;

revoke all on function core.can_upload_place_photo(text) from public, anon;
revoke all on function core.can_read_place_photo(text) from public, anon;
-- Every permissive INSERT policy on storage.objects is checked, so these must
-- be executable by authenticated (lesson from BUG-001).
grant execute on function core.can_upload_place_photo(text) to authenticated;
grant execute on function core.can_read_place_photo(text) to authenticated;

create policy place_photos_owner_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'place-photos' and core.can_upload_place_photo(name));
create policy place_photos_read on storage.objects for select to authenticated
  using (bucket_id = 'place-photos' and core.can_read_place_photo(name));

-- ------------------------------------------------------------ checks
-- Free checks for one point and name. Advisory only: staff decide.
create or replace function core.place_checks(
  p_name text,
  p_lat double precision,
  p_lng double precision,
  p_gps_distance_m int,
  p_has_photo boolean,
  p_user_id uuid,
  p_exclude uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
set pg_trgm.word_similarity_threshold = 0.5
as $$
declare
  here extensions.geography := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  q text := lower(trim(p_name));
  ov record;
  om record;
  brgy record;
  dup record;
  others int;
  score int := 0;
begin
  select o.id, o.name, extensions.st_distance(o.location, here)::int as d into ov
  from core.overture_places o
  where extensions.st_dwithin(o.location, here, 150) and q operator(extensions.<%) o.name_norm
  order by extensions.word_similarity(q, o.name_norm) desc, o.location operator(extensions.<->) here
  limit 1;

  select p.id, p.name, extensions.st_distance(p.location, here)::int as d into om
  from core.osm_places p
  where extensions.st_dwithin(p.location, here, 150)
    and (q operator(extensions.<%) p.name_norm or q operator(extensions.<%) p.alt_norm)
  order by extensions.word_similarity(q, p.name_norm) desc, p.location operator(extensions.<->) here
  limit 1;

  select p.name, extensions.st_distance(p.location, here)::int as d into brgy
  from core.osm_places p
  where p.category in ('village', 'hamlet', 'suburb', 'neighbourhood', 'quarter')
    and extensions.st_dwithin(p.location, here, 5000)
  order by p.location operator(extensions.<->) here
  limit 1;

  select c.id, c.name, extensions.st_distance(c.location, here)::int as d into dup
  from core.community_places c
  where not c.hidden and extensions.st_dwithin(c.location, here, 100) and q operator(extensions.<%) c.name_norm
  order by c.location operator(extensions.<->) here
  limit 1;

  -- Independent suggestions of the same place by OTHER people.
  select count(distinct s.user_id) into others
  from core.place_suggestions s
  where s.user_id <> p_user_id and s.id is distinct from p_exclude
    and s.status in ('pending', 'approved')
    and extensions.st_dwithin(s.location, here, 100) and q operator(extensions.<%) s.name_norm;

  if ov.id is not null then score := score + 30; end if;
  if om.id is not null then score := score + 20; end if;
  if p_gps_distance_m is not null and p_gps_distance_m <= 200 then score := score + 20; end if;
  if p_has_photo then score := score + 10; end if;
  score := score + least(others, 2) * 10;

  return jsonb_build_object(
    'score', score,
    'overture', case when ov.id is null then null else jsonb_build_object('id', ov.id, 'name', ov.name, 'distance_m', ov.d) end,
    'osm', case when om.id is null then null else jsonb_build_object('id', om.id, 'name', om.name, 'distance_m', om.d) end,
    'barangay', case when brgy.name is null then null else jsonb_build_object('name', brgy.name, 'distance_m', brgy.d) end,
    'duplicate', case when dup.id is null then null else jsonb_build_object('id', dup.id, 'name', dup.name, 'distance_m', dup.d) end,
    'gps_distance_m', p_gps_distance_m,
    'has_photo', p_has_photo,
    'other_people', others
  );
end;
$$;

revoke all on function core.place_checks(text, double precision, double precision, int, boolean, uuid, uuid) from public, anon, authenticated;

-- ------------------------------------------------------------ suggest
create or replace function core.suggest_place(
  p_name text,
  p_category text,
  p_lat double precision,
  p_lng double precision,
  p_landmark text default null,
  p_photo_path text default null,
  p_gps_lat double precision default null,
  p_gps_lng double precision default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  nm text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
  lm text := nullif(regexp_replace(trim(coalesce(p_landmark, '')), '\s+', ' ', 'g'), '');
  here extensions.geography;
  gps_d int;
  new_id uuid;
begin
  if not exists (select 1 from core.profiles where id = uid and status = 'active') then
    raise exception 'not_active' using errcode = '42501';
  end if;
  if char_length(nm) not between 2 and 80 or (lm is not null and char_length(lm) > 200) then
    raise exception 'bad_name' using errcode = '22023';
  end if;
  -- Privacy: no phone numbers, house/lot numbers or homes in public places.
  if concat_ws(' ', nm, lm) ~ '(\+?63|0)9[0-9]{2}[ -]?[0-9]{3}[ -]?[0-9]{4}'
     or concat_ws(' ', nm, lm) ~ '[0-9]{7,}'
     or concat_ws(' ', nm, lm) ~* '(\mblk\.?\s*[0-9]|\mblock\s*[0-9]|\mlot\s*[0-9]|#\s*[0-9]|\mhouse\s*(no\.?|number)?\s*[0-9])'
     or nm ~* '\m(residence|bahay ni|house of|home of)\M' then
    raise exception 'private_details' using errcode = '22023';
  end if;
  if not core.place_category_ok(p_category) then
    raise exception 'bad_category' using errcode = '22023';
  end if;
  if p_lat is null or p_lng is null or p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  if core.service_area_at(p_lat, p_lng) is null then
    raise exception 'outside_service_area' using errcode = '22023';
  end if;
  if p_photo_path is not null and (
    not core.can_upload_place_photo(p_photo_path)
    or not exists (select 1 from storage.objects where bucket_id = 'place-photos' and name = p_photo_path)
  ) then
    raise exception 'bad_photo' using errcode = '22023';
  end if;
  -- 10 suggestions a day per person.
  perform pg_advisory_xact_lock(hashtextextended('suggest_place:' || uid::text, 0));
  if (select count(*) from core.place_suggestions where user_id = uid and created_at > now() - interval '1 day') >= 10 then
    raise exception 'daily_limit' using errcode = '22023';
  end if;

  here := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  if p_gps_lat between 4 and 22 and p_gps_lng between 116 and 127 then
    gps_d := extensions.st_distance(here,
      extensions.st_setsrid(extensions.st_makepoint(p_gps_lng, p_gps_lat), 4326)::extensions.geography)::int;
  end if;

  insert into core.place_suggestions (user_id, name, category, location, landmark, photo_path, gps_distance_m, checks)
  values (uid, nm, p_category, here, lm, p_photo_path, gps_d,
    core.place_checks(nm, p_lat, p_lng, gps_d, p_photo_path is not null, uid))
  returning id into new_id;
  return new_id;
end;
$$;

revoke all on function core.suggest_place(text, text, double precision, double precision, text, text, double precision, double precision) from public, anon;
grant execute on function core.suggest_place(text, text, double precision, double precision, text, text, double precision, double precision) to authenticated;

-- ------------------------------------------------------------ review
-- approve: makes a community place. reject: needs a reason. merge: the place
-- already exists (OSM or community); nothing new is published.
create or replace function core.review_place_suggestion(
  p_id uuid,
  p_action text,
  p_note text default null,
  p_merge_into text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  staff uuid := core.require_staff(1);
  s core.place_suggestions;
  pid uuid;
begin
  select * into s from core.place_suggestions where id = p_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if s.status <> 'pending' then
    raise exception 'already_reviewed' using errcode = '23514';
  end if;
  if s.user_id = staff then
    raise exception 'own_suggestion' using errcode = '42501';
  end if;

  if p_action = 'approve' then
    insert into core.community_places (name, category, location, landmark, photo_path, suggestion_id)
    values (s.name, s.category, s.location, s.landmark, s.photo_path, s.id)
    returning id into pid;
    update core.place_suggestions
    set status = 'approved', place_id = pid, review_note = nullif(trim(coalesce(p_note, '')), ''),
        reviewer_id = staff, reviewed_at = now()
    where id = p_id;
  elsif p_action = 'reject' then
    if char_length(trim(coalesce(p_note, ''))) < 3 then
      raise exception 'note_needed' using errcode = '22023';
    end if;
    update core.place_suggestions
    set status = 'rejected', review_note = left(trim(p_note), 300), reviewer_id = staff, reviewed_at = now()
    where id = p_id;
  elsif p_action = 'merge' then
    if p_merge_into is null or not (
      (p_merge_into ~ '^osm:[nwr][0-9]+$' and exists (select 1 from core.osm_places where id = substr(p_merge_into, 5)))
      or (p_merge_into ~ '^community:[0-9a-f-]{36}$'
          and exists (select 1 from core.community_places where id = substr(p_merge_into, 11)::uuid))
    ) then
      raise exception 'bad_merge_target' using errcode = '22023';
    end if;
    update core.place_suggestions
    set status = 'merged', merged_into = p_merge_into, review_note = nullif(trim(coalesce(p_note, '')), ''),
        reviewer_id = staff, reviewed_at = now()
    where id = p_id;
  else
    raise exception 'bad_action' using errcode = '22023';
  end if;

  perform core.audit('place.' || p_action, 'place_suggestion', p_id::text,
    jsonb_build_object('note', p_note, 'merge_into', p_merge_into, 'place_id', pid));
  return pid;
end;
$$;

revoke all on function core.review_place_suggestion(uuid, text, text, text) from public, anon;
grant execute on function core.review_place_suggestion(uuid, text, text, text) to authenticated;

-- Staff queue with checks and names (no submitter phone or name).
create or replace function core.place_suggestion_queue(p_status core.suggestion_status default 'pending')
returns table (
  id uuid, name text, category text, lat double precision, lng double precision,
  landmark text, photo_path text, gps_distance_m int, checks jsonb, status core.suggestion_status,
  review_note text, merged_into text, created_at timestamptz, own boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return query
    select s.id, s.name, s.category,
      extensions.st_y(s.location::extensions.geometry), extensions.st_x(s.location::extensions.geometry),
      s.landmark, s.photo_path, s.gps_distance_m,
      -- Re-check live so a later duplicate or new Overture data shows up.
      case when s.status = 'pending' then core.place_checks(s.name,
        extensions.st_y(s.location::extensions.geometry), extensions.st_x(s.location::extensions.geometry),
        s.gps_distance_m, s.photo_path is not null, s.user_id, s.id) else s.checks end,
      s.status, s.review_note, s.merged_into, s.created_at, s.user_id = (select auth.uid())
    from core.place_suggestions s
    where s.status = p_status
    order by s.created_at
    limit 200;
end;
$$;

revoke all on function core.place_suggestion_queue(core.suggestion_status) from public, anon;
grant execute on function core.place_suggestion_queue(core.suggestion_status) to authenticated;

-- ------------------------------------------------------------ reports
create or replace function core.report_place(p_source text, p_place_id text, p_reason text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if not exists (select 1 from core.profiles where id = uid and status = 'active') then
    raise exception 'not_active' using errcode = '42501';
  end if;
  if p_source = 'osm' and not exists (select 1 from core.osm_places where id = p_place_id) then
    raise exception 'not_found' using errcode = 'P0002';
  elsif p_source = 'community' and not exists (
    select 1 from core.community_places where id::text = p_place_id and not hidden) then
    raise exception 'not_found' using errcode = 'P0002';
  elsif p_source not in ('osm', 'community') then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  insert into core.place_reports (source, place_id, user_id, reason, note)
  values (p_source, p_place_id, uid, p_reason, nullif(left(trim(coalesce(p_note, '')), 200), ''))
  on conflict (source, place_id, user_id) where open do nothing;
end;
$$;

revoke all on function core.report_place(text, text, text, text) from public, anon;
grant execute on function core.report_place(text, text, text, text) to authenticated;

create or replace function core.place_report_queue()
returns table (
  source text, place_id text, name text, lat double precision, lng double precision,
  reports int, reasons text[], hidden boolean, last_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return query
    with open_reports as (
      select r.source, r.place_id, count(*)::int as n, array_agg(distinct r.reason) as reasons, max(r.created_at) as last_at
      from core.place_reports r where r.open
      group by r.source, r.place_id
    )
    select o.source, o.place_id, coalesce(op.name, cp.name),
      extensions.st_y(coalesce(op.location, cp.location)::extensions.geometry),
      extensions.st_x(coalesce(op.location, cp.location)::extensions.geometry),
      o.n, o.reasons,
      coalesce(cp.hidden, exists (select 1 from core.osm_place_hidden h where h.osm_id = o.place_id)),
      o.last_at
    from open_reports o
    left join core.osm_places op on o.source = 'osm' and op.id = o.place_id
    left join core.community_places cp on o.source = 'community' and cp.id::text = o.place_id
    order by o.n desc, o.last_at desc
    limit 200;
end;
$$;

revoke all on function core.place_report_queue() from public, anon;
grant execute on function core.place_report_queue() to authenticated;

-- keep: close the reports, place stays. hide: close the reports and hide
-- the place from search. unhide: show a hidden place again.
create or replace function core.resolve_place_reports(p_source text, p_place_id text, p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  staff uuid := core.require_staff(1);
begin
  if p_action not in ('keep', 'hide', 'unhide') or p_source not in ('osm', 'community') then
    raise exception 'bad_action' using errcode = '22023';
  end if;
  if p_action in ('keep', 'hide') then
    update core.place_reports set open = false, closed_by = staff
    where source = p_source and place_id = p_place_id and open;
  end if;
  if p_source = 'community' then
    update core.community_places set hidden = (p_action = 'hide')
    where id::text = p_place_id and p_action <> 'keep';
  elsif p_action = 'hide' then
    insert into core.osm_place_hidden (osm_id, hidden_by) values (p_place_id, staff)
    on conflict (osm_id) do nothing;
  elsif p_action = 'unhide' then
    delete from core.osm_place_hidden where osm_id = p_place_id;
  end if;
  perform core.audit('place_report.' || p_action, p_source || '_place', p_place_id, '{}');
end;
$$;

revoke all on function core.resolve_place_reports(text, text, text) from public, anon;
grant execute on function core.resolve_place_reports(text, text, text) to authenticated;

-- ------------------------------------------------------------ search v2
-- OSM and approved community places side by side (never merged). Hidden
-- places and places with 3+ open reports are left out.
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
      select p.id, p.name, p.name_norm, p.category, p.location, p.town, 'osm'::text as src,
        greatest(extensions.word_similarity(q, p.name_norm), extensions.word_similarity(q, p.alt_norm)) as sim
      from core.osm_places p
      where (p.name_norm like '%' || q || '%' or p.alt_norm like '%' || q || '%'
         or q operator(extensions.<%) p.name_norm or q operator(extensions.<%) p.alt_norm)
        and not exists (select 1 from core.osm_place_hidden h where h.osm_id = p.id)
      union all
      select c.id::text, c.name, c.name_norm, c.category, c.location, null::text, 'community'::text,
        extensions.word_similarity(q, c.name_norm)
      from core.community_places c
      where not c.hidden
        and (c.name_norm like '%' || q || '%' or q operator(extensions.<%) c.name_norm)
    )
    select h.id, h.name, h.category,
      nullif(concat_ws(', ', initcap(replace(h.category, '_', ' ')), h.town), ''),
      extensions.st_y(h.location::extensions.geometry), extensions.st_x(h.location::extensions.geometry),
      case when here is null then null else extensions.st_distance(h.location, here)::int end,
      h.src
    from hits h
    where exists (
      select 1 from core.service_areas a
      where a.is_active and extensions.st_covers(a.area, h.location)
    )
      and (select count(*) from core.place_reports r
           where r.open and r.source = h.src and r.place_id = h.id) < 3
    order by (h.name_norm = q) desc,
      (h.name_norm like q || '%') desc,
      round(h.sim::numeric, 1) desc,
      case when here is null then 0 else extensions.st_distance(h.location, here) end,
      h.name
    limit lim;
end;
$$;
