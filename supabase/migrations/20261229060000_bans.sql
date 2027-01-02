-- B365-077 Ban a number from one role or from everything (Sherwin, 2026-12-29).
--
--   scope 'delivery_rider' or 'merchant': that role only. The number cannot
--     apply for it and its app shows the ban. Other roles go on.
--   scope 'account': every role.
--
-- * core.bans is the record: who, why (shown to the person), a private staff
--   note, an optional end date. One running ban per number and scope.
-- * A number without an account can be banned too. Only a keyed hash and the
--   last 4 digits are kept then.
-- * The switch that the rest of the system reads stays the status 'suspended'
--   on core.profiles (everything) or core.account_roles (one role).
-- * When the ban starts: a delivery that is already picked up is finished
--   first; jobs not yet picked up go to other riders; open orders of a banned
--   store and unstarted orders of a banned customer are cancelled. Cash the
--   rider holds is still owed.
-- * Deleting the account does not end a ban (D44: hashes, 5 years).

create table core.bans (
  id bigint generated always as identity primary key,
  scope text not null check (scope in ('account', 'delivery_rider', 'merchant')),
  user_id uuid references core.profiles (id) on delete set null,
  phone_hash bytea,
  -- For the staff list while the number has no account.
  phone_last4 text,
  reason text not null check (reason in ('fraud', 'fake_orders', 'fake_documents', 'cash_not_returned',
    'unsafe_conduct', 'food_safety', 'repeated_violations', 'other')),
  note text check (char_length(note) <= 500),
  created_by uuid references core.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  ends_at timestamptz,
  -- The banned role was approved: it goes back to work when the ban ends.
  role_was_active boolean not null default false,
  -- Stores that the ban paused, to put back when it ends.
  stores jsonb not null default '[]',
  appeal text check (char_length(appeal) <= 1000),
  appealed_at timestamptz,
  ended_at timestamptz,
  ended_by uuid references core.profiles (id) on delete set null,
  end_note text check (char_length(end_note) <= 500),
  -- Set while no account holds the ban.
  purge_after timestamptz
);
comment on table core.bans is 'Bans by role or for everything. Written only by SQL functions.';
create unique index bans_open_phone_idx on core.bans (phone_hash, scope) where ended_at is null;
create unique index bans_open_user_idx on core.bans (user_id, scope) where ended_at is null;
create index bans_user_idx on core.bans (user_id);

alter table core.bans enable row level security;
revoke all on core.bans from public, anon, authenticated;

-- Hashes of an erased banned person now point at the ban, so lifting works.
alter table core.banned_keys add column ban_id bigint references core.bans (id) on delete cascade;

-- Holds from before this change become bans without an end date.
insert into core.bans (scope, user_id, phone_hash, phone_last4, reason)
select 'account', p.id, core.ban_key('phone', p.phone), right(p.phone, 4), 'other'
from core.profiles p
where p.status = 'suspended' and p.phone is not null and p.role in ('customer', 'delivery_rider', 'merchant');
insert into core.bans (scope, user_id, phone_hash, phone_last4, reason)
select r.role::text, p.id, core.ban_key('phone', p.phone), right(p.phone, 4), 'other'
from core.account_roles r join core.profiles p on p.id = r.user_id
where r.status = 'suspended' and r.role in ('delivery_rider', 'merchant') and p.phone is not null;

-- ------------------------------------------------------------------ helpers
create or replace function core.is_banned(p_user uuid, p_phone text, p_scope text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from core.bans b
      where b.scope = p_scope and b.ended_at is null and (b.ends_at is null or b.ends_at > now())
        and (b.user_id = p_user or b.phone_hash = core.ban_key('phone', p_phone)))
    or exists (select 1 from core.banned_keys k
      where k.scope = p_scope and k.purge_after > now() and k.key_hash = core.ban_key('phone', p_phone))
$$;
revoke all on function core.is_banned(uuid, text, text) from public, anon, authenticated;

-- A rider with a picked-up order: the food and the cash are with the rider.
create or replace function food.on_last_delivery(p_rider uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from food.orders o where o.rider_id = p_rider and o.status = 'picked_up')
$$;
revoke all on function food.on_last_delivery(uuid) from public, anon, authenticated;

-- ------------------------------------------------- new accounts and new roles
create or replace function core.apply_ban_to_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and core.is_banned(new.id, new.phone, 'account') then
    new.status := 'suspended';
  end if;
  return new;
end;
$$;

