-- B365-079 How often a number made and deleted an account (Sherwin,
-- 2026-12-29). Staff see it on the person, in Identity reviews and in Bans.
--
-- * One line per event, with the DAY only and the same keyed hash of the number
--   as the bans. Never the number itself.
-- * user_id is set only while the account exists. It is cleared when the
--   account is erased, so the kept orders do not lead back to a number.
-- * An account counts when its number is confirmed by SMS. A sign-up that never
--   entered the code (somebody else's number) does not count.
-- * Kept while the number has an account, then 2 years after the last event.

create table core.number_events (
  id bigint generated always as identity primary key,
  phone_hash bytea not null,
  -- made; deleted = asked to delete; kept = took it back within the 30 days;
  -- erased = the 30 days are over.
  kind text not null check (kind in ('made', 'deleted', 'kept', 'erased')),
  scope text not null default 'account' check (scope in ('account', 'delivery_rider', 'merchant')),
  on_day date not null default (now() at time zone 'Asia/Manila')::date,
  user_id uuid references auth.users (id) on delete set null
);
comment on table core.number_events is 'Accounts made and deleted per number (keyed hash). Written only by triggers.';
create index number_events_hash_idx on core.number_events (phone_hash);
create index number_events_user_idx on core.number_events (user_id);
create unique index number_events_made_idx on core.number_events (user_id) where kind = 'made';
alter table core.number_events enable row level security;
revoke all on core.number_events from public, anon, authenticated;

-- What is already there. Accounts erased before today left no number.
insert into core.number_events (phone_hash, kind, scope, on_day, user_id)
select core.ban_key('phone', x.phone), x.kind, x.scope, (x.at at time zone 'Asia/Manila')::date, x.id
from (
  select p.id, p.phone, 'made' as kind, 'account' as scope, u.phone_confirmed_at as at
  from core.profiles p join auth.users u on u.id = p.id where u.phone_confirmed_at is not null
  union all
  select p.id, p.phone, 'deleted', d.scope, d.requested_at
  from core.account_deletions d join core.profiles p on p.id = d.user_id
  union all
  select p.id, p.phone, 'kept', d.scope, d.cancelled_at
  from core.account_deletions d join core.profiles p on p.id = d.user_id where d.cancelled_at is not null
) x
where x.phone is not null
order by x.at;

create or replace function core.log_number_made()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(new.phone, '') <> '' then
    insert into core.number_events (phone_hash, kind, user_id)
    values (core.ban_key('phone', '+' || ltrim(new.phone, '+')), 'made', new.id)
    on conflict do nothing;
  end if;
  return null;
end;
$$;
revoke all on function core.log_number_made() from public, anon, authenticated;
create trigger on_auth_user_number_made after insert on auth.users
  for each row when (new.phone_confirmed_at is not null) execute function core.log_number_made();
create trigger on_auth_user_number_confirmed after update of phone_confirmed_at on auth.users
  for each row when (old.phone_confirmed_at is null and new.phone_confirmed_at is not null)
  execute function core.log_number_made();

create or replace function core.log_number_deletion()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.erased_at is null and new.erased_at is not null then
    -- The number is already gone from the profile here. A role that was erased
    -- alone leaves the account, so only the whole account ends the link.
    if new.scope = 'account' then
      insert into core.number_events (phone_hash, kind)
      select distinct e.phone_hash, 'erased' from core.number_events e where e.user_id = new.user_id;
      update core.number_events set user_id = null where user_id = new.user_id;
    end if;
    return null;
  end if;
  insert into core.number_events (phone_hash, kind, scope, user_id)
  select core.ban_key('phone', p.phone), case when tg_op = 'INSERT' then 'deleted' else 'kept' end, new.scope, p.id
  from core.profiles p where p.id = new.user_id and p.phone is not null;
  return null;
end;
$$;
revoke all on function core.log_number_deletion() from public, anon, authenticated;
create trigger account_deletions_number_asked after insert on core.account_deletions
  for each row execute function core.log_number_deletion();
create trigger account_deletions_number_ended after update of cancelled_at, erased_at on core.account_deletions
  for each row when ((old.cancelled_at is null and new.cancelled_at is not null)
    or (old.erased_at is null and new.erased_at is not null))
  execute function core.log_number_deletion();

-- Staff who review people. By account, or by number (also one without an account).
create or replace function core.admin_number_history(p_user uuid default null, p_phone text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  h bytea[];
begin
  perform core.require_staff(1);
  if p_user is not null then
    select array_agg(core.ban_key('phone', p.phone)) into h from core.profiles p
    where p.id = p_user and p.phone is not null;
  elsif coalesce(p_phone, '') ~ '^\+639[0-9]{9}$' then
    h := array[core.ban_key('phone', p_phone)];
  else
    raise exception 'bad_phone' using errcode = '22023';
  end if;
  return (
    select jsonb_build_object(
      'made', count(*) filter (where e.kind = 'made'),
      'deleted', count(*) filter (where e.kind = 'deleted' and e.scope = 'account'),
      'kept', count(*) filter (where e.kind = 'kept' and e.scope = 'account'),
      'events', coalesce(jsonb_agg(jsonb_build_object('kind', e.kind, 'scope', e.scope, 'day', e.on_day)
        order by e.on_day desc, e.id desc), '[]'))
    from core.number_events e where e.phone_hash = any (h));
end;
$$;
revoke all on function core.admin_number_history(uuid, text) from public, anon;
grant execute on function core.admin_number_history(uuid, text) to authenticated;

create or replace function core.purge_number_events()
returns int language plpgsql security definer set search_path = '' as $$
declare
  n int;
begin
  delete from core.number_events e
  where not exists (select 1 from core.number_events x
    where x.phone_hash = e.phone_hash
      and (x.user_id is not null or x.on_day > (now() at time zone 'Asia/Manila')::date - interval '2 years'));
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function core.purge_number_events() from public, anon, authenticated;
select cron.schedule('purge-number-events', '15 19 * * *', $$select core.purge_number_events()$$);
