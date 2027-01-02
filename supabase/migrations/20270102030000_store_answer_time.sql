-- B365-115 (Sherwin, 2027-01-02, D66): an order the store never answers is
-- declined automatically, so nobody waits for hours.
--   - Time: core.dispatch_settings.store_answer_minutes, changed by staff in
--     Service areas > Riders and dispatch.
--   - The clock starts again when an item change gives the turn back to the
--     store, and stops while the customer chooses.
--   - An order with a deposit is left alone: the store already confirmed that
--     money, so staff see it in the late list and call the store.

alter table core.dispatch_settings
  add column store_answer_minutes smallint not null default 10 check (store_answer_minutes between 3 and 60);

insert into food.order_status_rules (flow, from_status, to_status, actor)
values ('store', 'placed', 'declined', 'system');

create index orders_store_wait_idx on food.orders (placed_at)
  where status = 'placed' and flow = 'store';

create function food.decline_unanswered()
returns int
language plpgsql security definer set search_path = '' as $$
declare
  wait_min int := (select store_answer_minutes from core.dispatch_settings);
  o food.orders;
  n int := 0;
begin
  for o in select * from food.orders x
    where x.status = 'placed' and x.flow = 'store' and x.deposit_centavos = 0
      and x.change_turn is distinct from 'customer'
      and x.placed_at <= now() - make_interval(mins => wait_min)
      and greatest(food.status_since(x.id), x.change_turn_at) <= now() - make_interval(mins => wait_min)
    for update skip locked
  loop
    n := n + 1;
    update food.orders set status = 'declined', version = version + 1 where id = o.id;
    insert into food.order_events (order_id, from_status, to_status, actor, note)
    values (o.id, 'placed', 'declined', 'system', 'No answer from the store in ' || wait_min || ' minutes.');
  end loop;
  return n;
end;
$$;
revoke all on function food.decline_unanswered() from public, anon, authenticated;
grant execute on function food.decline_unanswered() to service_role;
select cron.schedule('decline-unanswered', '* * * * *', $$select food.decline_unanswered()$$);

