-- M8 + Phase 1 task 5: PSGC places and saved addresses.

-- PSGC = Philippine Standard Geographic Code (PSA). One table, all levels.
create type core.psgc_level as enum ('region', 'province', 'city', 'municipality', 'barangay');

create table core.psgc (
  code text primary key check (code ~ '^[0-9]{9,10}$'),
  name text not null,
  level core.psgc_level not null,
  parent_code text references core.psgc (code),
  -- True where Byahe365 serves (pilot: Calapan City first).
  in_service boolean not null default false
);

create index psgc_parent_idx on core.psgc (parent_code);
create index psgc_name_trgm_idx on core.psgc using gin (name extensions.gin_trgm_ops);

alter table core.psgc enable row level security;
create policy psgc_read_all on core.psgc for select to anon, authenticated using (true);
grant select on core.psgc to anon, authenticated;
grant all on core.psgc to service_role;

-- Saved addresses. Owners manage their own rows directly (low risk);
-- order placement copies the address, so later edits never change an order.
create type core.address_label as enum ('home', 'work', 'other');

create table core.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  label core.address_label not null default 'home',
  barangay_code text not null references core.psgc (code),
  street text not null check (char_length(street) between 3 and 160),
  landmark text check (char_length(landmark) <= 160),
  -- Map pin (WGS84). Required before the address can be used for an order.
  location extensions.geography(point, 4326),
  -- Plain numbers for the apps (PostgREST returns geography as hex).
  lat double precision generated always as (extensions.st_y(location::extensions.geometry)) stored,
  lng double precision generated always as (extensions.st_x(location::extensions.geometry)) stored,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index addresses_user_idx on core.addresses (user_id);
create unique index addresses_one_default_idx on core.addresses (user_id) where is_default;

create trigger addresses_set_updated_at
  before update on core.addresses
  for each row execute function core.set_updated_at();

-- Rules: at most 10 addresses; barangay must be a barangay; owner cannot move a row to another user.
create or replace function core.addresses_check()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select level from core.psgc where code = new.barangay_code) is distinct from 'barangay' then
    raise exception 'barangay_code must be a barangay' using errcode = '23514';
  end if;
  if tg_op = 'INSERT' and (select count(*) from core.addresses where user_id = new.user_id) >= 10 then
    raise exception 'address_limit' using errcode = '23514', hint = 'Up to 10 saved addresses.';
  end if;
  if tg_op = 'UPDATE' and new.user_id <> old.user_id then
    raise exception 'cannot change owner' using errcode = '42501';
  end if;
  -- Setting a new default clears the old one.
  if new.is_default then
    update core.addresses set is_default = false
    where user_id = new.user_id and id <> new.id and is_default;
  end if;
  return new;
end;
$$;

create trigger addresses_check
  before insert or update on core.addresses
  for each row execute function core.addresses_check();

alter table core.addresses enable row level security;

create policy addresses_owner_select on core.addresses
  for select to authenticated using (user_id = (select auth.uid()));
create policy addresses_owner_insert on core.addresses
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy addresses_owner_update on core.addresses
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy addresses_owner_delete on core.addresses
  for delete to authenticated using (user_id = (select auth.uid()));

grant select, insert, update, delete on core.addresses to authenticated;
grant all on core.addresses to service_role;

-- Profile edits by the owner (name only). Role and status stay server-side.
create or replace function core.update_my_profile(p_display_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  clean text := nullif(btrim(p_display_name), '');
begin
  if clean is null or char_length(clean) > 80 then
    raise exception 'invalid_name' using errcode = '22023';
  end if;
  update core.profiles set display_name = clean where id = (select auth.uid());
end;
$$;

revoke all on function core.update_my_profile(text) from public, anon;
grant execute on function core.update_my_profile(text) to authenticated;
