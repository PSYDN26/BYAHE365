-- B365-056 (Sherwin, 2026-12-28): a store owner may order from their own store
-- with the same number. Before, one person had one role per order. Now the
-- server looks at every role a person has on an order, and each step, message
-- and alert is saved under the role that did it.
-- Still not allowed: delivering your own order or your own store's order, and
-- rating your own store.

-- Every role this person has on the order (staff act as staff only).
create or replace function food.actors_of(p_user_id uuid, p_order food.orders)
returns food.actor_kind[]
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p.role in ('admin_manager', 'admin_executive', 'super_admin', 'csr') and p.status = 'active'
      then array['admin']::food.actor_kind[]
    else array_remove(array[
      case when p_order.customer_id = p_user_id then 'customer'::food.actor_kind end,
      case when p_order.rider_id = p_user_id then 'rider'::food.actor_kind end,
      case when core.has_role(p_user_id, 'merchant') and exists (
        select 1 from food.stores s where s.id = p_order.store_id and s.owner_id = p_user_id
      ) then 'merchant'::food.actor_kind end
    ], null)
  end
  from core.profiles p where p.id = p_user_id;
$$;
revoke all on function food.actors_of(uuid, food.orders) from public, anon, authenticated;
grant execute on function food.actors_of(uuid, food.orders) to service_role;

-- Same as 20261222009000, without the own-store block.
create or replace function food.orders_dispatch_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  q core.fee_quotes;
  limit_m int;
  st jsonb;
begin
  select * into q from core.fee_quotes where id = new.quote_id;
  if new.store_id is not null then
    select delivery_limit_m into limit_m from food.stores where id = new.store_id;
    -- Road distance from the quote (OSRM), never straight-line.
    if q.distance_m > limit_m then
      raise exception 'beyond_store_limit' using errcode = '22023';
    end if;
  end if;
  st := core.service_status(q.service,
    extensions.st_y(q.pickup::extensions.geometry), extensions.st_x(q.pickup::extensions.geometry));
  if st ->> 'code' = 'no_riders' then
    raise exception 'no_riders_online' using errcode = '22023';
  elsif st ->> 'code' <> 'ok' then
    raise exception '%', st ->> 'code' using errcode = '22023';
  end if;
  return new;
end;
$$;

-- Same as 20261225007000, but the step decides which role acts.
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