-- Same as 20261229040000, but staff are warned at half of the answer time, so
-- they can still call the store before the order is declined.
create or replace function food.admin_late_orders()
returns table (order_id uuid, code text, status food.order_status, service core.service_kind,
               rider_id uuid, reason text, minutes int, fulfilment text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return query
  select x.id, x.code, x.status, x.service, x.rider_id, x.reason, x.minutes, x.fulfilment from (
    select o.id, o.code, o.status, o.service, o.rider_id, o.fulfilment,
      (extract(epoch from now() - greatest(food.status_since(o.id),
        case when o.status = 'placed' then o.change_turn_at end,
        -- "No rider yet" counts from when riders could see the job.
        case when o.rider_id is null then o.rider_open_at end)) / 60)::int as minutes,
      case
        when o.flow = 'store' and o.status = 'placed' then 'Store has not accepted'
        when o.fulfilment = 'pickup' then case when o.status = 'ready' then 'Customer has not collected' end
        when o.rider_id is null and (o.status in ('accepted', 'preparing', 'ready')
             or (o.flow = 'express' and o.status = 'placed')) then 'No rider yet'
        when o.status = 'ready' then 'Waiting for pick-up'
        when o.status = 'picked_up' then 'Delivery taking long'
      end as reason,
      case
        when o.flow = 'store' and o.status = 'placed' then
          (select ceil(d.store_answer_minutes / 2.0)::int from core.dispatch_settings d)
        when o.fulfilment = 'pickup' then 60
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

-- Same as 20261229040000, plus the words for an automatic decline.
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
    steps := case when o.flow = 'express' then 4 when o.fulfilment = 'pickup' then 5 else 6 end;
    step := case
      when o.flow = 'express' then case new.to_status
        when 'placed' then 1 when 'accepted' then 2 when 'picked_up' then 3 when 'delivered' then 4 end
      else case new.to_status
        when 'placed' then 1 when 'accepted' then 2 when 'preparing' then 3
        when 'ready' then 4 when 'picked_up' then 5 when 'delivered' then steps end
    end;
    msg := case
      when new.note = 'rider assigned' and o.flow = 'express' then 'A rider is coming to pick up your parcel.'
      when new.note = 'rider assigned' then 'A rider is assigned to your order.'
      when new.to_status = 'placed' then 'The store confirmed your deposit.'
      when new.to_status = 'accepted' and o.fulfilment = 'pickup' and o.ready_due_at is not null then
        'The store confirmed your order. Ready for you at about '
        || to_char(o.ready_due_at at time zone 'Asia/Manila', 'FMHH12:MI AM') || '.'
      when new.to_status = 'ready' and o.fulfilment = 'pickup' then 'Your order is ready. Collect it at '
        || left(o.pickup_text, 80) || '. Show ' || o.code || ' and pay ' || food.peso(o.cash_due_centavos) || '.'
      when new.to_status = 'delivered' and o.fulfilment = 'pickup' then 'Collected. Thank you!'
      when new.to_status = 'accepted' and o.eta_at is not null then 'The store confirmed your order. Preparation: about '
        || o.prep_minutes || ' minutes. Arrives about ' || food.eta_text(o.eta_at) || '.'
      when new.to_status = 'accepted' then 'Your order was accepted.'
      when new.to_status = 'preparing' then 'The store is preparing your order.'
      when new.to_status = 'ready' then 'Your order is ready for pick-up.'
      when new.to_status = 'picked_up' and o.eta_at is not null then 'Your order is on the way. Arrives about '
        || food.eta_text(o.eta_at) || '.'
      when new.to_status = 'picked_up' then 'Your order is on the way.'
      when new.to_status = 'delivered' then 'Delivered. Thank you!'
      when new.to_status = 'declined' and new.actor = 'system' then
        'The store did not answer in time, so your order was declined. You pay nothing. Please try another store.'
      when new.to_status = 'declined' then 'The store could not take your order.'
      when new.to_status = 'cancelled' then 'Your order was cancelled.'
      else 'Your order was updated.'
    end;
    perform core.notify(o.customer_id, 'Order ' || o.code,
      case when step is null then msg else 'Step ' || step || ' of ' || steps || ': ' || msg end,
      data || jsonb_build_object('collapse', 'order-' || o.id::text,
        'step', coalesce(step, 0), 'steps', steps,
        'final', new.to_status in ('delivered', 'declined', 'cancelled')),
      -- Ready to collect: the customer must act, so it rings.
      case when new.to_status = 'ready' and o.fulfilment = 'pickup' then 'alert' else 'default' end);
  end if;

  -- Merchant: new orders are LOUD (alert channel), customer cancels too.
  if owner is not null and new.to_status in ('placed', 'awaiting_deposit') and new.actor = 'customer' then
    perform core.notify(owner, 'New order ' || o.code,
      case when new.to_status = 'awaiting_deposit' then 'Large order: waiting for the deposit.' when o.fulfilment = 'pickup' then 'Customer pick-up, no rider. Open Byahe365 to accept.' else 'Open Byahe365 to accept.' end,
      data || owner_app || '{"sound":"new_order"}'::jsonb, 'alert');
  elsif owner is not null and new.to_status = 'cancelled' and new.actor in ('customer', 'system') then
    perform core.notify(owner, 'Order ' || o.code, 'The order was cancelled.', data || owner_app);
  elsif owner is not null and new.to_status = 'declined' and new.actor = 'system' then
    perform core.notify(owner, 'Order ' || o.code, 'Declined automatically: the store did not answer in time.', data || owner_app);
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

create or replace function food.status_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  express boolean := (select flow = 'express' from food.orders where id = new.order_id);
  msg text;
  collect boolean := (select fulfilment = 'pickup' from food.orders where id = new.order_id);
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
    when new.to_status = 'ready' and collect then 'Ready. The customer can collect it at the store.'
    when new.to_status = 'delivered' and collect then 'Collected. This chat is now read-only.'
    when new.to_status = 'ready' then 'Ready for pick-up.'
    when new.to_status = 'picked_up' then 'Picked up. You now chat with the rider.'
    when new.to_status = 'delivered' then 'Delivered. This chat is now read-only.'
    when new.to_status = 'declined' and new.actor = 'system' then
      'The store did not answer in time. The order was declined automatically.'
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

-- Same as 20261222012000, plus the answer time. Null keeps the saved time, so
-- an open page from before this change still saves.
drop function core.admin_save_dispatch_settings(boolean, int);
create function core.admin_save_dispatch_settings(p_pause_without_riders boolean, p_rider_job_radius_m int,
  p_store_answer_minutes int default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform core.require_staff(2);
  if p_pause_without_riders is null or p_rider_job_radius_m is null
     or p_rider_job_radius_m not between 1000 and 30000
     or p_store_answer_minutes not between 3 and 60 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  update core.dispatch_settings set
    pause_without_riders = p_pause_without_riders,
    rider_job_radius_m = p_rider_job_radius_m,
    store_answer_minutes = coalesce(p_store_answer_minutes, store_answer_minutes),
    updated_at = now()
  where id;
  perform core.audit('dispatch.settings', 'dispatch_settings', 'singleton',
    jsonb_build_object('pause_without_riders', p_pause_without_riders, 'rider_job_radius_m', p_rider_job_radius_m,
      'store_answer_minutes', p_store_answer_minutes));
end;
$$;
revoke all on function core.admin_save_dispatch_settings(boolean, int, int) from public, anon;
grant execute on function core.admin_save_dispatch_settings(boolean, int, int) to authenticated;
