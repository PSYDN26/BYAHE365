-- B365-030 Staff assign or change the rider of an active order, and late
-- orders stand out on the dashboard. Late rules (Claude's pick, minutes since
-- the order entered its current step): store not accepting 10, no rider 10,
-- waiting at the store for pick-up 15, on the way 45.

create or replace function food.status_since(p_order uuid)
returns timestamptz language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select max(e.at) from food.order_events e join food.orders o on o.id = e.order_id
     where e.order_id = p_order and e.to_status = o.status),
    (select placed_at from food.orders where id = p_order))
$$;
revoke all on function food.status_since(uuid) from public, anon, authenticated;

create or replace function food.admin_late_orders()
returns table (order_id uuid, code text, status food.order_status, service core.service_kind,
               rider_id uuid, reason text, minutes int)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return query
  select x.id, x.code, x.status, x.service, x.rider_id, x.reason, x.minutes from (
    select o.id, o.code, o.status, o.service, o.rider_id,
      (extract(epoch from now() - food.status_since(o.id)) / 60)::int as minutes,
      case
        when o.flow = 'store' and o.status = 'placed' then 'Store has not accepted'
        when o.rider_id is null and (o.status in ('accepted', 'preparing', 'ready')
             or (o.flow = 'express' and o.status = 'placed')) then 'No rider yet'
        when o.status = 'ready' then 'Waiting for pick-up'
        when o.status = 'picked_up' then 'Delivery taking long'
      end as reason,
      case
        when o.flow = 'store' and o.status = 'placed' then 10
        when o.rider_id is null and (o.status in ('accepted', 'preparing', 'ready')
             or (o.flow = 'express' and o.status = 'placed')) then 10
        when o.status = 'ready' then 15
        when o.status = 'picked_up' then 45
      end as limit_min
    from food.orders o
    where o.status in ('placed', 'accepted', 'preparing', 'ready', 'picked_up')
  ) x
  where x.reason is not null and x.minutes >= x.limit_min
  order by x.minutes desc
  limit 200;
end;
$$;
revoke all on function food.admin_late_orders() from public, anon;
grant execute on function food.admin_late_orders() to authenticated;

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

-- Riders staff can pick: active riders, online first, with no active job.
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
    and not exists (select 1 from food.orders x where x.rider_id = r.user_id and x.id <> p_order
                    and x.status in ('accepted', 'preparing', 'ready', 'picked_up'))
  order by 4 desc, 5 nulls last, 2
  limit 50;
end;
$$;
revoke all on function food.admin_rider_choices(uuid) from public, anon;
grant execute on function food.admin_rider_choices(uuid) to authenticated;

create or replace function core.admin_counts()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return jsonb_build_object(
    'partners_pending', (select count(*) from core.account_roles
      where role in ('delivery_rider', 'merchant') and status = 'pending_review'),
    'kyc_pending', (select count(*) from core.kyc_documents where status = 'submitted'),
    'stores_pending', (select count(*) from food.stores where status = 'pending_review'),
    'reports_open', (select count(*) from food.message_reports where status = 'open'),
    'orders_active', (select count(*) from food.orders
      where status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')),
    'orders_late', (select count(*) from food.admin_late_orders()),
    'support_open', (select count(*) from food.support_tickets where status = 'open'),
    'orders_today', (select count(*) from food.orders
      where placed_at >= date_trunc('day', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila'),
    'delivered_today', (select count(*) from food.orders where status = 'delivered'
      and updated_at >= date_trunc('day', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila')
  );
end;
$$;
