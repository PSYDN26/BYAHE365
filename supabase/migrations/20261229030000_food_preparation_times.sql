-- B365-072 (Sherwin, 2026-12-29, D49): restaurant food orders have times.
--   1. The store enters the preparation time when it accepts (food only).
--   2. The customer gets a confirmation and an estimated arrival.
--   3. Riders see the job when 10 minutes of preparation are left, or when the
--      store marks it ready, whichever is first.
-- Pasalubong and Express do not change: prep_minutes stays null, and null
-- times mean "as before" everywhere below.

alter table food.orders
  add column prep_minutes smallint check (prep_minutes between 1 and 120),
  add column ready_due_at timestamptz,
  add column eta_at timestamptz,
  add column rider_open_at timestamptz,
  add column riders_told_at timestamptz;
comment on column food.orders.ready_due_at is 'When the store said the food is ready (B365-072).';
comment on column food.orders.eta_at is 'Start of the 10-minute arrival window shown to the customer.';
comment on column food.orders.rider_open_at is 'Riders see the job from this time. Null = at once.';

-- Minutes before "ready" that riders see the job. No app update needed.
alter table core.dispatch_settings
  add column rider_lead_minutes smallint not null default 10 check (rider_lead_minutes between 0 and 60);

create index orders_open_to_riders_idx on food.orders (rider_open_at)
  where rider_id is null and riders_told_at is null and rider_open_at is not null;

-- ---------------------------------------------------------------- times
-- One place for every way an order moves. The drive time is the road route
-- that also sets the fee (core.fee_quotes).
create or replace function food.set_order_times()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  lead interval := make_interval(mins => (select rider_lead_minutes from core.dispatch_settings));
  drive interval := make_interval(mins => (select ceil(q.duration_s / 60.0)::int from core.fee_quotes q where q.id = new.quote_id));
begin
  if new.status = 'accepted' then
    new.ready_due_at := now() + make_interval(mins => new.prep_minutes);
    new.rider_open_at := greatest(new.ready_due_at - lead, now());
    -- A rider needs about the lead time to reach the store.
    new.eta_at := greatest(new.ready_due_at, now() + lead) + drive;
  elsif new.status = 'ready' then
    new.rider_open_at := least(new.rider_open_at, now());
    -- Ready early: maybe sooner. Ready late: later, never in the past.
    new.eta_at := greatest(least(new.eta_at, now() + lead + drive), now() + drive);
  elsif new.status = 'picked_up' then
    new.eta_at := now() + drive;
  end if;
  return new;
end;
$$;
revoke all on function food.set_order_times() from public, anon, authenticated;
create trigger orders_set_times before update of status on food.orders
  for each row when (new.status is distinct from old.status and new.prep_minutes is not null)
  execute function food.set_order_times();

create or replace function food.eta_text(p_eta timestamptz)
returns text language sql stable set search_path = '' as $$
  select to_char(p_eta at time zone 'Asia/Manila', 'FMHH12:MI') || '–'
    || to_char((p_eta + interval '10 minutes') at time zone 'Asia/Manila', 'FMHH12:MI AM')
$$;
revoke all on function food.eta_text(timestamptz) from public, anon, authenticated;

-- Null when the minutes are fine, else the refusal.
create or replace function food.prep_problem(p_minutes int)
returns jsonb language sql immutable set search_path = '' as $$
  select case
    when p_minutes is null then jsonb_build_object('code', 'prep_time_needed',
      'message', 'Choose the preparation time first. If you do not see it, refresh this page.')
    when p_minutes not between 1 and 120 then jsonb_build_object('code', 'bad_prep_time',
      'message', 'The preparation time must be 1 to 120 minutes.')
  end
$$;
revoke all on function food.prep_problem(int) from public, anon, authenticated;

