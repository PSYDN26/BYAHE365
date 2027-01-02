-- B365-118 (Sherwin, 2027-01-02, D67): a store can let new orders accept
-- themselves (the Auto accept switch in Live orders).
--   - Off at first. The store switches it, staff do not.
--   - Restaurant food uses the store's usual preparing time (stores.prep_minutes).
--   - It works only while an order page (POS or one phone) of the store is
--     open. With no page open the order waits as before, rings by push and is
--     declined after the store answer time (D66), so nobody waits for a
--     closed shop.
--   - An order with a deposit still needs the store to confirm the money first.

alter table food.stores add column auto_accept boolean not null default false;
comment on column food.stores.auto_accept is 'New orders are accepted by the system while an order page is open (B365-118).';
grant update (auto_accept) on food.stores to authenticated;

alter table food.orders add column auto_accepted boolean not null default false;
comment on column food.orders.auto_accepted is 'The system accepted it for the store (B365-118).';

insert into food.order_status_rules (flow, from_status, to_status, actor)
values ('store', 'placed', 'accepted', 'system');

-- The one rule for "this order accepts itself". An open page reports every
-- minute (food.store_mode_heartbeat); front of house does not take orders.
create function food.auto_accepts(o food.orders)
returns boolean language sql stable security definer set search_path = '' as $$
  select o.flow = 'store' and o.status = 'placed' and o.change_turn is null
    and exists (select 1 from food.stores s
      join food.store_devices d on d.store_id = s.id
      where s.id = o.store_id and s.auto_accept and s.status = 'live'
        and d.mode in ('pos', 'one_phone') and d.seen_at > now() - interval '5 minutes')
$$;
revoke all on function food.auto_accepts(food.orders) from public, anon, authenticated;

create function food.auto_accept_order()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  o food.orders;
begin
  select * into o from food.orders where id = new.order_id for update;
  if not food.auto_accepts(o) then
    return null;
  end if;
  -- orders_set_times fills the ready, rider and arrival times.
  update food.orders x set status = 'accepted', auto_accepted = true, version = x.version + 1,
    prep_minutes = case when x.service = 'food' then (select s.prep_minutes from food.stores s where s.id = x.store_id) end
  where x.id = o.id;
  insert into food.order_events (order_id, from_status, to_status, actor, note)
  values (o.id, 'placed', 'accepted', 'system', 'Accepted automatically');
  return null;
end;
$$;
revoke all on function food.auto_accept_order() from public, anon, authenticated;
-- Triggers run by name: after order_events_notify and order_events_status_message,
-- so "sent to the store" comes before "accepted".
create trigger order_events_z_auto_accept after insert on food.order_events
  for each row when (new.to_status = 'placed')
  execute function food.auto_accept_order();

-- Same as 20270102030000, plus the store's words for an order that accepts itself.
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
      case when new.to_status = 'awaiting_deposit' then 'Large order: waiting for the deposit.'
        when food.auto_accepts(o) then 'Accepted automatically. Please start preparing it.'
        when o.fulfilment = 'pickup' then 'Customer pick-up, no rider. Open Byahe365 to accept.' else 'Open Byahe365 to accept.' end,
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
