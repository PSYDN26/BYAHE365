-- B365-059 No route confirmation for Food, Express and Pasalubong (D42).
-- The system picks the shortest road route. The fee, the rider's pay and the
-- line on the map all come from that one route (core.fee_quotes), so nobody
-- has to confirm it. The off-route warning (food.rider_route_check) stays.

-- Same as 20261228002000, without the route_not_confirmed step.
create or replace function food.order_move(
  p_user_id uuid,
  p_key uuid,
  p_order_id uuid,
  p_from food.order_status,
  p_to food.order_status,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  idem core.idempotency_result;
  o food.orders;
  who food.actor_kind;
  result jsonb;
  req text := md5(p_order_id::text || p_from::text || p_to::text);
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.move', rpad(req, 64, '0'));
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome <> 'new' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Please wait.'));
  end if;

  select * into o from food.orders where id = p_order_id for update;
  if not found then
    result := jsonb_build_object('code', 'not_found', 'message', 'Order not found.');
    perform core.idempotency_finish(p_user_id, p_key, 404::smallint, result);
    return food.result(404, result);
  end if;

  -- The role this person has on the order AND that may make this step.
  select r.actor into who from food.order_status_rules r
  where r.flow = o.flow and r.from_status = p_from and r.to_status = p_to
    and r.actor = any (food.actors_of(p_user_id, o))
  order by array_position(food.actors_of(p_user_id, o), r.actor) limit 1;
  if who is null then
    result := jsonb_build_object('code', 'not_allowed', 'message', 'You cannot do that for this order.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  -- Someone else moved it first: tell the caller the current state.
  if o.status <> p_from then
    result := jsonb_build_object('code', 'already_moved', 'message', 'This order was already updated.',
      'status', o.status);
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  -- Pick-up needs an assigned rider (store flow: rider must have grabbed it).
  if p_to = 'picked_up' and o.rider_id is null then
    result := jsonb_build_object('code', 'no_rider', 'message', 'No rider on this order yet.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  -- Accept with every item missing is not allowed (D24): decline instead.
  if p_to = 'accepted' and o.flow = 'store'
     and not exists (select 1 from food.order_items where order_id = o.id and is_available) then
    result := jsonb_build_object('code', 'all_items_missing', 'message', 'All items are not available. Please decline.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  update food.orders
  set status = p_to, version = version + 1
  where id = o.id and status = p_from
  returning * into o;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
  values (o.id, p_from, p_to, p_user_id, who, left(p_note, 300));

  result := jsonb_build_object('order_id', o.id, 'status', o.status, 'version', o.version);
  perform core.idempotency_finish(p_user_id, p_key, 200::smallint, result);
  return food.result(200, result);
end;
$$;

-- Rider apps installed before this change show a Confirm button while
-- confirmed_at is null. Every route now counts as confirmed from the start,
-- so those apps show no button either.
create or replace function food.order_route(p_order uuid)
returns table (polyline6 text, distance_m int, confirmed_at timestamptz, off_route_since timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if not exists (
    select 1 from food.orders o left join food.stores s on s.id = o.store_id
    where o.id = p_order
      and (o.rider_id = me or o.customer_id = me or s.owner_id = me or core.staff_level() >= 1)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  return query
  select q.polyline6, q.distance_m, coalesce(o.route_confirmed_at, o.placed_at), o.off_route_since
  from food.orders o join core.fee_quotes q on q.id = o.quote_id
  where o.id = p_order;
end;
$$;

drop function food.rider_confirm_route(uuid);
comment on column food.orders.route_confirmed_at is
  'Not used since 2026-12-29 (D42): riders no longer confirm the route.';