-- ---------------------------------------------------------------- riders
-- Alerts the free riders one time per order, and only when the job is open.
create or replace function food.tell_riders(p_order uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  o food.orders;
begin
  update food.orders set riders_told_at = now()
  where id = p_order and rider_id is null and riders_told_at is null
    and (rider_open_at is null or rider_open_at <= now())
    and ((flow = 'store' and status in ('accepted', 'preparing', 'ready'))
      or (flow = 'express' and status = 'placed'))
  returning * into o;
  if not found then
    return false;
  end if;
  insert into core.notification_outbox (user_id, title, body, data, channel)
  select r.user_id, 'New job', 'Pick up at ' || left(o.pickup_text, 60),
    jsonb_build_object('type', 'order', 'order_id', o.id::text), 'alert'
  from core.account_roles r
  where r.role = 'delivery_rider' and r.status = 'active'
    and core.has_role(r.user_id, 'delivery_rider')
    and r.user_id <> o.customer_id
    and not exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = r.user_id)
    and not exists (select 1 from food.orders a where a.rider_id = r.user_id
      and a.status in ('accepted', 'preparing', 'ready', 'picked_up'))
  limit 300;
  return true;
end;
$$;
revoke all on function food.tell_riders(uuid) from public, anon, authenticated;

create or replace function food.open_jobs_to_riders()
returns int language sql security definer set search_path = '' as $$
  select count(*) filter (where food.tell_riders(o.id))::int
  from food.orders o
  where o.rider_id is null and o.riders_told_at is null and o.rider_open_at <= now()
    and o.status in ('accepted', 'preparing', 'ready')
$$;
revoke all on function food.open_jobs_to_riders() from public, anon, authenticated;
grant execute on function food.open_jobs_to_riders() to service_role;
select cron.schedule('open-jobs-to-riders', '* * * * *', $$select food.open_jobs_to_riders()$$);

-- Same as 20261227001000, plus the opening time and when the food is ready.
drop function food.rider_pool();
create function food.rider_pool()
 RETURNS TABLE(order_id uuid, code text, service core.service_kind, status food.order_status, pickup_text text, pickup_lat double precision, pickup_lng double precision, dropoff_lat double precision, dropoff_lng double precision, distance_m integer, rider_pay_centavos integer, cash_due_centavos integer, placed_at timestamp with time zone, store_cash_centavos integer, ready_due_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
  select o.id, o.code, o.service, o.status, o.pickup_text,
    extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
    extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
    q.distance_m, o.rider_pay_centavos, o.cash_due_centavos, o.placed_at, food.store_cash(o),
    case when o.status in ('accepted', 'preparing') then o.ready_due_at end
  from food.orders o
  join core.fee_quotes q on q.id = o.quote_id
  join food.rider_presence r on r.rider_id = (select auth.uid())
  cross join core.dispatch_settings ds
  where o.rider_id is null
    and ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
      or (o.flow = 'express' and o.status = 'placed'))
    -- B365-072: restaurant food shows near the end of the preparation.
    and (o.rider_open_at is null or o.rider_open_at <= now())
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
revoke all on function food.rider_pool() from public, anon;
grant execute on function food.rider_pool() to authenticated;

-- Same as 20261225005000, but not before the job opens.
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

  -- B365-072: the food is not nearly ready, so the job is not open yet.
  if exists (select 1 from food.orders where id = p_order_id and rider_id is null and rider_open_at > now()) then
    result := jsonb_build_object('code', 'not_open_yet',
      'message', 'The store is still preparing this order. It opens to riders when it is almost ready.');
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

-- Same as 20261229006000. Staff see "No rider yet" only after riders could
-- see the job.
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
      (extract(epoch from now() - greatest(food.status_since(o.id),
        case when o.status = 'placed' then o.change_turn_at end,
        -- "No rider yet" counts from when riders could see the job.
        case when o.rider_id is null then o.rider_open_at end)) / 60)::int as minutes,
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
      -- The store waits for the customer: not late.
      and not (o.status = 'placed' and o.change_turn is not distinct from 'customer')
  ) x
  where x.reason is not null and x.minutes >= x.limit_min
  order by x.minutes desc
  limit 200;
end;
$$;

