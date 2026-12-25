-- B365-034 Route confirmation and off-route warning (D17, D22).
-- * Before pick-up the rider confirms the suggested road route (the
--   cheapest route the fee was quoted on). Pick-up waits for it.
-- * After pick-up the app asks the server how far the rider's last shared
--   position is from that route. Over 300 m (Claude's pick: GPS noise and
--   parallel streets) shows a warning. Nothing here touches any fee or pay.

alter table food.orders
  add column route_confirmed_at timestamptz,
  add column off_route_since timestamptz;

-- No backfill: the rule applies only to the move to picked_up, so orders
-- already past it are not affected (and updated_at stays untouched).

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
  select q.polyline6, q.distance_m, o.route_confirmed_at, o.off_route_since
  from food.orders o join core.fee_quotes q on q.id = o.quote_id
  where o.id = p_order;
end;
$$;
revoke all on function food.order_route(uuid) from public, anon;
grant execute on function food.order_route(uuid) to authenticated;

create or replace function food.rider_confirm_route(p_order uuid)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  o food.orders;
begin
  select * into o from food.orders where id = p_order for update;
  if not found or o.rider_id is distinct from auth.uid() then
    raise exception 'not_your_job' using errcode = '42501';
  end if;
  if o.status not in ('accepted', 'preparing', 'ready') then
    raise exception 'job_not_active' using errcode = '23514';
  end if;
  if o.route_confirmed_at is null then
    update food.orders set route_confirmed_at = now() where id = p_order
    returning route_confirmed_at into o.route_confirmed_at;
  end if;
  return o.route_confirmed_at;
end;
$$;
revoke all on function food.rider_confirm_route(uuid) from public, anon;
grant execute on function food.rider_confirm_route(uuid) to authenticated;

-- How far the rider's last shared position is from the route. Returns
-- off = null when there is nothing to compare (no route line or no fresh,
-- accurate position). Records when the rider left the route for staff.
create or replace function food.rider_route_check(p_order uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  o food.orders;
  line extensions.geography;
  pos food.rider_locations;
  meters int;
  off boolean;
begin
  select * into o from food.orders where id = p_order for update;
  if not found or o.rider_id is distinct from auth.uid() then
    raise exception 'not_your_job' using errcode = '42501';
  end if;
  if o.status <> 'picked_up' then
    return jsonb_build_object('off', null);
  end if;
  select case when coalesce(q.polyline6, '') = '' then null
              else extensions.st_linefromencodedpolyline(q.polyline6, 6)::extensions.geography end
  into line from core.fee_quotes q where q.id = o.quote_id;
  select * into pos from food.rider_locations where order_id = p_order;
  if line is null or pos is null or pos.updated_at < now() - interval '2 minutes'
     or coalesce(pos.accuracy_m, 0) > 100 then
    return jsonb_build_object('off', null);
  end if;
  meters := round(extensions.st_distance(pos.position, line))::int;
  off := meters > 300;
  update food.orders
  set off_route_since = case when off then coalesce(off_route_since, now()) end
  where id = p_order and (off_route_since is null) = off;
  return jsonb_build_object('off', off, 'meters', meters);
end;
$$;
revoke all on function food.rider_route_check(uuid) from public, anon;
grant execute on function food.rider_route_check(uuid) to authenticated;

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

  who := food.actor_of(p_user_id, o);
  if who is null or not exists (
    select 1 from food.order_status_rules r
    where r.flow = o.flow and r.from_status = p_from and r.to_status = p_to and r.actor = who
  ) then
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

  -- B365-034 (D17): the rider confirms the route before pick-up.
  if p_to = 'picked_up' and o.route_confirmed_at is null then
    result := jsonb_build_object('code', 'route_not_confirmed',
      'message', 'Confirm the route on the order page first.');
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

