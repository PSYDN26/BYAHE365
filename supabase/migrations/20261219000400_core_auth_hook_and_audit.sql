-- M1 step 4: role in the access token, audit log, account deletion.

-- 1) Custom access token hook: puts the role and status in every JWT, so
--    apps can route by role without reading tables, and RLS can check
--    (auth.jwt() ->> 'app_role'). Enable it in Supabase:
--    Authentication -> Hooks -> Customize Access Token -> core.custom_access_token_hook
create or replace function core.custom_access_token_hook(event jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  claims jsonb := coalesce(event -> 'claims', '{}'::jsonb);
  p record;
begin
  select role, status, public_id into p
  from core.profiles
  where id = (event ->> 'user_id')::uuid;

  if found then
    claims := claims
      || jsonb_build_object('app_role', p.role::text)
      || jsonb_build_object('app_status', p.status::text)
      || jsonb_build_object('public_id', p.public_id);
  else
    claims := claims
      || jsonb_build_object('app_role', null)
      || jsonb_build_object('app_status', null);
  end if;

  return jsonb_set(event, '{claims}', claims);
end;
$$;

grant usage on schema core to supabase_auth_admin;
grant execute on function core.custom_access_token_hook(jsonb) to supabase_auth_admin;
revoke execute on function core.custom_access_token_hook(jsonb) from public, anon, authenticated;
grant select on core.profiles to supabase_auth_admin;

create policy profiles_select_auth_admin on core.profiles
  for select to supabase_auth_admin
  using (true);

-- 2) Audit log: append-only record of sensitive actions.
create table core.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor_id uuid references auth.users (id) on delete set null,
  action text not null check (char_length(action) between 1 and 80),
  target_type text,
  target_id text,
  detail jsonb not null default '{}'::jsonb
);

create index audit_log_actor_at_idx on core.audit_log (actor_id, at desc);
create index audit_log_target_idx on core.audit_log (target_type, target_id);

alter table core.audit_log enable row level security;
-- No policies for apps. Service role writes; admin screens read through
-- Edge Functions that check the admin role.
grant select, insert on core.audit_log to service_role;

create or replace function core.audit_log_block_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_log is append-only' using errcode = '42501';
end;
$$;

create trigger audit_log_no_update
  before update or delete on core.audit_log
  for each row execute function core.audit_log_block_change();

-- 3) Account deletion (Apple 5.1.1(v) and Google Play need in-app deletion).
--    The Edge Function "account-delete" calls this, then deletes the auth
--    user. Personal data is cleared now; order records keep only the
--    anonymous id for tax and dispute rules (see 08 Privacy Manual).
create or replace function core.delete_account(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update core.profiles
  set status = 'deleted',
      display_name = null,
      phone = null
  where id = p_user_id;

  insert into core.audit_log (actor_id, action, target_type, target_id)
  values (p_user_id, 'account.delete', 'profile', p_user_id::text);
end;
$$;

revoke all on function core.delete_account(uuid) from public, anon, authenticated;
grant execute on function core.delete_account(uuid) to service_role;