-- The number has an account again: its bans belong to that account.
create or replace function core.attach_bans()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null then
    update core.bans set user_id = new.id, phone_last4 = right(new.phone, 4), purge_after = null
    where user_id is null and ended_at is null and phone_hash = core.ban_key('phone', new.phone);
  end if;
  return null;
end;
$$;
revoke all on function core.attach_bans() from public, anon, authenticated;
create trigger profiles_attach_bans after insert on core.profiles
  for each row execute function core.attach_bans();

create or replace function core.apply_ban_to_role()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from core.profiles p
      where p.id = new.user_id and core.is_banned(p.id, p.phone, new.role::text)) then
    new.status := 'suspended';
  end if;
  return new;
end;
$$;

-- As in 20261222009000, plus:
-- * a role the number is banned from shows as suspended, also when the person
--   never had it, so the app shows the ban and not "Apply as a rider";
-- * a banned rider keeps the Rider app until the picked-up order is delivered.
--   core.has_role is already false, so there are no new jobs.
create or replace function core.roles_json(p_user uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin')
      then jsonb_build_object(p.role::text, p.status::text)
    else coalesce((
      select jsonb_object_agg(b.scope, case when p.status = 'deleted' then 'deleted' else 'suspended' end)
      from core.bans b
      where b.user_id = p.id and b.scope <> 'account' and b.ended_at is null
        and (b.ends_at is null or b.ends_at > now())), '{}'::jsonb)
    || coalesce((
      select jsonb_object_agg(r.role::text, case
        when r.role = 'delivery_rider' and p.status in ('active', 'suspended') and r.status in ('active', 'suspended')
          and 'suspended' in (p.status, r.status) and food.on_last_delivery(p.id) then 'active'
        when p.status in ('suspended', 'deleted') then p.status::text
        else r.status::text end)
      from core.account_roles r where r.user_id = p.id), '{}'::jsonb)
  end
  from core.profiles p where p.id = p_user
$$;

-- As in 20261222011000: a banned rider is signed out after the last delivery.
create or replace function core.profiles_sign_out_on_hold()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status in ('suspended', 'deleted') and old.status is distinct from new.status
     and not (new.status = 'suspended' and food.on_last_delivery(new.id)) then
    delete from auth.sessions where user_id = new.id;
  end if;
  return new;
end;
$$;

create or replace function core.ban_after_last_delivery()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if food.on_last_delivery(old.rider_id) then
    return null;
  end if;
  if exists (select 1 from core.profiles p where p.id = old.rider_id and p.status = 'suspended') then
    delete from auth.sessions where user_id = old.rider_id;
  elsif exists (select 1 from core.account_roles r
      where r.user_id = old.rider_id and r.role = 'delivery_rider' and r.status = 'suspended') then
    perform core.notify(old.rider_id, 'You are banned as a rider', 'Your last delivery is done. Open the app to see why.',
      '{"type":"account","to_app":"partner"}');
  end if;
  return null;
end;
$$;
revoke all on function core.ban_after_last_delivery() from public, anon, authenticated;
create trigger orders_ban_after_last_delivery after update of status on food.orders
  for each row when (old.status = 'picked_up' and new.status <> 'picked_up' and old.rider_id is not null)
  execute function core.ban_after_last_delivery();

-- ------------------------------------------------------------------ open work
-- Taking a job from a rider writes its own messages (below), not the ones for
-- a normal order step.
drop trigger order_events_notify on food.order_events;
create trigger order_events_notify after insert on food.order_events
  for each row when (new.note is distinct from 'rider removed by support')
  execute function food.notify_order_event();
drop trigger order_events_status_message on food.order_events;
create trigger order_events_status_message after insert on food.order_events
  for each row when (new.note is distinct from 'rider removed by support')
  execute function food.status_message();

-- What a ban would touch right now.
create or replace function core.ban_work(p_user uuid, p_scope text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'to_release', count(*) filter (where rider and status in ('accepted', 'preparing', 'ready')),
    'to_finish', count(*) filter (where rider and status = 'picked_up'),
    'store_cancel', count(*) filter (where store and status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready')),
    'store_on_the_way', count(*) filter (where store and status = 'picked_up'),
    'own_cancel', count(*) filter (where own and not store and (status in ('awaiting_deposit', 'placed')
      or (flow = 'express' and status = 'accepted'))),
    'own_going_on', count(*) filter (where own and not store and not (status in ('awaiting_deposit', 'placed')
      or (flow = 'express' and status = 'accepted'))))
  from (
    select o.status, o.flow,
      p_scope in ('account', 'delivery_rider') and o.rider_id is not distinct from p_user as rider,
      p_scope in ('account', 'merchant') and coalesce(s.owner_id = p_user, false) as store,
      p_scope = 'account' and o.customer_id = p_user as own
    from food.orders o left join food.stores s on s.id = o.store_id
    where o.status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')
      and p_user in (o.rider_id, s.owner_id, o.customer_id)
  ) x
$$;
revoke all on function core.ban_work(uuid, text) from public, anon, authenticated;

-- ------------------------------------------------------------------ ban
-- Managers and up. By account (p_user) or by number (p_phone, +639...).
-- p_days null = no end date.
create or replace function core.admin_ban(p_scope text, p_reason text, p_user uuid default null,
  p_phone text default null, p_days int default null, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := core.require_staff(2);
  p core.profiles;
  o food.orders;
  b core.bans;
  num text := nullif(btrim(coalesce(p_phone, '')), '');
  released text[] := '{}';
  cancelled text[] := '{}';
  deposits text[] := '{}';
  shops jsonb := '[]';
  r jsonb;
begin
  if p_scope is null or p_scope not in ('account', 'delivery_rider', 'merchant') then
    raise exception 'bad_scope' using errcode = '22023';
  end if;
  if p_days is not null and p_days not between 1 and 365 then
    raise exception 'bad_days' using errcode = '22023';
  end if;
  if p_user is not null then
    select * into p from core.profiles where id = p_user for update;
    if not found or p.phone is null then
      raise exception 'not_found' using errcode = 'P0002';
    end if;
  else
    if num is null or num !~ '^\+639[0-9]{9}$' then
      raise exception 'bad_phone' using errcode = '22023';
    end if;
    select * into p from core.profiles x where x.phone = num for update;
  end if;
  if p.id = me or p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin') then
    raise exception 'staff_account' using errcode = '42501';
  end if;
  num := coalesce(p.phone, num);

  -- A ban whose end date just passed must not block a new one.
  perform core.end_due_bans();
  if exists (select 1 from core.bans x where x.scope = p_scope and x.ended_at is null
      and (x.user_id = p.id or x.phone_hash = core.ban_key('phone', num))) then
    raise exception 'already_banned' using errcode = '23505';
  end if;

  insert into core.bans (scope, user_id, phone_hash, phone_last4, reason, note, created_by, ends_at, purge_after)
  values (p_scope, p.id, core.ban_key('phone', num), right(num, 4), p_reason,
    nullif(left(btrim(coalesce(p_note, '')), 500), ''), me, now() + make_interval(days => p_days),
    case when p.id is null then now() + interval '5 years' end)
  returning * into b;

  if p.id is not null then
    -- 1. The status: from here on the server refuses new work.
    if p_scope = 'account' then
      update core.profiles set status = 'suspended' where id = p.id and status <> 'suspended';
    else
      update core.bans set role_was_active = exists (select 1 from core.account_roles x
        where x.user_id = p.id and x.role::text = p_scope and x.status = 'active') where id = b.id;
      update core.account_roles set status = 'suspended'
      where user_id = p.id and role::text = p_scope and status <> 'suspended';
    end if;

    -- 2. Rider: off duty, and jobs not yet picked up go to other riders.
    if p_scope in ('account', 'delivery_rider') then
      update food.rider_presence set online = false where rider_id = p.id;
      for o in select * from food.orders x where x.rider_id = p.id and x.status in ('accepted', 'preparing', 'ready')
               order by x.id for update loop
        insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
        values (o.id, o.status, case when o.flow = 'express' then 'placed' else o.status end, me, 'admin',
          'rider removed by support');
        update food.orders set rider_id = null, riders_told_at = null, version = version + 1,
          status = case when flow = 'express' then 'placed'::food.order_status else status end
        where id = o.id;
        insert into food.order_messages (order_id, sender, kind, body)
        values (o.id, 'system', 'system', 'Looking for another rider.');
        perform core.notify(o.customer_id, 'Order ' || o.code, 'We are looking for another rider for your order.',
          jsonb_build_object('type', 'order', 'order_id', o.id::text));
        perform food.tell_riders(o.id);
        released := released || o.code;
      end loop;
    end if;

    -- 3. Store: hidden, and open orders are cancelled (the rider and the
    --    customer are told). Orders on the way are delivered.
    if p_scope in ('account', 'merchant') then
      select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'status', s.status)), '[]') into shops
      from food.stores s where s.owner_id = p.id and s.erased_at is null and s.status = 'live';
      update core.bans set stores = shops where id = b.id;
      update food.stores set status = case when status = 'live' then 'paused' else status end, accepting_orders = false
      where owner_id = p.id and erased_at is null;
      for o in select x.* from food.orders x join food.stores s on s.id = x.store_id
               where s.owner_id = p.id and x.status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready')
               order by x.id for update of x loop
        r := food.order_move(me, gen_random_uuid(), o.id, o.status, 'cancelled', 'store closed by support');
        if (r ->> 'http_status')::int <> 200 then
          raise exception 'cancel_failed' using errcode = 'P0001';
        end if;
        cancelled := cancelled || o.code;
        if o.deposit_centavos > 0 and o.status <> 'awaiting_deposit' then
          deposits := deposits || o.code;
        end if;
      end loop;
    end if;

    -- 4. Customer: orders that nobody started are cancelled. The rest goes on.
    if p_scope = 'account' then
      for o in select * from food.orders x where x.customer_id = p.id
                 and (x.status in ('awaiting_deposit', 'placed') or (x.flow = 'express' and x.status = 'accepted'))
               order by x.id for update loop
        r := food.order_move(me, gen_random_uuid(), o.id, o.status, 'cancelled', 'cancelled by support');
        if (r ->> 'http_status')::int <> 200 then
          raise exception 'cancel_failed' using errcode = 'P0001';
        end if;
        cancelled := cancelled || o.code;
      end loop;
    end if;

    perform core.notify(p.id,
      case p_scope when 'account' then 'Your account is banned' when 'delivery_rider' then 'You are banned as a rider'
        else 'You are banned as a store owner' end,
      case when p_scope <> 'merchant' and food.on_last_delivery(p.id)
        then 'Finish the delivery you have now. You get no new jobs.' else 'Open the app to see why.' end,
      jsonb_build_object('type', 'account') || case p_scope when 'delivery_rider' then '{"to_app":"partner"}'::jsonb
        when 'merchant' then '{"to_app":"web"}' else '{}' end);
  end if;

  perform core.audit('account.ban', case when p.id is null then 'number' else 'profile' end,
    coalesce(p.id::text, 'ending ' || right(num, 4)),
    jsonb_build_object('ban', b.id, 'scope', p_scope, 'reason', p_reason, 'days', p_days, 'note', b.note,
      'released', released, 'cancelled', cancelled));
  return jsonb_build_object('id', b.id, 'ends_at', b.ends_at, 'released', released, 'cancelled', cancelled,
    'deposits', deposits, 'finishing', p.id is not null and p_scope <> 'merchant' and food.on_last_delivery(p.id));
