-- Waiting page for riders and merchants whose application is pending
-- (Sherwin, Dec 22 2026): application status + local ads and infomercials,
-- managed by admins. Ad pictures are uploaded (WebP) to the public media
-- bucket under promo/. Infomercials are LINKS (YouTube, Facebook, Vimeo,
-- TikTok) to start: no video uploads, no hosting cost.

create or replace function core.promo_video_ok(p_url text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_url ~ '^https://(www\.|m\.)?(youtube\.com/(watch\?v=|shorts/|embed/|live/)|youtu\.be/|facebook\.com/|fb\.watch/|vimeo\.com/|tiktok\.com/)[A-Za-z0-9_./?=&%@:+-]{2,}$' and char_length(p_url) <= 300
$$;

create table core.promos (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('ad', 'infomercial')),
  title text not null check (char_length(btrim(title)) between 2 and 80),
  body text check (char_length(body) <= 300),
  photo_path text check (photo_path is null or photo_path ~ '^promo/[0-9a-f-]{36}\.(webp|jpg)$'),
  video_url text check (video_url is null or core.promo_video_ok(video_url)),
  link_url text check (link_url is null or (link_url ~ '^https://[^\s]{4,}$' and char_length(link_url) <= 300)),
  audience core.app_role[] not null default array['delivery_rider', 'merchant']::core.app_role[]
    check (cardinality(audience) > 0 and audience <@ array['delivery_rider', 'merchant']::core.app_role[]),
  area_id smallint references core.service_areas (id) on delete set null,
  sort smallint not null default 0,
  is_active boolean not null default true,
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at),
  check (kind <> 'ad' or photo_path is not null),
  check (kind <> 'infomercial' or video_url is not null)
);

comment on table core.promos is 'Ads and infomercial links on the partner waiting page. Staff level 2+ write.';

create trigger promos_set_updated_at
  before update on core.promos
  for each row execute function core.set_updated_at();

-- Every change is in the audit log.
create or replace function core.promos_audit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values ((select auth.uid()), 'promo.' || lower(tg_op), 'promo',
    coalesce(new.id, old.id)::text,
    jsonb_build_object('title', coalesce(new.title, old.title), 'kind', coalesce(new.kind, old.kind),
      'active', coalesce(new.is_active, old.is_active)));
  return coalesce(new, old);
end;
$$;

revoke all on function core.promos_audit() from public, anon, authenticated;

create trigger promos_audit
  after insert or update or delete on core.promos
  for each row execute function core.promos_audit();

alter table core.promos enable row level security;
create policy promos_staff on core.promos for all to authenticated
  using (core.staff_level() >= 2) with check (core.staff_level() >= 2);
grant select, insert, update, delete on core.promos to authenticated;
grant all on core.promos to service_role;

-- Promo pictures: public media bucket, promo/ folder, staff 2+.
create policy media_promo_staff_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = 'promo' and core.staff_level() >= 2);
create policy media_promo_staff_delete on storage.objects for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = 'promo' and core.staff_level() >= 2);

-- Ads and infomercials for the caller's pending application. Local first:
-- items for the area of the given point (or of the merchant's store),
-- then items for every area.
create or replace function core.waiting_promos(p_role core.app_role,
  p_lat double precision default null, p_lng double precision default null)
returns table (id uuid, kind text, title text, body text, photo_path text,
  video_url text, link_url text, local boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  pt extensions.geography;
begin
  if uid is null or p_role not in ('delivery_rider', 'merchant')
     or core.role_status(uid, p_role) is distinct from 'pending_review' then
    raise exception 'not_waiting' using errcode = '42501';
  end if;
  if p_lat between 4 and 22 and p_lng between 116 and 127 then
    pt := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  elsif p_role = 'merchant' then
    select s.location into pt from food.stores s where s.owner_id = uid order by s.created_at limit 1;
  end if;
  return query
    select p.id, p.kind, p.title, p.body, p.photo_path, p.video_url, p.link_url, p.area_id is not null
    from core.promos p
    left join core.service_areas a on a.id = p.area_id
    where p.is_active
      and (p.starts_at is null or p.starts_at <= now())
      and (p.ends_at is null or p.ends_at > now())
      and p_role = any(p.audience)
      and (p.area_id is null or (pt is not null and extensions.st_covers(a.area, pt)))
    order by (p.area_id is not null) desc, p.sort, p.created_at desc
    limit 20;
end;
$$;

revoke all on function core.waiting_promos(core.app_role, double precision, double precision) from public, anon;
grant execute on function core.waiting_promos(core.app_role, double precision, double precision) to authenticated;

-- Application status for the waiting page: required documents, latest
-- copy of each (status and reject reason) and, for merchants, the store.
create or replace function core.my_application(p_role core.app_role)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  st core.account_status;
begin
  if uid is null or p_role not in ('delivery_rider', 'merchant') then
    raise exception 'bad_role' using errcode = '22023';
  end if;
  st := core.role_status(uid, p_role);
  if st is null then
    raise exception 'no_application' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'role', p_role,
    'status', st,
    'required', to_jsonb(core.kyc_required_documents(p_role)),
    'documents', coalesce((
      select jsonb_agg(jsonb_build_object('type', d.doc_type, 'status', d.status, 'note', d.review_note)
        order by d.doc_type)
      from kyc_private.latest_evidence(uid, p_role) d), '[]'::jsonb),
    'store', case when p_role = 'merchant' then (
      select jsonb_build_object('name', s.name, 'status', s.status)
      from food.stores s where s.owner_id = uid order by s.created_at limit 1) end);
end;
$$;

revoke all on function core.my_application(core.app_role) from public, anon;
grant execute on function core.my_application(core.app_role) to authenticated;
