-- B365-031 Rider cash-on-hand limit and staff-recorded remittance.
-- Owed = for each delivered order, the cash collected at the door minus the
-- rider's own pay (never below zero), minus every remittance staff recorded.
-- Above the limit (default PHP 5,000, as in the rider agreement) the rider
-- gets no new job that has cash to collect. Staff record cash handed in.

alter table core.dispatch_settings
  add column rider_cash_limit_centavos int not null default 500000
    check (rider_cash_limit_centavos between 50000 and 5000000);

create table food.rider_remittances (
  id bigint generated always as identity primary key,
  rider_id uuid not null references core.profiles (id),
  amount_centavos int not null check (amount_centavos > 0),
  note text check (note is null or char_length(note) <= 200),
  recorded_by uuid not null references core.profiles (id),
  created_at timestamptz not null default now()
);
create index rider_remittances_rider_idx on food.rider_remittances (rider_id, created_at desc);
alter table food.rider_remittances enable row level security;
create policy rider_remittances_read on food.rider_remittances for select to authenticated
  using (rider_id = (select auth.uid()) or core.staff_level() >= 1);
grant select on food.rider_remittances to authenticated;
grant all on food.rider_remittances to service_role;

create or replace function food.rider_cash_owed(p_rider uuid)
returns int language sql stable security definer set search_path = '' as $$
  select (coalesce((select sum(greatest(o.cash_due_centavos - o.rider_pay_centavos, 0))
                    from food.orders o where o.rider_id = p_rider and o.status = 'delivered'), 0)
        - coalesce((select sum(r.amount_centavos) from food.rider_remittances r
                    where r.rider_id = p_rider), 0))::int
$$;
revoke all on function food.rider_cash_owed(uuid) from public, anon, authenticated;

create or replace function food.rider_over_cash_limit(p_rider uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select food.rider_cash_owed(p_rider) >= (select rider_cash_limit_centavos from core.dispatch_settings)
$$;
revoke all on function food.rider_over_cash_limit(uuid) from public, anon, authenticated;

-- The signed-in rider's cash: owed, limit, last remittance.
create or replace function food.my_cash()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'owed_centavos', greatest(food.rider_cash_owed(me), 0),
    'limit_centavos', (select rider_cash_limit_centavos from core.dispatch_settings),
    'last_remit_at', (select max(created_at) from food.rider_remittances where rider_id = me));
end;
$$;
revoke all on function food.my_cash() from public, anon;
grant execute on function food.my_cash() to authenticated;

-- Staff list: riders who hold cash, most first.
create or replace function food.admin_rider_cash()
returns table (rider_id uuid, name text, public_id text, owed_centavos int,
               last_remit_at timestamptz, over_limit boolean)
language plpgsql stable security definer set search_path = '' as $$
declare
  lim int;
begin
  perform core.require_staff(1);
  select rider_cash_limit_centavos into lim from core.dispatch_settings;
  return query
  select x.user_id, x.display_name, x.public_id, x.owed, x.last_at, x.owed >= lim from (
    select r.user_id, p.display_name, p.public_id, food.rider_cash_owed(r.user_id) as owed,
      (select max(m.created_at) from food.rider_remittances m where m.rider_id = r.user_id) as last_at
    from core.account_roles r join core.profiles p on p.id = r.user_id
    where r.role = 'delivery_rider'
  ) x
  where x.owed > 0
  order by x.owed desc
  limit 500;
end;
$$;
revoke all on function food.admin_rider_cash() from public, anon;
grant execute on function food.admin_rider_cash() to authenticated;

create or replace function food.admin_record_remittance(p_rider uuid, p_amount_centavos int, p_note text)
returns int
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := core.require_staff(1);
  owed int;
begin
  if p_amount_centavos is null or p_amount_centavos <= 0 then
    raise exception 'bad_amount' using errcode = '22023';
  end if;
  -- One remittance at a time per rider, so two staff cannot double count.
  perform pg_advisory_xact_lock(hashtext('remit:' || p_rider::text));
  owed := food.rider_cash_owed(p_rider);
  if p_amount_centavos > owed then
    raise exception 'more_than_owed' using errcode = '22023';
  end if;
  insert into food.rider_remittances (rider_id, amount_centavos, note, recorded_by)
  values (p_rider, p_amount_centavos, nullif(btrim(coalesce(p_note, '')), ''), me);
  insert into core.notification_outbox (user_id, title, body, data)
  values (p_rider, 'Cash received',
    'Byahe365 recorded PHP ' || to_char(p_amount_centavos / 100.0, 'FM999,990.00') || ' from you.',
    jsonb_build_object('type', 'cash'));
  perform core.audit('rider.remittance', 'profile', p_rider::text,
    jsonb_build_object('amount_centavos', p_amount_centavos, 'owed_before', owed, 'note', p_note));
  return owed - p_amount_centavos;