end;
$$;
revoke all on function core.admin_ban(text, text, uuid, text, int, text) from public, anon;
grant execute on function core.admin_ban(text, text, uuid, text, int, text) to authenticated;

-- ------------------------------------------------------------------ end
-- Internal: ends one ban and puts back what it took. p_by null = its end date.
create or replace function core.end_ban(p_id bigint, p_by uuid, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  b core.bans;
  other bigint;
begin
  select * into b from core.bans where id = p_id and ended_at is null for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  update core.bans set ended_at = now(), ended_by = p_by, end_note = nullif(left(btrim(coalesce(p_note, '')), 500), '')
  where id = b.id;
  delete from core.banned_keys where ban_id = b.id;

  if b.user_id is not null then
    -- A closing account stays closed: the trigger only changes what it goes back to.
    if b.scope = 'account' then
      update core.profiles p set status = 'active'
      where p.id = b.user_id and (p.status = 'suspended' or (p.status = 'deleted' and exists (
        select 1 from core.account_deletions d where d.user_id = p.id and d.scope = 'account'
          and d.cancelled_at is null and d.erased_at is null and d.before ->> 'status' = 'suspended')));
    else
      -- Was approved: back to work. Else the application goes on.
      update core.account_roles r
      set status = case when b.role_was_active or core.kyc_approved_for(r.user_id, r.role) then 'active' else 'pending_review' end::core.account_status
      where r.user_id = b.user_id and r.role::text = b.scope and (r.status = 'suspended' or (r.status = 'deleted' and exists (
        select 1 from core.account_deletions d where d.user_id = r.user_id and d.scope = b.scope
          and d.cancelled_at is null and d.erased_at is null and d.before ->> 'status' = 'suspended')));
    end if;

    if b.stores <> '[]' then
      select x.id into other from core.bans x
      where x.user_id = b.user_id and x.ended_at is null and x.scope in ('account', 'merchant') limit 1;
      if other is not null then
        update core.bans set stores = b.stores where id = other;
      elsif core.has_role(b.user_id, 'merchant') then
        -- Visible again; the owner switches "accepting orders" on.
        update food.stores s set status = 'live'
        from jsonb_array_elements(b.stores) j
        where s.id = (j ->> 'id')::uuid and s.owner_id = b.user_id and s.status = 'paused' and s.erased_at is null;
      end if;
    end if;

    perform core.notify(b.user_id, 'Your ban has ended',
      case b.scope when 'account' then 'You can use Byahe365 again.' when 'delivery_rider' then 'You can use the Rider app again.'
        else 'You can use the store page again. Switch your store on to take orders.' end,
      jsonb_build_object('type', 'account') || case b.scope when 'delivery_rider' then '{"to_app":"partner"}'::jsonb
        when 'merchant' then '{"to_app":"web"}' else '{}' end);
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_by, 'account.unban', case when b.user_id is null then 'number' else 'profile' end,
    coalesce(b.user_id::text, 'ban ' || b.id),
    jsonb_build_object('ban', b.id, 'scope', b.scope, 'expired', p_by is null, 'note', p_note));
