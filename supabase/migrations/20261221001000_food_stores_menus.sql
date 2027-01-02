-- Phase 3: stores, opening hours, admin store categories (D26), menus.
-- Reads are open to everyone for LIVE stores. Writes by the store owner go
-- through RLS checks here (menu editing is low risk and has no money effect);
-- order and money changes go through SQL functions only.

create type food.store_kind as enum ('restaurant', 'pasalubong');
create type food.store_status as enum ('draft', 'pending_review', 'live', 'paused');
create type food.deposit_kind as enum ('percent', 'fixed');

create table food.stores (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete restrict,
  kind food.store_kind not null default 'restaurant',
  status food.store_status not null default 'draft',
  name text not null check (char_length(name) between 2 and 80),
  description text check (char_length(description) <= 500),
  phone text check (phone ~ '^\+639[0-9]{9}$'),
  barangay_code text not null references core.psgc (code),
  street text not null check (char_length(street) between 3 and 160),
  location extensions.geography(point, 4326) not null,
  lat double precision generated always as (extensions.st_y(location::extensions.geometry)) stored,
  lng double precision generated always as (extensions.st_x(location::extensions.geometry)) stored,
  logo_path text,
  cover_path text,
  -- Owner can pause taking orders at any time (busy kitchen).
  accepting_orders boolean not null default true,
  prep_minutes smallint not null default 20 check (prep_minutes between 5 and 120),
  -- Large-order deposit (D27): orders with items total >= threshold need a deposit.
  deposit_threshold_centavos int check (deposit_threshold_centavos > 0),
  deposit_kind food.deposit_kind,
  deposit_value int check (deposit_value > 0),
  rating_avg numeric(2, 1),
  rating_count int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (deposit_threshold_centavos is null and deposit_kind is null and deposit_value is null)
    or (deposit_threshold_centavos is not null and deposit_kind is not null and deposit_value is not null
        and (deposit_kind <> 'percent' or deposit_value <= 100))
  )
);

create index stores_owner_idx on food.stores (owner_id);
create index stores_live_idx on food.stores (kind) where status = 'live';
create index stores_location_idx on food.stores using gist (location);
create index stores_name_trgm_idx on food.stores using gin (name extensions.gin_trgm_ops);

create trigger stores_set_updated_at
  before update on food.stores
  for each row execute function core.set_updated_at();

-- Opening hours per weekday (0 = Sunday, Manila time). Several rows a day allowed.
create table food.store_hours (
  store_id uuid not null references food.stores (id) on delete cascade,
  weekday smallint not null check (weekday between 0 and 6),
  opens time not null,
  closes time not null check (closes > opens),
  primary key (store_id, weekday, opens)
);

-- Admin-managed store categories (D26), up to 3 per store.
create table food.store_categories (
  id smallint generated always as identity primary key,
  name text not null unique check (char_length(name) between 2 and 40),
  icon text,
  sort smallint not null default 0,
  is_active boolean not null default true
);

create table food.store_category_links (
  store_id uuid not null references food.stores (id) on delete cascade,
  category_id smallint not null references food.store_categories (id) on delete cascade,
  primary key (store_id, category_id)
);

create or replace function food.store_category_limit()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select count(*) from food.store_category_links where store_id = new.store_id) >= 3 then
    raise exception 'store_category_limit' using errcode = '23514', hint = 'Up to 3 categories per store.';
  end if;
  return new;
end;
$$;

create trigger store_category_links_limit
  before insert on food.store_category_links
  for each row execute function food.store_category_limit();

insert into food.store_categories (name, icon, sort) values
  ('Filipino', 'bowl', 1), ('Fast food', 'burger', 2), ('Grill and inasal', 'fire', 3),
  ('Coffee and drinks', 'mug', 4), ('Bakery and desserts', 'cake', 5), ('Pasalubong', 'gift', 6);

-- Menu
create table food.menu_categories (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references food.stores (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  sort smallint not null default 0
);

create index menu_categories_store_idx on food.menu_categories (store_id, sort);

create table food.menu_items (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references food.stores (id) on delete cascade,
  category_id uuid references food.menu_categories (id) on delete set null,
  name text not null check (char_length(name) between 1 and 80),
  description text check (char_length(description) <= 300),
  price_centavos int not null check (price_centavos between 100 and 10000000),
  photo_path text,
  is_available boolean not null default true,
  sort smallint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index menu_items_store_idx on food.menu_items (store_id, category_id, sort);

create trigger menu_items_set_updated_at
  before update on food.menu_items
  for each row execute function core.set_updated_at();

-- Is the store open right now (Manila time)?
create or replace function food.store_is_open(p_store_id uuid, p_at timestamptz default now())
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
    from food.stores s
    join food.store_hours h on h.store_id = s.id
    where s.id = p_store_id
      and s.status = 'live'
      and s.accepting_orders
      and h.weekday = extract(dow from (p_at at time zone 'Asia/Manila'))::smallint
      and (p_at at time zone 'Asia/Manila')::time >= h.opens
      and (p_at at time zone 'Asia/Manila')::time < h.closes
  );
$$;

grant execute on function food.store_is_open(uuid, timestamptz) to anon, authenticated, service_role;

-- Owner check used by policies.
create or replace function food.owns_store(p_store_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from food.stores s
    join core.profiles p on p.id = s.owner_id
    where s.id = p_store_id and s.owner_id = (select auth.uid())
      and p.role = 'merchant' and p.status = 'active'
  );
$$;

revoke all on function food.owns_store(uuid) from public, anon;
grant execute on function food.owns_store(uuid) to authenticated;

-- RLS
alter table food.stores enable row level security;
alter table food.store_hours enable row level security;
alter table food.store_categories enable row level security;
alter table food.store_category_links enable row level security;
alter table food.menu_categories enable row level security;
alter table food.menu_items enable row level security;

create policy stores_read on food.stores for select to anon, authenticated
  using (status = 'live' or owner_id = (select auth.uid()));
-- Owners edit store details; status and owner stay server-side (column grants).
create policy stores_owner_update on food.stores for update to authenticated
  using (food.owns_store(id)) with check (food.owns_store(id));

create policy store_hours_read on food.store_hours for select to anon, authenticated using (true);
create policy store_hours_owner_write on food.store_hours for all to authenticated
  using (food.owns_store(store_id)) with check (food.owns_store(store_id));

create policy store_categories_read on food.store_categories for select to anon, authenticated using (is_active);
create policy store_category_links_read on food.store_category_links for select to anon, authenticated using (true);
create policy store_category_links_owner on food.store_category_links for all to authenticated
  using (food.owns_store(store_id)) with check (food.owns_store(store_id));

create policy menu_categories_read on food.menu_categories for select to anon, authenticated using (true);
create policy menu_categories_owner on food.menu_categories for all to authenticated
  using (food.owns_store(store_id)) with check (food.owns_store(store_id));

create policy menu_items_read on food.menu_items for select to anon, authenticated using (true);
create policy menu_items_owner on food.menu_items for all to authenticated
  using (food.owns_store(store_id)) with check (food.owns_store(store_id));

grant select on food.stores, food.store_hours, food.store_categories, food.store_category_links,
  food.menu_categories, food.menu_items to anon, authenticated;
grant update (name, description, phone, logo_path, cover_path, accepting_orders, prep_minutes,
  deposit_threshold_centavos, deposit_kind, deposit_value) on food.stores to authenticated;
grant insert, update, delete on food.store_hours, food.store_category_links,
  food.menu_categories, food.menu_items to authenticated;
grant all on all tables in schema food to service_role;