-- Same as 20261221002000, for any order of the person's store.
create or replace function food.mark_items_unavailable(
  p_user_id uuid,
  p_order_id uuid,
  p_item_ids uuid[]
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
  total int;
begin
  select * into o from food.orders where id = p_order_id for update;
  if not found or not ('merchant' = any (food.actors_of(p_user_id, o))) or o.status <> 'placed' then
    return food.result(403, jsonb_build_object('code', 'not_allowed', 'message', 'You cannot change this order now.'));
  end if;

  update food.order_items set is_available = not (id = any (p_item_ids)) where order_id = o.id;
  select coalesce(sum(unit_price_centavos * qty) filter (where is_available), 0) into total
  from food.order_items where order_id = o.id;

  update food.orders set
    items_total_centavos = total,
    cash_due_centavos = greatest(total + delivery_fee_centavos - deposit_centavos, 0),
    version = version + 1
  where id = o.id
  returning * into o;

  return food.result(200, jsonb_build_object('order_id', o.id, 'items_total_centavos', o.items_total_centavos,
    'cash_due_centavos', o.cash_due_centavos, 'all_missing', total = 0));
end;
$$;

-- Same as 20261221004000, plus p_as.
drop function food.send_message(uuid, text, text, text);
create or replace function food.send_message(
  p_order_id uuid,
  p_body text,
  p_photo_path text default null,
  p_kind text default 'text',
  p_as text default null
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  o food.orders;
  who food.actor_kind;
  new_id bigint;
begin
  select * into o from food.orders where id = p_order_id;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  who := food.chat_actor(uid, o);
  -- The owner of the store who is also the customer: the app says which side
  -- is writing. Without p_as (older apps) it stays the customer.
  if p_as = 'merchant' and who = 'customer' then
    if not ('merchant' = any (food.actors_of(uid, o))) or o.status = 'picked_up' then
      raise exception 'chat_closed' using errcode = '42501';
    end if;
    who := 'merchant';
  end if;
  if who is null then
    raise exception 'chat_closed' using errcode = '42501';
  end if;
  if p_kind not in ('text', 'deposit_proof') then
    raise exception 'bad_kind' using errcode = '22023';
  end if;
  if p_kind = 'deposit_proof' and (who <> 'customer' or o.status <> 'awaiting_deposit' or p_photo_path is null) then
    raise exception 'no_deposit_needed' using errcode = '42501';
  end if;
  -- Photos must be in this order's chat folder.
  if p_photo_path is not null and p_photo_path not like p_order_id::text || '/%' then
    raise exception 'bad_photo' using errcode = '22023';
  end if;
  if coalesce(char_length(trim(p_body)), 0) = 0 and p_photo_path is null then
    raise exception 'empty' using errcode = '22023';
  end if;
  -- Flood guard: 20 messages a minute per person.
  if (select count(*) from food.order_messages
      where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'slow_down' using errcode = '54000';
  end if;

  insert into food.order_messages (order_id, sender_id, sender, kind, body, photo_path)
  values (p_order_id, uid, who, p_kind, nullif(trim(p_body), ''), p_photo_path)
  returning id into new_id;
  return new_id;
end;
$$;
revoke all on function food.send_message(uuid, text, text, text, text) from public, anon;
grant execute on function food.send_message(uuid, text, text, text, text) to authenticated;

-- Same as 20261221005000, but by the role that wrote the message.
create or replace function food.notify_chat_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
  owner uuid;
  title text;
  data jsonb;
  owner_app jsonb;
begin
  if new.kind = 'system' then
    return new;
  end if;
  select * into o from food.orders where id = new.order_id;
  select owner_id into owner from food.stores where id = o.store_id;
  data := jsonb_build_object('type', 'chat', 'order_id', o.id::text);
  -- An owner who ordered here: customer alerts go to the Customer app, store
  -- alerts to the store page.
  owner_app := case when owner = o.customer_id then '{"to_app":"web"}'::jsonb else '{}'::jsonb end;
  title := case new.sender when 'merchant' then 'Message from the store'
    when 'rider' then 'Message from the rider' else 'Message from the customer' end;
  if new.sender <> 'customer' then
    perform core.notify(o.customer_id, title, left(coalesce(new.body, 'Photo'), 120), data);
  end if;
  if owner is not null and new.sender <> 'merchant' and o.status not in ('picked_up', 'delivered') then
    perform core.notify(owner, title || ' (' || o.code || ')', left(coalesce(new.body, 'Photo'), 120), data || owner_app,
      case when new.kind = 'deposit_proof' then 'alert' else 'default' end);
  end if;
  if o.rider_id is not null and new.sender <> 'rider' then
    perform core.notify(o.rider_id, title, left(coalesce(new.body, 'Photo'), 120), data);
  end if;
  return new;
end;
$$;

-- Same as 20261226002000, but the owner's own order is told apart per app.
create or replace function food.notify_order_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  o food.orders;
  owner uuid;
  data jsonb;
  owner_app jsonb;
  step int;
  steps int;
  msg text;
begin
  select * into o from food.orders where id = new.order_id;
  select owner_id into owner from food.stores where id = o.store_id;
  data := jsonb_build_object('type', 'order', 'order_id', o.id::text);
  -- An owner who ordered here: customer alerts go to the Customer app, store
  -- alerts to the store page.
  owner_app := case when owner = o.customer_id then '{"to_app":"web"}'::jsonb else '{}'::jsonb end;

  -- Customer (B365-049): ONE notification per order that is replaced at
  -- each step (data.collapse becomes the Android tag, the APNs collapse id
  -- and the web notification tag), so it reads like a live progress card
  -- even when the app is closed.
  if new.actor <> 'customer' then
    steps := case when o.flow = 'express' then 4 else 6 end;
    step := case
      when o.flow = 'express' then case new.to_status
        when 'placed' then 1 when 'accepted' then 2 when 'picked_up' then 3 when 'delivered' then 4 end
      else case new.to_status
        when 'placed' then 1 when 'accepted' then 2 when 'preparing' then 3
        when 'ready' then 4 when 'picked_up' then 5 when 'delivered' then 6 end
    end;
    msg := case
      when new.note = 'rider assigned' and o.flow = 'express' then 'A rider is coming to pick up your parcel.'
      when new.note = 'rider assigned' then 'A rider is assigned to your order.'
      when new.to_status = 'placed' then 'The store confirmed your deposit.'
      when new.to_status = 'accepted' then 'Your order was accepted.'
      when new.to_status = 'preparing' then 'The store is preparing your order.'
      when new.to_status = 'ready' then 'Your order is ready for pick-up.'
      when new.to_status = 'picked_up' then 'Your order is on the way.'
      when new.to_status = 'delivered' then 'Delivered. Thank you!'
      when new.to_status = 'declined' then 'The store could not take your order.'
      when new.to_status = 'cancelled' then 'Your order was cancelled.'
      else 'Your order was updated.'
    end;
    perform core.notify(o.customer_id, 'Order ' || o.code,
      case when step is null then msg else 'Step ' || step || ' of ' || steps || ': ' || msg end,
      data || jsonb_build_object('collapse', 'order-' || o.id::text,
        'step', coalesce(step, 0), 'steps', steps,
        'final', new.to_status in ('delivered', 'declined', 'cancelled')));
  end if;

  -- Merchant: new orders are LOUD (alert channel), customer cancels too.
  if owner is not null and new.to_status in ('placed', 'awaiting_deposit') and new.actor = 'customer' then
    perform core.notify(owner, 'New order ' || o.code,
      case when new.to_status = 'awaiting_deposit' then 'Large order: waiting for the deposit.' else 'Open Byahe365 to accept.' end,
      data || owner_app, 'alert');
  elsif owner is not null and new.to_status = 'cancelled' and new.actor in ('customer', 'system') then
    perform core.notify(owner, 'Order ' || o.code, 'The order was cancelled.', data || owner_app);
  end if;

  -- Rider: told when the customer cancels their job.
  if o.rider_id is not null and new.to_status = 'cancelled' then
    perform core.notify(o.rider_id, 'Job ' || o.code, 'This job was cancelled.', data, 'alert');
  end if;

  -- Riders: a new job enters the pool (store accepted, or express placed).
  if o.rider_id is null and (
       (o.flow = 'store' and new.to_status = 'accepted')
    or (o.flow = 'express' and new.to_status = 'placed')) then
    insert into core.notification_outbox (user_id, title, body, data, channel)
    select r.user_id, 'New job', 'Pick up at ' || left(o.pickup_text, 60), data, 'alert'
    from core.account_roles r
    where r.role = 'delivery_rider' and r.status = 'active'
      and core.has_role(r.user_id, 'delivery_rider')
      and r.user_id <> o.customer_id
      and not exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = r.user_id)
      and not exists (select 1 from food.orders a where a.rider_id = r.user_id
        and a.status in ('accepted', 'preparing', 'ready', 'picked_up'))
    limit 300;
  end if;
  return new;
end;
$$;

-- Same as 20261225008000, but not for your own store.
create or replace function food.rate_order(p_order uuid, p_stars int, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
  delivered_at timestamptz;
  s food.stores;
begin
  select * into o from food.orders where id = p_order;
  if not found or o.customer_id is distinct from auth.uid() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if o.store_id is null or o.status <> 'delivered' then
    raise exception 'cannot_rate' using errcode = '22023';
  end if;
  if exists (select 1 from food.stores x where x.id = o.store_id and x.owner_id = o.customer_id) then
    raise exception 'own_store' using errcode = '42501';
  end if;
  if p_stars is null or p_stars not between 1 and 5 then
    raise exception 'bad_stars' using errcode = '22023';
  end if;
  select max(at) into delivered_at from food.order_events where order_id = o.id and to_status = 'delivered';
  if coalesce(delivered_at, o.updated_at) < now() - interval '7 days' then
    raise exception 'too_late' using errcode = '22023';
  end if;
  begin
    insert into food.store_ratings (order_id, store_id, customer_id, stars, note)
    values (o.id, o.store_id, o.customer_id, p_stars, nullif(left(btrim(coalesce(p_note, '')), 300), ''));
  exception when unique_violation then
    raise exception 'already_rated' using errcode = '23505';
  end;
  update food.stores st set
    rating_count = x.n,
    rating_avg = round(x.avg, 1)
  from (select count(*)::int as n, avg(stars)::numeric as avg from food.store_ratings where store_id = o.store_id) x
  where st.id = o.store_id
  returning st.* into s;
  return jsonb_build_object('rating_avg', s.rating_avg, 'rating_count', s.rating_count);
end;
$$;
