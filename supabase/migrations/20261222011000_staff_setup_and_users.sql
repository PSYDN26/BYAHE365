-- Staff set-up with a one-time code, and user management for super admins
-- (Sherwin, Dec 22 2026). No email is sent (free): the code is shown once to
-- whoever makes it (a super admin, or the project owner in the SQL editor for
-- the first super admin). The staff member enters email + code on the web
-- and chooses their own password (Edge Function staff-setup).

create table core.staff_invites (
  id uuid primary key default gen_random_uuid(),
  email text not null check (email = lower(btrim(email)) and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  role core.app_role not null check (role in ('csr', 'admin_manager', 'admin_executive', 'super_admin')),
  code_hash text not null,
  attempts smallint not null default 0,
  expires_at timestamptz not null default now() + interval '24 hours',
  used_at timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create unique index staff_invites_open_email on core.staff_invites (email) where used_at is null;

alter table core.staff_invites enable row level security;
-- No policies: only SQL functions below touch it.
grant all on core.staff_invites to service_role;

create or replace function core.staff_code_hash(p_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select encode(extensions.digest(upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'sha256'), 'hex')
$$;

revoke all on function core.staff_code_hash(text) from public, anon, authenticated;

-- Makes a one-time set-up code (10 letters/digits, 24 hours) for a staff
-- email. Super admin, or the project owner in the SQL editor (no session).
-- A new code replaces an unused older one. Returns the code ONCE.
create or replace function core.create_staff_invite(p_email text, p_role core.app_role)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  raw bytea := extensions.gen_random_bytes(10);
  code text := '';
  em text := lower(btrim(coalesce(p_email, '')));
  i int;
begin
  if uid is null then
    if session_user not in ('postgres', 'supabase_admin') and current_setting('role', true) is distinct from 'service_role' then
      raise exception 'not_allowed' using errcode = '42501';
    end if;
  else
    perform core.require_staff(4);
  end if;
  if p_role not in ('csr', 'admin_manager', 'admin_executive', 'super_admin') then
    raise exception 'bad_role' using errcode = '22023';
  end if;
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'bad_email' using errcode = '22023';
  end if;
  for i in 0..9 loop
    code := code || substr(alphabet, (get_byte(raw, i) % length(alphabet)) + 1, 1);
  end loop;
  delete from core.staff_invites where email = em and used_at is null;
  insert into core.staff_invites (email, role, code_hash, created_by)
  values (em, p_role, core.staff_code_hash(code), uid);
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (uid, 'staff.invite', 'email', em, jsonb_build_object('role', p_role));
  return substr(code, 1, 5) || '-' || substr(code, 6, 5);
end;
$$;

revoke all on function core.create_staff_invite(text, core.app_role) from public, anon;
grant execute on function core.create_staff_invite(text, core.app_role) to authenticated, service_role;

-- Edge Function only: checks the code (5 tries per code). Returns the
-- invite id and role, or a reason. Does not use it up.
create or replace function core.check_staff_invite(p_email text, p_code text)
returns table (invite_id uuid, role core.app_role, reason text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  inv core.staff_invites;
begin
  select * into inv from core.staff_invites
  where email = lower(btrim(coalesce(p_email, ''))) and used_at is null
  for update;
  if not found or inv.expires_at <= now() then
    return query select null::uuid, null::core.app_role, 'no_invite'::text;
    return;
  end if;
  if inv.attempts >= 5 then
    return query select null::uuid, null::core.app_role, 'too_many_tries'::text;
    return;
  end if;
  if inv.code_hash <> core.staff_code_hash(p_code) then
    update core.staff_invites set attempts = attempts + 1 where id = inv.id;
    return query select null::uuid, null::core.app_role, 'wrong_code'::text;
    return;
  end if;
  return query select inv.id, inv.role, null::text;
end;
$$;

revoke all on function core.check_staff_invite(text, text) from public, anon, authenticated;
grant execute on function core.check_staff_invite(text, text) to service_role;

-- Edge Function only: gives the staff role (staff numbers stay separate),
-- uses the invite up and signs out the person's other sessions.
create or replace function core.finish_staff_invite(p_invite uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  inv core.staff_invites;
begin
  select * into inv from core.staff_invites where id = p_invite and used_at is null for update;
  if not found then
    raise exception 'no_invite' using errcode = 'P0002';
  end if;
  if exists (select 1 from core.account_roles where user_id = p_user and role <> 'customer') then
    raise exception 'partner_roles_in_use' using errcode = '42501';
  end if;
  delete from core.account_roles where user_id = p_user;
  update core.profiles set role = inv.role, status = 'active' where id = p_user;
  update core.staff_invites set used_at = now() where id = inv.id;
  delete from auth.sessions where user_id = p_user;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_user, 'staff.setup', 'profile', p_user::text, jsonb_build_object('role', inv.role, 'invite', inv.id));
end;
$$;

revoke all on function core.finish_staff_invite(uuid, uuid) from public, anon, authenticated;
grant execute on function core.finish_staff_invite(uuid, uuid) to service_role;

-- Existing auth user for an email (Edge Function only).
create or replace function core.auth_user_by_email(p_email text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id from auth.users where lower(email) = lower(btrim(p_email)) limit 1
$$;

revoke all on function core.auth_user_by_email(text) from public, anon, authenticated;
grant execute on function core.auth_user_by_email(text) to service_role;

-- ------------------------------------------------------------ user management (super admin)
create or replace function core.admin_users(p_query text default null, p_filter text default null,
  p_limit int default 50, p_offset int default 0)
returns table (id uuid, public_id text, display_name text, phone text, email text,
  role core.app_role, status core.account_status, roles jsonb,
  created_at timestamptz, last_sign_in_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  q text := nullif(btrim(coalesce(p_query, '')), '');
  digits text := regexp_replace(coalesce(p_query, ''), '\D', '', 'g');
begin
  perform core.require_staff(4);
  return query
    select p.id, p.public_id, p.display_name, p.phone, u.email::text, p.role, p.status,
      coalesce(core.roles_json(p.id), '{}'::jsonb), p.created_at, u.last_sign_in_at
    from core.profiles p
    left join auth.users u on u.id = p.id
    where (q is null
        or p.public_id ilike q
        or p.display_name ilike '%' || q || '%'
        or u.email ilike '%' || q || '%'
        or (length(digits) >= 4 and p.phone like '%' || right(digits, 10) || '%'))
      and (p_filter is null
        or (p_filter = 'staff' and p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin'))
        or (p_filter = 'suspended' and p.status = 'suspended')
        or (p_filter in ('customer', 'delivery_rider', 'merchant')
            and exists (select 1 from core.account_roles r where r.user_id = p.id and r.role::text = p_filter))
        or (p_filter = 'pending' and exists (select 1 from core.account_roles r
            where r.user_id = p.id and r.status = 'pending_review')))
      and p.status <> 'deleted'
    order by p.created_at desc
    limit least(greatest(coalesce(p_limit, 50), 1), 200) offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

revoke all on function core.admin_users(text, text, int, int) from public, anon;
grant execute on function core.admin_users(text, text, int, int) to authenticated;

-- Signs a person out of every device (their refresh tokens stop working;
-- an access token lasts at most 1 hour, and server checks still see a
-- suspended account at once).
create or replace function core.admin_sign_out_user(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(4);
  if p_user = (select auth.uid()) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  delete from auth.sessions where user_id = p_user;
  perform core.audit('account.sign_out_all', 'profile', p_user::text, '{}'::jsonb);
end;
$$;

revoke all on function core.admin_sign_out_user(uuid) from public, anon;
grant execute on function core.admin_sign_out_user(uuid) to authenticated;

-- Recent audit entries, optionally for one person (as actor or target).
create or replace function core.admin_audit(p_user uuid default null, p_limit int default 50)
returns table (at timestamptz, actor_public_id text, action text, target_type text,
  target_id text, detail jsonb)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(4);
  return query
    select a.at, p.public_id, a.action, a.target_type, a.target_id, a.detail
    from core.audit_log a
    left join core.profiles p on p.id = a.actor_id
    where p_user is null or a.actor_id = p_user or a.target_id = p_user::text
    order by a.at desc, a.id desc
    limit least(greatest(coalesce(p_limit, 50), 1), 200);
end;
$$;

revoke all on function core.admin_audit(uuid, int) from public, anon;
grant execute on function core.admin_audit(uuid, int) to authenticated;

-- Suspending signs the person out everywhere too.
create or replace function core.profiles_sign_out_on_hold()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status in ('suspended', 'deleted') and old.status is distinct from new.status then
    delete from auth.sessions where user_id = new.id;
  end if;
  return new;
end;
$$;

revoke all on function core.profiles_sign_out_on_hold() from public, anon, authenticated;

create trigger profiles_sign_out_on_hold
  after update of status on core.profiles
  for each row execute function core.profiles_sign_out_on_hold();