-- ---------------------------------------------------------------- accept
-- Same as 20261229006000, plus the preparation time (restaurant food only).
drop function food.order_move(uuid, uuid, uuid, food.order_status, food.order_status, text);
create function food.order_move(
  p_user_id uuid,
  p_key uuid,
  p_order_id uuid,
  p_from food.order_status,
  p_to food.order_status,
  p_note text default null,
  p_prep_minutes int default null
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
  req text := md5(p_order_id::text || p_from::text || p_to::text || coalesce(p_prep_minutes::text, ''));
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

  -- B365-069: an item change is open. The customer chooses first (until
  -- change_until), then the store checks the new items, which also accepts.
  if p_to = 'accepted' and o.change_turn = 'customer' and o.change_until > now() then
    result := jsonb_build_object('code', 'waiting_customer',
      'message', 'Wait for the customer to choose. You can accept when they answer.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  elsif p_to = 'accepted' and o.change_turn = 'store' then
    result := jsonb_build_object('code', 'check_new_items',
      'message', 'Check the new items first, then confirm them.');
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

  -- B365-072: a restaurant says how long the food takes when it accepts.
  if p_to = 'accepted' and o.service = 'food' and food.prep_problem(p_prep_minutes) is not null then
    result := food.prep_problem(p_prep_minutes);
    perform core.idempotency_finish(p_user_id, p_key, 422::smallint, result);
    return food.result(422, result);
  end if;

  update food.orders
  set prep_minutes = case when p_to = 'accepted' and service = 'food' then p_prep_minutes else prep_minutes end,
      status = p_to, version = version + 1
  where id = o.id and status = p_from
  returning * into o;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
  values (o.id, p_from, p_to, p_user_id, who, left(p_note, 300));

  result := jsonb_build_object('order_id', o.id, 'status', o.status, 'version', o.version);
  perform core.idempotency_finish(p_user_id, p_key, 200::smallint, result);
  return food.result(200, result);
end;
$$;
revoke all on function food.order_move(uuid, uuid, uuid, food.order_status, food.order_status, text, int) from public, anon, authenticated;
grant execute on function food.order_move(uuid, uuid, uuid, food.order_status, food.order_status, text, int) to service_role;

drop function food.store_confirm_items(uuid, uuid, uuid[]);
create function food.store_confirm_items(p_order uuid, p_key uuid, p_missing uuid[] default '{}',
  p_prep_minutes int default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := (select auth.uid());
  idem core.idempotency_result;
  o food.orders;
  names text;
  result jsonb;
  refuse text;
  refuse_msg text;
  missing uuid[] := coalesce(p_missing, '{}');
begin
  if uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  idem := core.idempotency_begin(uid, p_key, 'orders.confirm_items',
    rpad(md5(p_order::text || missing::text || coalesce(p_prep_minutes::text, '')), 64, '0'));
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome <> 'new' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Please wait.'));
  end if;

  select * into o from food.orders where id = p_order for update;
  if not found or not ('merchant' = any (food.actors_of(uid, o))) then
    refuse := 'not_allowed'; refuse_msg := 'You cannot do that for this order.';
  elsif o.status <> 'placed' or o.change_turn is distinct from 'store' then
    refuse := 'already_moved'; refuse_msg := 'This order was already updated.';
  elsif not exists (select 1 from food.order_items i
      where i.order_id = o.id and i.is_available and not (i.id = any (missing))) then
    refuse := 'all_items_missing'; refuse_msg := 'All items are not available. Please decline.';
  elsif o.service = 'food' and food.prep_problem(p_prep_minutes) is not null then
    refuse := food.prep_problem(p_prep_minutes) ->> 'code';
    refuse_msg := food.prep_problem(p_prep_minutes) ->> 'message';
  end if;
  if refuse is not null then
    result := jsonb_build_object('code', refuse, 'message', refuse_msg);
    perform core.idempotency_finish(uid, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  with gone as (
    update food.order_items set is_available = false
    where order_id = o.id and is_available and id = any (missing)
    returning name
  )
  select string_agg(name, ', ') into names from gone;
  update food.orders set change_turn = 'done', change_turn_at = now(),
    prep_minutes = case when service = 'food' then p_prep_minutes end, status = 'accepted' where id = o.id;
  o := food.recount_order(o.id);
  if names is not null then
    perform food.chat_note(o.id, 'Also not available: ' || names || '. Removed from the order.');
    perform food.notify_item_change(o, 'customer', 'Accepted without: ' || left(names, 80)
      || '. Cash to pay the rider: ' || food.peso(o.cash_due_centavos) || '.');
  end if;
  -- Tells the customer, writes the chat line and calls the riders.
  insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
  values (o.id, 'placed', 'accepted', uid, 'merchant', 'new items confirmed');

  result := jsonb_build_object('order_id', o.id, 'status', o.status,
    'items_total_centavos', o.items_total_centavos, 'cash_due_centavos', o.cash_due_centavos);
  perform core.idempotency_finish(uid, p_key, 200::smallint, result);
  return food.result(200, result);
end;
$$;
revoke all on function food.store_confirm_items(uuid, uuid, uuid[], int) from public, anon;
grant execute on function food.store_confirm_items(uuid, uuid, uuid[], int) to authenticated;

-- ---------------------------------------------------------------- messages
-- Same as 20261228002000, plus the times, the new-order sound and riders told
-- when the job opens.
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
      when new.to_status = 'accepted' and o.eta_at is not null then 'The store confirmed your order. Preparation: about '
        || o.prep_minutes || ' minutes. Arrives about ' || food.eta_text(o.eta_at) || '.'
      when new.to_status = 'accepted' then 'Your order was accepted.'
      when new.to_status = 'preparing' then 'The store is preparing your order.'
      when new.to_status = 'ready' then 'Your order is ready for pick-up.'
      when new.to_status = 'picked_up' and o.eta_at is not null then 'Your order is on the way. Arrives about '
        || food.eta_text(o.eta_at) || '.'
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
      data || owner_app || '{"sound":"new_order"}'::jsonb, 'alert');
  elsif owner is not null and new.to_status = 'cancelled' and new.actor in ('customer', 'system') then
    perform core.notify(owner, 'Order ' || o.code, 'The order was cancelled.', data || owner_app);
  end if;

  -- Rider: told when the customer cancels their job.
  if o.rider_id is not null and new.to_status = 'cancelled' then
    perform core.notify(o.rider_id, 'Job ' || o.code, 'This job was cancelled.', data, 'alert');
  end if;

  -- Riders: a new job enters the pool (store accepted, or express placed).
  -- Restaurant food waits until it is almost ready (B365-072): then the cron
  -- job or the store's "Ready" tells them.
  if (o.flow = 'store' and new.to_status = 'accepted')
    or (o.flow = 'express' and new.to_status = 'placed')
    or (new.to_status = 'ready' and o.rider_open_at is not null) then
    perform food.tell_riders(o.id);
  end if;
  return new;
end;
$$;

-- Same as 20261221004000, plus the preparation time.
create or replace function food.status_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  express boolean := (select flow = 'express' from food.orders where id = new.order_id);
  msg text;
  prep int := (select prep_minutes from food.orders where id = new.order_id);
begin
  msg := case
    when new.note = 'rider assigned' then 'A rider is assigned to this order.'
    when new.to_status = 'awaiting_deposit' then
      'Large order: please pay the deposit to the store and send a photo of the receipt here.'
    when new.to_status = 'placed' and express then 'Looking for a rider.'
    when new.to_status = 'placed' then 'Order sent to the store.'
    when new.to_status = 'accepted' and prep is not null then 'Order accepted. Preparation: about ' || prep || ' minutes.'
    when new.to_status = 'accepted' then 'Order accepted.'
    when new.to_status = 'preparing' then 'The store is preparing your order.'
    when new.to_status = 'ready' then 'Ready for pick-up.'
    when new.to_status = 'picked_up' then 'Picked up. You now chat with the rider.'
    when new.to_status = 'delivered' then 'Delivered. This chat is now read-only.'
    when new.to_status = 'declined' then 'The store declined the order.'
    when new.to_status = 'cancelled' then 'The order was cancelled.'
  end;
  if msg is not null then
    insert into food.order_messages (order_id, sender, kind, body)
    values (new.order_id, 'system', 'system', msg);
  end if;
  return new;
end;
$$;