end;
$$;
revoke all on function food.admin_record_remittance(uuid, int, text) from public, anon;
grant execute on function food.admin_record_remittance(uuid, int, text) to authenticated;

create or replace function core.admin_set_rider_cash_limit(p_centavos int)
returns void language plpgsql security definer set search_path = '' as $$
declare
  before int;
begin
  perform core.require_staff(3);
  if p_centavos is null or p_centavos not between 50000 and 5000000 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  select rider_cash_limit_centavos into before from core.dispatch_settings;
  update core.dispatch_settings set rider_cash_limit_centavos = p_centavos, updated_at = now() where id;
  perform core.audit('dispatch.cash_limit', 'dispatch_settings', 'singleton',
    jsonb_build_object('before', before, 'after', p_centavos));
end;
$$;
revoke all on function core.admin_set_rider_cash_limit(int) from public, anon;
grant execute on function core.admin_set_rider_cash_limit(int) to authenticated;

create or replace function food.rider_pool()
 RETURNS TABLE(order_id uuid, code text, service core.service_kind, status food.order_status, pickup_text text, pickup_lat double precision, pickup_lng double precision, dropoff_lat double precision, dropoff_lng double precision, distance_m integer, rider_pay_centavos integer, cash_due_centavos integer, placed_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
  select o.id, o.code, o.service, o.status, o.pickup_text,
    extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
    extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
    q.distance_m, o.rider_pay_centavos, o.cash_due_centavos, o.placed_at
  from food.orders o
  join core.fee_quotes q on q.id = o.quote_id
  join food.rider_presence r on r.rider_id = (select auth.uid())
  cross join core.dispatch_settings ds
  where o.rider_id is null
    and ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
      or (o.flow = 'express' and o.status = 'placed'))
    and r.online
    and r.seen_at > now() - make_interval(mins => ds.rider_fresh_minutes)
    -- Pre-filter only (who sees the job); fees and pay use the road route.
    and extensions.st_dwithin(o.pickup, r.position, ds.rider_job_radius_m)
    and core.has_role((select auth.uid()), 'delivery_rider')
    -- B365-031: above the cash limit, only jobs with no cash to collect.
    and (o.cash_due_centavos = 0 or not food.rider_over_cash_limit((select auth.uid())))
    -- Conflict of interest: hide own orders and own store's orders.
    and o.customer_id <> (select auth.uid())
    and not exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = (select auth.uid()))
  order by extensions.st_distance(o.pickup, r.position), o.placed_at
  limit 50;
$$;