end;
$$;
revoke all on function core.end_ban(bigint, uuid, text) from public, anon, authenticated;

create or replace function core.admin_lift_ban(p_id bigint, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := core.require_staff(2);
begin
  if char_length(btrim(coalesce(p_note, ''))) < 3 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  if exists (select 1 from core.bans where id = p_id and user_id = me) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  perform core.end_ban(p_id, me, p_note);
end;
$$;
revoke all on function core.admin_lift_ban(bigint, text) from public, anon;
grant execute on function core.admin_lift_ban(bigint, text) to authenticated;

-- Ends bans at their date, and removes old records: 2 years after a ban ended,
-- 5 years for a number that has no account.
create or replace function core.end_due_bans()
returns int language plpgsql security definer set search_path = '' as $$
declare
  x bigint;
  n int := 0;
begin
  for x in select id from core.bans where ended_at is null and ends_at <= now() order by id for update skip locked loop
    perform core.end_ban(x, null, null);
    n := n + 1;
  end loop;
  delete from core.bans where purge_after <= now() or ended_at < now() - interval '2 years';
  return n;
end;
$$;
revoke all on function core.end_due_bans() from public, anon, authenticated;
grant execute on function core.end_due_bans() to service_role;
select cron.schedule('end-due-bans', '*/5 * * * *', $$select core.end_due_bans()$$);

-- ------------------------------------------------------------------ staff reads
create or replace function core.admin_ban_lookup(p_user uuid default null, p_phone text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  p core.profiles;
  h bytea;
begin
  perform core.require_staff(2);
  if p_user is null and coalesce(p_phone, '') !~ '^\+639[0-9]{9}$' then
    raise exception 'bad_phone' using errcode = '22023';
  end if;
  select * into p from core.profiles x where x.id = p_user or (p_user is null and x.phone = p_phone);
  if p_user is not null and p.phone is null then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  h := core.ban_key('phone', coalesce(p.phone, p_phone));
  return jsonb_build_object(
    'user_id', p.id, 'public_id', p.public_id, 'name', p.display_name, 'phone', coalesce(p.phone, p_phone),
    'staff', coalesce(p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin'), false),
    'roles', coalesce(core.roles_json(p.id), '{}'::jsonb),
    'banned', (select coalesce(jsonb_agg(distinct b.scope), '[]') from core.bans b
      where b.ended_at is null and (b.user_id = p.id or b.phone_hash = h)),
    'past_bans', (select count(*) from core.bans b where b.ended_at is not null and (b.user_id = p.id or b.phone_hash = h)),
    'cash_owed_centavos', case when p.id is null then 0 else greatest(food.rider_cash_owed(p.id), 0) end,
    'work', case when p.id is null then '{}'::jsonb else jsonb_build_object(
      'account', core.ban_work(p.id, 'account'),
      'delivery_rider', core.ban_work(p.id, 'delivery_rider'),
      'merchant', core.ban_work(p.id, 'merchant')) end);
end;
$$;
revoke all on function core.admin_ban_lookup(uuid, text) from public, anon;
grant execute on function core.admin_ban_lookup(uuid, text) to authenticated;

-- Running bans (requests for a review first) or ended ones. A full mobile
-- number also finds a number whose account was erased.
create or replace function core.admin_bans(p_query text default null, p_ended boolean default false, p_user uuid default null)
returns table (id bigint, scope text, user_id uuid, public_id text, name text, phone text, phone_last4 text,
  reason text, note text, created_at timestamptz, created_by text, ends_at timestamptz,
  appeal text, appealed_at timestamptz, ended_at timestamptz, ended_by text, end_note text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  q text := nullif(btrim(coalesce(p_query, '')), '');
  digits text := regexp_replace(coalesce(p_query, ''), '\D', '', 'g');
  h bytea;
begin
  perform core.require_staff(2);
  if digits ~ '^(63|0)?9[0-9]{9}$' then
    h := core.ban_key('phone', '+63' || right(digits, 10));
  end if;
  return query
  select b.id, b.scope, b.user_id, p.public_id, p.display_name, p.phone, b.phone_last4, b.reason, b.note,
    b.created_at, coalesce(m.display_name, m.public_id), b.ends_at, b.appeal, b.appealed_at,
    b.ended_at, coalesce(e.display_name, e.public_id), b.end_note
  from core.bans b
  left join core.profiles p on p.id = b.user_id
  left join core.profiles m on m.id = b.created_by
  left join core.profiles e on e.id = b.ended_by
  where (b.ended_at is not null) = coalesce(p_ended, false)
    and (p_user is null or b.user_id = p_user)
    and (q is null or b.phone_hash = h or p.public_id ilike q or p.display_name ilike '%' || q || '%'
      or (digits ~ '^[0-9]{4}$' and b.phone_last4 = digits))
  order by (b.appealed_at is not null and b.ended_at is null) desc, coalesce(b.ended_at, b.created_at) desc
  limit 200;
end;
$$;
revoke all on function core.admin_bans(text, boolean, uuid) from public, anon;
grant execute on function core.admin_bans(text, boolean, uuid) to authenticated;

-- ------------------------------------------------------------------ the person
-- Running bans of the signed-in person. The staff note is never here.
create or replace function core.my_bans()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'scope', b.scope, 'reason', b.reason,
    'since', b.created_at, 'ends_at', b.ends_at, 'appealed', b.appealed_at is not null,
    'cash_owed_centavos', case when b.scope <> 'merchant' then greatest(food.rider_cash_owed(b.user_id), 0) else 0 end)
    order by b.scope = 'account' desc, b.id), '[]')
  from core.bans b
  where b.user_id = (select auth.uid()) and b.ended_at is null and (b.ends_at is null or b.ends_at > now())
$$;
revoke all on function core.my_bans() from public, anon;
grant execute on function core.my_bans() to authenticated;

-- "Ask for a review", once per ban (Community Rules: you can appeal once).
create or replace function core.appeal_ban(p_id bigint, p_text text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  t text := btrim(coalesce(p_text, ''));
begin
  if char_length(t) not between 5 and 1000 then
    raise exception 'bad_text' using errcode = '22023';
  end if;
  update core.bans set appeal = t, appealed_at = now()
  where id = p_id and user_id = (select auth.uid()) and ended_at is null and appealed_at is null;
  if not found then
    raise exception 'cannot_appeal' using errcode = 'P0002';
  end if;
  insert into core.notification_outbox (user_id, title, body, data)
  select p.id, 'A banned person asks for a review', 'Open Bans to read it.', '{"type":"ban","to_app":"web"}'
  from core.profiles p where p.role in ('admin_manager', 'admin_executive', 'super_admin') and p.status = 'active';
end;
$$;
revoke all on function core.appeal_ban(bigint, text) from public, anon;
grant execute on function core.appeal_ban(bigint, text) to authenticated;

-- ------------------------------------------- the older hold and suspend calls
-- One idea only: a hold is a ban. Staff accounts keep the plain hold.
create or replace function core.admin_set_account_status(p_user_id uuid, p_status core.account_status, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  target core.profiles;
  ban bigint;
begin
  perform core.require_staff(2);
  select * into target from core.profiles where id = p_user_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_status not in ('active', 'suspended') or p_user_id = (select auth.uid()) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if target.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin') then
    if core.staff_level() < 4 then
      raise exception 'not_allowed' using errcode = '42501';
    end if;
  else
    select id into ban from core.bans where user_id = p_user_id and scope = 'account' and ended_at is null;
    if p_status = 'suspended' then
      if ban is null then
        perform core.admin_ban('account', 'other', p_user_id, null, null, p_note);
      end if;
      return;
    elsif ban is not null then
      perform core.end_ban(ban, (select auth.uid()), p_note);
      return;
    end if;
  end if;
  update core.profiles set status = p_status where id = p_user_id;
  perform core.audit('account.status', 'profile', p_user_id::text,
    jsonb_build_object('from', target.status, 'to', p_status, 'note', p_note));
end;
$$;

create or replace function core.admin_set_role_status(p_user_id uuid, p_role core.app_role,
  p_status core.account_status, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.account_roles;
  ban bigint;
begin
  perform core.require_staff(2);
  if p_user_id = (select auth.uid()) or p_status not in ('active', 'suspended', 'pending_review') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into r from core.account_roles where user_id = p_user_id and role = p_role for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_status = 'active' and p_role in ('delivery_rider', 'merchant')
     and not core.kyc_approved_for(p_user_id, p_role) then
    raise exception 'documents_missing' using errcode = '23514';
  end if;
  if p_role in ('delivery_rider', 'merchant') then
    select id into ban from core.bans where user_id = p_user_id and scope = p_role::text and ended_at is null;
    if p_status = 'suspended' then
      if ban is null then
        perform core.admin_ban(p_role::text, 'other', p_user_id, null, null, p_note);
      end if;
      return;
    elsif ban is not null then
      perform core.end_ban(ban, (select auth.uid()), p_note);
      return;
    end if;
  end if;
  update core.account_roles set status = p_status where user_id = p_user_id and role = p_role;
  perform core.audit('account.role_status', 'profile', p_user_id::text,
    jsonb_build_object('role', p_role, 'from', r.status, 'to', p_status, 'note', p_note));
end;
$$;

-- As in 20261229004000, and a live account with the same ID says if it is banned.
create or replace function kyc_private.doc_hints(p_doc uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when c.doc_id is null then null else
    c.hints || jsonb_build_object(
      'id_last4', c.id_last4,
      'id_source', c.id_source,
      'duplicates', coalesce((
        select jsonb_agg(distinct x.who) from (
          select p.public_id || case when exists (select 1 from core.bans b
              where b.user_id = p.id and b.ended_at is null) then ' (banned)' else '' end as who
          from kyc_private.doc_checks o
          join core.profiles p on p.id = o.user_id
          where o.id_hash = c.id_hash and o.user_id <> c.user_id
          union all
          select 'a banned account that was deleted'
          from core.banned_keys b where b.key_hash = c.id_hash and b.purge_after > now()
        ) x), '[]'::jsonb))
  end
  from (select 1) one
  left join kyc_private.doc_checks c on c.doc_id = p_doc
$$;

-- As in 20261229004000: the ban record goes with the hashes, and is emptied.
create or replace function core.erase_closed()
returns int language plpgsql security definer set search_path = '' as $$
declare
  d core.account_deletions;
  p core.profiles;
  r record;
  n int := 0;
  partner boolean;
begin
  for d in
    select * from core.account_deletions
    where cancelled_at is null and erased_at is null and erase_after <= now()
    order by id for update skip locked
  loop
    -- Company cash first; staff record it as handed in (or write it off).
    continue when d.scope <> 'merchant' and food.rider_cash_owed(d.user_id) > 0;
    continue when core.deletion_block(d.user_id, d.scope) = 'open_orders';
    select * into p from core.profiles where id = d.user_id for update;

    -- Keep a ban alive (number and ID, hashed), until its own end date or 5 years.
    insert into core.banned_keys (key_hash, scope, ban_id, purge_after)
    select k.h, b.scope, n.id, least(coalesce(n.ends_at, 'infinity'), now() + interval '5 years')
    from (
      select 'account' as scope where d.scope = 'account' and d.before ->> 'status' = 'suspended'
      union select r2.role::text from core.account_roles r2
        where d.scope = 'account' and r2.user_id = d.user_id and r2.status = 'suspended'
      union select d.scope where d.scope <> 'account' and d.before ->> 'status' = 'suspended'
      union select x.scope from core.account_deletions x
        where d.scope = 'account' and x.user_id = d.user_id and x.scope <> 'account'
          and x.cancelled_at is null and x.erased_at is null and x.before ->> 'status' = 'suspended'
      -- Also a role that the person never had.
      union select y.scope from core.bans y
        where y.user_id = d.user_id and y.ended_at is null and d.scope in ('account', y.scope)
    ) b
    left join core.bans n on n.user_id = d.user_id and n.scope = b.scope and n.ended_at is null
    cross join lateral (
      select core.ban_key('phone', p.phone) as h where p.phone is not null
      union select c.id_hash from kyc_private.doc_checks c where c.user_id = d.user_id and c.id_hash is not null
    ) k
    on conflict (key_hash, scope) do update set purge_after = excluded.purge_after,
      ban_id = coalesce(excluded.ban_id, banned_keys.ban_id);
    -- A role that was erased starts again as a new application.
    update core.bans set role_was_active = false where user_id = d.user_id and d.scope in ('account', scope);
    if d.scope = 'account' then
      -- Only the reason, the dates and the hash stay.
      update core.bans set user_id = null, phone_last4 = null, note = null, appeal = null, end_note = null, stores = '[]',
        purge_after = now() + case when ended_at is null then interval '5 years' else interval '2 years' end
      where user_id = d.user_id;
    end if;

    if d.scope <> 'account' then
      perform core.erase_partner_role(d.user_id, d.scope::core.app_role, d.requested_at, d.before ->> 'status');
      delete from core.account_roles where user_id = d.user_id and role::text = d.scope;
      -- The account's first role must be one it still has.
      update core.profiles set role = (select r3.role from core.account_roles r3
          where r3.user_id = d.user_id order by r3.created_at limit 1)
      where id = d.user_id and role::text = d.scope
        and exists (select 1 from core.account_roles r3 where r3.user_id = d.user_id);
      perform core.date_unneeded_documents(d.user_id, d.requested_at);
    else
      partner := exists (select 1 from core.account_roles a where a.user_id = d.user_id and a.role in ('delivery_rider', 'merchant'))
        or p.role in ('delivery_rider', 'merchant')
        or exists (select 1 from food.stores s where s.owner_id = d.user_id)
        or exists (select 1 from core.kyc_documents k where k.user_id = d.user_id and k.purge_after is not null);
      for r in select a.role, coalesce((select x.before ->> 'status' from core.account_deletions x
                 where x.user_id = d.user_id and x.scope = a.role::text and x.cancelled_at is null and x.erased_at is null),
                 a.status::text) as st
               from core.account_roles a where a.user_id = d.user_id and a.role in ('delivery_rider', 'merchant')
      loop
        perform core.erase_partner_role(d.user_id, r.role, d.requested_at, r.st);
      end loop;
      -- Stores of accounts deleted before this migration (their roles are gone).
      if exists (select 1 from food.stores s where s.owner_id = d.user_id and s.erased_at is null) then
        perform core.erase_partner_role(d.user_id, 'merchant', d.requested_at, null);
      end if;
      delete from core.account_roles where user_id = d.user_id;

      if partner then
        perform core.date_unneeded_documents(d.user_id, d.requested_at);
        -- Uploads that never became a document.
        insert into core.erase_files (bucket, path)
        select 'kyc', o.name from storage.objects o
        where o.bucket_id = 'kyc' and o.name like d.user_id::text || '/%'
          and not exists (select 1 from core.kyc_documents k where k.storage_path = o.name)
        on conflict do nothing;
      else
        perform core.queue_folder('kyc', d.user_id);
        delete from core.kyc_documents where user_id = d.user_id;
      end if;

      delete from core.addresses where user_id = d.user_id;
      delete from core.device_tokens where user_id = d.user_id;
      delete from core.fee_quotes q where q.user_id = d.user_id
        and not exists (select 1 from food.orders o where o.quote_id = q.id);
      delete from core.user_blocks where blocker_id = d.user_id or blocked_id = d.user_id;
      delete from core.notification_outbox where user_id = d.user_id;
      delete from core.idempotency_keys where user_id = d.user_id;
      delete from food.voucher_claims where user_id = d.user_id;
      update food.store_ratings set note = null where customer_id = d.user_id and note is not null;
      -- Approved places stay on the map without the person.
      insert into core.erase_files (bucket, path)
      select 'place-photos', o.name from storage.objects o
      where o.bucket_id = 'place-photos' and o.name like d.user_id::text || '/%'
        and not exists (select 1 from core.community_places c where c.photo_path = o.name)
      on conflict do nothing;
      delete from core.place_suggestions where user_id = d.user_id;
      delete from core.place_reports where user_id = d.user_id;
      update core.profiles set display_name = null, phone = null where id = d.user_id;
      update auth.users set raw_user_meta_data = '{}' where id = d.user_id;
      update core.account_deletions set erased_at = now()
      where user_id = d.user_id and cancelled_at is null and erased_at is null;
    end if;
    update core.account_deletions set erased_at = now(), before = '{}' where id = d.id;
    insert into core.audit_log (action, target_type, target_id, detail)
    values ('account.erased', 'profile', d.user_id::text, jsonb_build_object('scope', d.scope));
    n := n + 1;
  end loop;
  return n;
end;
$$;
