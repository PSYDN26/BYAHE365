-- B365-095 One login per account in each app (Sherwin, 2026-12-30, D60): one
-- customer, one rider and one merchant login at a time. The newest sign-in
-- stays; the older one is logged out. Staff are not limited.
--
-- "Login" = the Supabase session (claim session_id), so it is the same after a
-- restart of the app and new after every sign-in. The same person can still use
-- the Customer app and the Rider app together: each app has its own row.

create table core.app_logins (
  user_id uuid not null references auth.users (id) on delete cascade,
  app text not null check (app in ('customer', 'partner', 'web')),
  session_id uuid not null,
  claimed_at timestamptz not null default now(),
  -- This login replaced another one that was still open.
  moved boolean not null default false,
  primary key (user_id, app)
);
comment on table core.app_logins is 'The one login each account may have in each app. Written only by core.claim_app_login.';
alter table core.app_logins enable row level security;
revoke all on core.app_logins from public, anon, authenticated;

-- Logins that were replaced. An access token lives up to 1 hour after its
-- session is gone, so core.check_login refuses these until then. Kept longer to
-- tell the old phone why it was logged out.
create table core.ended_logins (
  session_id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  ended_at timestamptz not null default now()
);
create index ended_logins_user_idx on core.ended_logins (user_id);
alter table core.ended_logins enable row level security;
revoke all on core.ended_logins from public, anon, authenticated;

insert into core.test_wipe_tables (name, emptied) values
  ('core.app_logins', true), ('core.ended_logins', true);

select cron.schedule('purge-ended-logins', '41 3 * * *',
  $$delete from core.ended_logins where ended_at < now() - interval '60 days'$$);

create function core.my_login_id()
returns uuid language sql stable set search_path = '' as $$
  select nullif(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'session_id', '')::uuid
$$;
revoke all on function core.my_login_id() from public, anon, authenticated;

-- Alerts go only to the login that holds the app, so a token knows its login.
alter table core.device_tokens add column session_id uuid;

create or replace function core.register_device(p_token text, p_platform text, p_app text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'no_session' using errcode = '42501';
  end if;
  insert into core.device_tokens (token, user_id, platform, app, session_id)
  values (p_token, (select auth.uid()), p_platform, p_app, core.my_login_id())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, app = excluded.app,
      session_id = excluded.session_id, updated_at = now();
  -- Keep at most 5 devices per person.
  delete from core.device_tokens
  where user_id = (select auth.uid()) and token not in (
    select token from core.device_tokens where user_id = (select auth.uid())
    order by updated_at desc limit 5
  );
end;
$$;

-- The app calls this after every sign-in and every start. Answers:
--   kept  = this login holds the app
--   moved = it holds the app, and another phone was logged out for it
--   ended = a newer login holds the app: log out here
-- The newest SIGN-IN wins, not the last call, so two phones never throw each
-- other out in turns.
create function core.claim_app_login(p_app text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  mine uuid := core.my_login_id();
  my_start timestamptz;
  held core.app_logins;
  held_start timestamptz;
begin
  if me is null then
    raise exception 'no_session' using errcode = '42501';
  end if;
  if p_app is null or p_app not in ('customer', 'partner', 'web') then
    raise exception 'bad_app' using errcode = '22023';
  end if;
  if mine is null or (p_app = 'web' and exists (select 1 from core.profiles
      where id = me and role in ('csr', 'admin_manager', 'admin_executive', 'super_admin'))) then
    return 'kept';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('app_login:' || me || ':' || p_app, 0));
  select created_at into my_start from auth.sessions where id = mine and user_id = me;
  if not found then
    return 'ended';
  end if;
  select * into held from core.app_logins where user_id = me and app = p_app;
  if held.session_id = mine then
    -- Asked twice around one sign-in: both answers say that it moved.
    return case when held.moved and held.claimed_at > now() - interval '1 minute' then 'moved' else 'kept' end;
  end if;
  -- No row here = the other phone logged out by itself.
  select created_at into held_start from auth.sessions where id = held.session_id;
  if held_start > my_start then
    insert into core.ended_logins (session_id, user_id) values (mine, me) on conflict do nothing;
    delete from auth.sessions where id = mine;
    return 'ended';
  end if;

  insert into core.app_logins (user_id, app, session_id, moved)
  values (me, p_app, mine, held_start is not null)
  on conflict (user_id, app) do update
    set session_id = excluded.session_id, claimed_at = now(), moved = excluded.moved;
  delete from core.device_tokens
  where user_id = me and app = p_app and session_id is distinct from mine;
  if p_app = 'web' then
    -- The old device no longer holds POS, front of house or one phone.
    delete from food.store_devices d using food.stores s
    where s.id = d.store_id and s.owner_id = me;
  end if;
  if held_start is null then
    return 'kept';
  end if;
  insert into core.ended_logins (session_id, user_id) values (held.session_id, me) on conflict do nothing;
  delete from auth.sessions where id = held.session_id;
  perform core.audit('login.moved', 'profile', me::text, jsonb_build_object('app', p_app));
  return 'moved';
end;
$$;
revoke all on function core.claim_app_login(text) from public, anon;
grant execute on function core.claim_app_login(text) to authenticated;

-- When a login was replaced; null when it ended in another way. The app asks
-- after it was logged out, so it has no session: the id is a random secret that
-- only that phone knows.
create function core.login_ended_at(p_login uuid)
returns timestamptz language sql stable security definer set search_path = '' as $$
  select ended_at from core.ended_logins where session_id = p_login
$$;
revoke all on function core.login_ended_at(uuid) from public;
grant execute on function core.login_ended_at(uuid) to anon, authenticated;

-- PostgREST runs this before every request: a replaced login is refused at
-- once, not only when its token runs out. One look-up on a primary key.
create function core.check_login()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if exists (select 1 from core.ended_logins where session_id = core.my_login_id()) then
    raise sqlstate 'PT401' using message = 'login_ended',
      detail = 'This account was opened on another phone.';
  end if;
end;
$$;
revoke all on function core.check_login() from public;
grant execute on function core.check_login() to anon, authenticated, service_role;

alter role authenticator set pgrst.db_pre_request = 'core.check_login';
notify pgrst, 'reload config';

-- A store device asks for its mode right after sign-in, maybe before the app
-- claimed its login. Claim first, so the old device never shows as "in use".
alter function food.claim_store_mode(text, uuid, text, boolean) rename to claim_store_mode_here;
revoke all on function food.claim_store_mode_here(text, uuid, text, boolean) from public, anon, authenticated;
create function food.claim_store_mode(p_mode text, p_device uuid, p_label text, p_take_over boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform core.claim_app_login('web');
  return food.claim_store_mode_here(p_mode, p_device, p_label, p_take_over);
end;
$$;
revoke all on function food.claim_store_mode(text, uuid, text, boolean) from public, anon;
grant execute on function food.claim_store_mode(text, uuid, text, boolean) to authenticated;
