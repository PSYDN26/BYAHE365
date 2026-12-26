-- Phase 3: guest browsing, store setup, store photos (D25 WebP uploads),
-- live order updates and the 30-minute deposit timeout (D27).

-- Guests may look at live stores and menus before they sign in (store rule:
-- do not force sign-in for features that do not need an account).
grant usage on schema food to anon;

-- ------------------------------------------------------------ store setup
-- One store per merchant account for the MVP. A new store waits for admin review.
create unique index stores_one_per_owner_idx on food.stores (owner_id);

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

-- --------------------------------------------------------- store photos
-- Public bucket: logos, covers and menu photos. Path: <store_id>/<name>.webp
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 2097152, array['image/webp', 'image/jpeg'])
on conflict (id) do nothing;

create or replace function food.owns_media_path(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when (storage.foldername(p_name))[1] ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then food.owns_store(((storage.foldername(p_name))[1])::uuid)
    else false
  end
$$;

revoke all on function food.owns_media_path(text) from public, anon;
grant execute on function food.owns_media_path(text) to authenticated;

create policy media_owner_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and food.owns_media_path(name));
create policy media_owner_update on storage.objects for update to authenticated
  using (bucket_id = 'media' and food.owns_media_path(name));
create policy media_owner_delete on storage.objects for delete to authenticated
  using (bucket_id = 'media' and food.owns_media_path(name));

-- ------------------------------------------------------ live order updates
-- Realtime sends row changes only to people who can read the row (RLS).
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table food.orders, food.order_events;
  end if;
end;
$$;

-- --------------------------------------------------- deposit timeout (D27)
-- An order that waits for a deposit for 30 minutes is cancelled by the system.
create or replace function food.expire_deposits()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  with gone as (
    update food.orders
    set status = 'cancelled', version = version + 1
    where status = 'awaiting_deposit' and placed_at < now() - interval '30 minutes'
    returning id
  )
  insert into food.order_events (order_id, from_status, to_status, actor, note)
  select id, 'awaiting_deposit', 'cancelled', 'system', 'No deposit after 30 minutes.' from gone;
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function food.expire_deposits() from public, anon, authenticated;
grant execute on function food.expire_deposits() to service_role;

select cron.schedule('expire-deposits', '* * * * *', $$select food.expire_deposits()$$);
