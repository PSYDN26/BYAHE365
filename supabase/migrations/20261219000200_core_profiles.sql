-- M1 step 2: one profile and ONE role per account (D4, no persona switching).

create type core.app_role as enum (
  'customer',
  'rider',
  'merchant_owner',
  'merchant_pos',
  'merchant_foh',
  'admin',
  'csr'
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

-- New auth user -> profile. The role is ALWAYS 'customer' here: app metadata
-- from sign-up is not trusted. Partners get their role from an admin action.
create or replace function core.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into core.profiles (id, phone)
  values (
    new.id,
    case when new.phone is null or new.phone = '' then null
         else '+' || ltrim(new.phone, '+') end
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
