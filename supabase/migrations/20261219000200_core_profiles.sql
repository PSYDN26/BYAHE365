-- M1 step 2: one profile and ONE role per account (D4, no persona switching).

-- Roles from "Accounts and roles". Merchant POS / FOH / One-phone are device
-- MODES of one merchant account (D30), not roles.
create type core.app_role as enum (
  'customer',
  'delivery_rider',
  'merchant',
  'csr',
  'admin_manager',
  'admin_executive',
  'super_admin'
);

create type core.account_status as enum ('active', 'pending_review', 'suspended', 'deleted');

-- Shared trigger: keep updated_at current.
create or replace function core.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Public id shown to users and support, e.g. BYAHE-7K2Q9M.
-- No 0/O/1/I so people can read it over the phone.
create or replace function core.new_public_id()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  bytes bytea := extensions.gen_random_bytes(6);
  result text := 'BYAHE-';
begin
  for i in 0..5 loop
    result := result || substr(alphabet, (get_byte(bytes, i) % 32) + 1, 1);
  end loop;
  return result;
end;
$$;

create table core.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  public_id text not null unique default core.new_public_id(),
  role core.app_role not null default 'customer',
  status core.account_status not null default 'active',
  display_name text check (char_length(display_name) between 1 and 80),
  phone text unique check (phone ~ '^\+639[0-9]{9}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table core.profiles is 'One row per account. Role is set by the server only, never by the app.';

create trigger profiles_set_updated_at
  before update on core.profiles
  for each row execute function core.set_updated_at();

alter table core.profiles enable row level security;

-- Users can read their own profile. All writes go through SQL functions
-- called by Edge Functions (service role), so there is no update policy.
create policy profiles_select_own on core.profiles
  for select to authenticated
  using (id = (select auth.uid()));

grant select on core.profiles to authenticated;
grant all on core.profiles to service_role;

-- New auth user -> profile.
-- The app may ask for a PARTNER sign-up with user metadata
-- {"signup_as": "delivery_rider" | "merchant"}. That only creates a
-- 'pending_review' account, which can do nothing until an admin approves it.
-- Any other value (for example 'super_admin') falls back to 'customer'.
-- Staff roles are never set here.
create or replace function core.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  wanted text := new.raw_user_meta_data ->> 'signup_as';
  chosen core.app_role := 'customer';
  first_status core.account_status := 'active';
  name text := nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '');
begin
  if wanted in ('delivery_rider', 'merchant') then
    chosen := wanted::core.app_role;
    first_status := 'pending_review';
  end if;

  insert into core.profiles (id, phone, role, status, display_name)
  values (
    new.id,
    case when new.phone is null or new.phone = '' then null
         else '+' || ltrim(new.phone, '+') end,
    chosen,
    first_status,
    left(name, 80)
  );
  return new;
end;
$$;

revoke all on function core.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function core.handle_new_user();

-- Role check helper for RLS policies in later migrations.
create or replace function core.current_role()
returns core.app_role
language sql
stable
security definer
set search_path = ''
as $$
  select p.role
  from core.profiles p
  where p.id = (select auth.uid()) and p.status = 'active';
$$;

revoke all on function core.current_role() from public, anon;
grant execute on function core.current_role() to authenticated;