create or replace function food.rider_grab(p_user_id uuid, p_key uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  idem core.idempotency_result;
  o food.orders;
  result jsonb;
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.grab', rpad(md5(p_order_id::text), 64, '0'));
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome <> 'new' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Please wait.'));
  end if;

  if not core.has_role(p_user_id, 'delivery_rider') then
    result := jsonb_build_object('code', 'not_rider', 'message', 'Only approved riders can take orders.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  if exists (select 1 from food.orders where rider_id = p_user_id and status in ('accepted', 'preparing', 'ready', 'picked_up')) then
    result := jsonb_build_object('code', 'busy', 'message', 'Finish your current delivery first.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  -- B365-031: above the cash limit, no new cash job until the rider remits.
  if exists (select 1 from food.orders where id = p_order_id and cash_due_centavos > 0)
     and food.rider_over_cash_limit(p_user_id) then
    result := jsonb_build_object('code', 'cash_limit',
      'message', 'You hold too much cash. Remit it first to take cash jobs.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  -- Conflict of interest: never deliver your own order or your own store's order.
  if exists (select 1 from food.orders x left join food.stores s on s.id = x.store_id
             where x.id = p_order_id and (x.customer_id = p_user_id or s.owner_id = p_user_id)) then
    result := jsonb_build_object('code', 'own_order',
      'message', 'You cannot deliver your own order or an order from your own store.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  update food.orders
  set rider_id = p_user_id,
      status = case when flow = 'express' then 'accepted'::food.order_status else status end,
      version = version + 1
  where id = p_order_id and rider_id is null
    and ((flow = 'store' and status in ('accepted', 'preparing', 'ready'))
      or (flow = 'express' and status = 'placed'))
  returning * into o;

  if not found then
    result := jsonb_build_object('code', 'taken', 'message', 'Another rider took this order.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
  values (o.id, case when o.flow = 'express' then 'placed'::food.order_status else o.status end,
          o.status, p_user_id, 'rider', 'rider assigned');

  result := jsonb_build_object('order_id', o.id, 'status', o.status);
  perform core.idempotency_finish(p_user_id, p_key, 200::smallint, result);
  return food.result(200, result);
end;
$$;


-- Staff assignment respects the limit too.
create or replace function food.admin_assign_rider(p_order uuid, p_rider uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := core.require_staff(1);
  o food.orders;
  old_rider uuid;
begin
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  select * into o from food.orders where id = p_order for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  -- Before pick-up only: after that the food and the cash are with the rider.
  if not ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
          or (o.flow = 'express' and o.status in ('placed', 'accepted'))) then
    raise exception 'cannot_assign_now' using errcode = '22023';
  end if;
  if o.rider_id = p_rider then
    return jsonb_build_object('order_id', o.id, 'rider_id', p_rider, 'status', o.status);
  end if;
  if not core.has_role(p_rider, 'delivery_rider') then
    raise exception 'not_rider' using errcode = '22023';
  end if;
  if exists (select 1 from food.orders where rider_id = p_rider and id <> o.id
             and status in ('accepted', 'preparing', 'ready', 'picked_up')) then
    raise exception 'rider_busy' using errcode = '22023';
  end if;
  if o.cash_due_centavos > 0 and food.rider_over_cash_limit(p_rider) then
    raise exception 'rider_cash_limit' using errcode = '22023';
  end if;
  if o.customer_id = p_rider or exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = p_rider) then
    raise exception 'own_order' using errcode = '22023';
  end if;

  old_rider := o.rider_id;
  update food.orders
  set rider_id = p_rider,
      status = case when flow = 'express' and status = 'placed' then 'accepted'::food.order_status else status end,
      version = version + 1
  where id = o.id
  returning * into o;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
  values (o.id, o.status, o.status, me, 'admin',
    case when old_rider is null then 'rider assigned by staff' else 'rider changed by staff' end);
  insert into core.notification_outbox (user_id, title, body, data, channel)
  values (p_rider, 'New job for you', 'Byahe365 support gave you order ' || o.code || '.',
    jsonb_build_object('type', 'order', 'order_id', o.id::text), 'alert');
  if old_rider is not null then
    insert into core.notification_outbox (user_id, title, body, data)
    values (old_rider, 'Job moved', 'Order ' || o.code || ' was given to another rider by support.',
      jsonb_build_object('type', 'order', 'order_id', o.id::text));
  end if;
  perform core.audit('order.assign_rider', 'order', o.id::text,
    jsonb_build_object('from', old_rider, 'to', p_rider, 'reason', btrim(p_reason)));
  return jsonb_build_object('order_id', o.id, 'rider_id', p_rider, 'status', o.status);
end;
$$;
revoke all on function food.admin_assign_rider(uuid, uuid, text) from public, anon;
grant execute on function food.admin_assign_rider(uuid, uuid, text) to authenticated;

create or replace function food.admin_rider_choices(p_order uuid)
returns table (rider_id uuid, name text, public_id text, online boolean, km numeric)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  pick extensions.geography;
begin
  perform core.require_staff(1);
  select coalesce(s.location, o.pickup) into pick
  from food.orders o left join food.stores s on s.id = o.store_id where o.id = p_order;
  return query
  select r.user_id, p.display_name, p.public_id,
    coalesce(rp.online and rp.seen_at > now() - interval '10 minutes', false),
    case when rp.position is null or pick is null then null
         else round((extensions.st_distance(rp.position, pick) / 1000)::numeric, 1) end
  from core.account_roles r
  join core.profiles p on p.id = r.user_id
  left join food.rider_presence rp on rp.rider_id = r.user_id
  where r.role = 'delivery_rider' and r.status = 'active' and p.status <> 'deleted'
    and (not food.rider_over_cash_limit(r.user_id)
         or not exists (select 1 from food.orders c where c.id = p_order and c.cash_due_centavos > 0))
    and not exists (select 1 from food.orders x where x.rider_id = r.user_id and x.id <> p_order
                    and x.status in ('accepted', 'preparing', 'ready', 'picked_up'))
  order by 4 desc, 5 nulls last, 2
  limit 50;
end;
$$;
revoke all on function food.admin_rider_choices(uuid) from public, anon;
grant execute on function food.admin_rider_choices(uuid) to authenticated;
