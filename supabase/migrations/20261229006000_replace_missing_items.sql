-- B365-069 (Sherwin, 2026-12-29, D46): when the store does not have an item,
-- the customer can replace it or add other items, ONE time per order. The
-- store checks the new items, and that check also accepts the order.
--
-- Whose turn it is (food.orders.change_turn), only while status = placed:
--   null      no item was marked
--   customer  replace, add, or continue without it, until change_until
--   store     check the new items and accept
--   done      the one change is used; the store accepts or declines as usual
-- No answer in time = continue without the item (cancel when nothing is left).
-- Riders get the job only after Accept, so they only see the final list.

alter table food.orders
  add column change_turn text check (change_turn in ('customer', 'store', 'done')),
  add column change_until timestamptz,
  add column change_turn_at timestamptz;
alter table food.order_items
  add column added_later boolean not null default false;
comment on column food.order_items.added_later is
  'The customer added this line in the one-time item change (B365-069).';

-- Minutes the customer has to choose. Change it here, no app update needed.
alter table core.dispatch_settings
  add column item_change_minutes smallint not null default 10 check (item_change_minutes between 2 and 60);

create index orders_change_wait_idx on food.orders (change_until)
  where status = 'placed' and change_turn = 'customer';

-- ---------------------------------------------------------------- helpers
create or replace function food.peso(p_centavos int)
returns text language sql immutable set search_path = '' as $$
  select '₱' || to_char(p_centavos / 100.0, 'FM999,999,990.00')
$$;
revoke all on function food.peso(int) from public, anon, authenticated;

-- Totals from the lines the order still has. The rider always collects the
-- delivery fee. When the customer already paid the store more than the new
-- items total, the store gives the difference back itself (outside the app).
create or replace function food.recount_order(p_order uuid)
returns food.orders language sql security definer set search_path = '' as $$
  update food.orders o set
    items_total_centavos = t.total,
    discount_centavos = t.discount,
    cash_due_centavos = o.delivery_fee_centavos + greatest(t.total - o.deposit_centavos, 0),
    version = o.version + 1
  from (
    select coalesce(sum(i.unit_price_centavos * i.qty), 0)::int as total,
      coalesce(sum((coalesce(i.list_price_centavos, i.unit_price_centavos) - i.unit_price_centavos) * i.qty), 0)::int as discount
    from food.order_items i where i.order_id = p_order and i.is_available
  ) t
  where o.id = p_order
  returning o.*
$$;
revoke all on function food.recount_order(uuid) from public, anon, authenticated;

create or replace function food.notify_item_change(p_order food.orders, p_to food.actor_kind, p_text text, p_channel text default 'alert')
returns void language plpgsql security definer set search_path = '' as $$
declare
  owner uuid;
  data jsonb := jsonb_build_object('type', 'order', 'order_id', p_order.id::text,
    'collapse', 'items-' || p_order.id::text);
begin
  if p_to = 'customer' then
    perform core.notify(p_order.customer_id, 'Order ' || p_order.code, p_text, data, p_channel);
    return;
  end if;
  select owner_id into owner from food.stores where id = p_order.store_id;
  -- An owner who ordered here gets the store alerts on the store page.
  perform core.notify(owner, 'Order ' || p_order.code, p_text,
    data || case when owner = p_order.customer_id then '{"to_app":"web"}'::jsonb else '{}'::jsonb end, p_channel);
end;
$$;
revoke all on function food.notify_item_change(food.orders, food.actor_kind, text, text) from public, anon, authenticated;

-- A line in the order chat, so everyone can read later what happened.
create or replace function food.chat_note(p_order uuid, p_text text)
returns void language sql security definer set search_path = '' as $$
  insert into food.order_messages (order_id, sender, kind, body) values (p_order, 'system', 'system', left(p_text, 1000))
$$;
revoke all on function food.chat_note(uuid, text) from public, anon, authenticated;

-- The new lines with prices from the menu and the same discount rules as
-- place_order. Refuses items the store does not have, also the ones it just
-- marked on this order.
create or replace function food.item_change_lines(p_order food.orders, p_items jsonb)
returns table (menu_item_id uuid, name text, qty int, list_price int, unit_price int, percent int, promotion_id uuid)
language plpgsql stable security definer set search_path = '' as $$
declare
  n int;
begin
  select count(*) into n from jsonb_array_elements(p_items);
  if n + (select count(*) from food.order_items i where i.order_id = p_order.id and i.is_available) > 50 then
    raise exception 'too_many_items' using errcode = '22023';
  end if;
  return query
  select m.id, m.name, e.qty, m.price_centavos, food.discounted(m.price_centavos, d.percent),
    coalesce(d.percent, 0)::int, d.promotion_id
  from (select (x ->> 'menu_item_id')::uuid as id, sum((x ->> 'qty')::int)::int as qty
        from jsonb_array_elements(p_items) x group by 1) e
  join food.menu_items m on m.id = e.id and m.store_id = p_order.store_id and m.is_available
  left join lateral food.item_discount(m.id, p_order.store_id, p_order.voucher_id) d on true
  where e.qty between 1 and 50
    and not exists (select 1 from food.order_items i
      where i.order_id = p_order.id and i.menu_item_id = m.id and not i.is_available);
  if (select count(distinct x ->> 'menu_item_id') from jsonb_array_elements(p_items) x)
     <> (select count(*) from (
       select (x ->> 'menu_item_id')::uuid as id, sum((x ->> 'qty')::int) as qty
       from jsonb_array_elements(p_items) x group by 1) e
       join food.menu_items m on m.id = e.id and m.store_id = p_order.store_id and m.is_available
       where e.qty between 1 and 50
         and not exists (select 1 from food.order_items i
           where i.order_id = p_order.id and i.menu_item_id = m.id and not i.is_available)) then
    raise exception 'item_unavailable' using errcode = '22023';
  end if;
end;
$$;
revoke all on function food.item_change_lines(food.orders, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------- 1. store marks items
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
  names text;
  left_over int;
  mins int := (select item_change_minutes from core.dispatch_settings);
begin
  select * into o from food.orders where id = p_order_id for update;
  if not found or not ('merchant' = any (food.actors_of(p_user_id, o))) or o.status <> 'placed' then
    return food.result(403, jsonb_build_object('code', 'not_allowed', 'message', 'You cannot change this order now.'));
  end if;
  if o.change_turn = 'store' then
    return food.result(409, jsonb_build_object('code', 'check_new_items',
      'message', 'The customer sent new items. Check them first.'));
  end if;

  -- Items marked before stay marked. The same tap twice changes nothing.
  with gone as (
    update food.order_items set is_available = false
    where order_id = o.id and is_available and id = any (p_item_ids)
    returning name
  )
  select string_agg(name, ', ') into names from gone;

  if names is not null then
    select count(*) into left_over from food.order_items where order_id = o.id and is_available;
    if o.change_turn is distinct from 'done' then
      update food.orders set change_turn = 'customer', change_turn_at = now(),
        change_until = now() + make_interval(mins => mins)
      where id = o.id;
    end if;
    o := food.recount_order(o.id);
    if o.change_turn = 'done' then
      perform food.chat_note(o.id, 'Not available: ' || names || '. Removed from the order.');
      perform food.notify_item_change(o, 'customer', 'Also not available: ' || left(names, 80)
        || '. It was removed. New items total: ' || food.peso(o.items_total_centavos) || '.');
    else
      perform food.chat_note(o.id, 'Not available: ' || names || '. The customer can replace it or add items one time, within '
        || mins || ' minutes. Ask the store here first.');
      perform food.notify_item_change(o, 'customer', 'Not available: ' || left(names, 80)
        || case when left_over = 0 then '. Choose other items within ' else '. Replace it or continue without it within ' end
        || mins || ' minutes.');
    end if;
  end if;

  return food.result(200, jsonb_build_object('order_id', o.id, 'items_total_centavos', o.items_total_centavos,
    'cash_due_centavos', o.cash_due_centavos, 'change_turn', o.change_turn,
    'all_missing', o.items_total_centavos = 0));
end;
$$;

-- ---------------------------------------------------------------- 2. customer chooses
-- What the order costs with these new items. Nothing is saved.
create or replace function food.preview_item_change(p_order uuid, p_items jsonb)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o food.orders;
  added int;
  total int;
begin
  select * into o from food.orders where id = p_order and customer_id = (select auth.uid());
  if not found or o.status <> 'placed' or o.change_turn is distinct from 'customer' then
    return food.result(409, jsonb_build_object('code', 'change_closed', 'message', 'This order can no longer be changed.'));
  end if;
  select coalesce(sum(l.unit_price * l.qty), 0) into added from food.item_change_lines(o, coalesce(p_items, '[]')) l;
  total := o.items_total_centavos + added;
  return food.result(200, jsonb_build_object('added_centavos', added, 'items_total_centavos', total,
    'cash_due_centavos', o.delivery_fee_centavos + greatest(total - o.deposit_centavos, 0),
    'store_refund_centavos', greatest(o.deposit_centavos - total, 0)));
exception when invalid_parameter_value or invalid_text_representation then
  return food.item_change_error(sqlerrm);
end;
$$;

create or replace function food.item_change_error(p_code text)
returns jsonb language sql immutable set search_path = '' as $$
  select case p_code
    when 'item_unavailable' then food.result(409, jsonb_build_object('code', p_code,
      'message', 'One of the new items is not available. Please choose another.'))
    when 'too_many_items' then food.result(422, jsonb_build_object('code', p_code,
      'message', 'An order can have up to 50 different items.'))
    else food.result(400, jsonb_build_object('code', 'bad_request', 'message', 'Please try again.')) end
$$;
revoke all on function food.item_change_error(text) from public, anon, authenticated;

-- The one change. No items = continue without the missing ones.
-- p_expected = the items total the customer saw; a new price is never a surprise.
create or replace function food.customer_change_items(p_order uuid, p_key uuid, p_items jsonb, p_expected int default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := (select auth.uid());
  idem core.idempotency_result;
  o food.orders;
  items jsonb := coalesce(p_items, '[]');
  names text;
  result jsonb;
  refuse text;
  refuse_msg text;
begin
  if uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  idem := core.idempotency_begin(uid, p_key, 'orders.change_items',
    rpad(md5(p_order::text || items::text || coalesce(p_expected::text, '')), 64, '0'));
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome <> 'new' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Please wait.'));
  end if;

  select * into o from food.orders where id = p_order and customer_id = uid for update;
  if not found then
    refuse := 'not_found'; refuse_msg := 'Order not found.';
  elsif o.status <> 'placed' or o.change_turn is null then
    refuse := 'change_closed'; refuse_msg := 'This order can no longer be changed.';
  elsif o.change_turn <> 'customer' then
    refuse := 'change_used'; refuse_msg := 'You already used your one change for this order.';
  elsif o.change_until <= now() then
    refuse := 'change_late'; refuse_msg := 'The time to change this order has ended.';
  elsif jsonb_array_length(items) = 0
    and not exists (select 1 from food.order_items i where i.order_id = o.id and i.is_available) then
    refuse := 'nothing_left'; refuse_msg := 'No items are left. Choose other items or cancel the order.';
  end if;
  if refuse is not null then
    result := jsonb_build_object('code', refuse, 'message', refuse_msg);
    perform core.idempotency_finish(uid, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  if jsonb_array_length(items) = 0 then
    update food.orders set change_turn = 'done', change_turn_at = now(), change_until = null, version = version + 1
    where id = o.id returning * into o;
    perform food.chat_note(o.id, 'The customer continues without the missing items.');
    perform food.notify_item_change(o, 'merchant', 'The customer continues without the missing items. You can accept now.');
  else
    with added as (
      insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty,
        list_price_centavos, discount_percent, promotion_id, added_later)
      select o.id, l.menu_item_id, l.name, l.unit_price, l.qty, l.list_price, l.percent, l.promotion_id, true
      from food.item_change_lines(o, items) l
      returning name, qty
    )
    select string_agg(qty || '× ' || name, ', ') into names from added;
    update food.orders set change_turn = 'store', change_turn_at = now(), change_until = null where id = o.id;
    o := food.recount_order(o.id);
    if p_expected is not null and p_expected <> o.items_total_centavos then
      raise exception 'price_changed' using errcode = '22023';
    end if;
    perform food.chat_note(o.id, 'New items from the customer: ' || names || '. The store checks them now.');
    perform food.notify_item_change(o, 'merchant', 'New items to check: ' || left(names, 100) || '. Open to confirm.');
  end if;

  result := jsonb_build_object('order_id', o.id, 'change_turn', o.change_turn,
    'items_total_centavos', o.items_total_centavos, 'cash_due_centavos', o.cash_due_centavos);
  perform core.idempotency_finish(uid, p_key, 200::smallint, result);
  return food.result(200, result);
exception when invalid_parameter_value or invalid_text_representation then
  -- Everything above is undone, the key too: the customer keeps the one change.
  if sqlerrm = 'price_changed' then
    return food.result(409, jsonb_build_object('code', 'price_changed',
      'message', 'A price changed. Please check the new total.'));
  end if;
  return food.item_change_error(sqlerrm);
end;
$$;

-- ---------------------------------------------------------------- 3. store checks and accepts
create or replace function food.store_confirm_items(p_order uuid, p_key uuid, p_missing uuid[] default '{}')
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
    rpad(md5(p_order::text || missing::text), 64, '0'));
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
  update food.orders set change_turn = 'done', change_turn_at = now(), status = 'accepted' where id = o.id;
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

revoke all on function food.preview_item_change(uuid, jsonb) from public, anon;
revoke all on function food.customer_change_items(uuid, uuid, jsonb, int) from public, anon;
revoke all on function food.store_confirm_items(uuid, uuid, uuid[]) from public, anon;
grant execute on function food.preview_item_change(uuid, jsonb) to authenticated;
grant execute on function food.customer_change_items(uuid, uuid, jsonb, int) to authenticated;
grant execute on function food.store_confirm_items(uuid, uuid, uuid[]) to authenticated;

-- ---------------------------------------------------------------- 4. no answer
create or replace function food.expire_item_changes()
returns int
language plpgsql security definer set search_path = '' as $$
declare
  o food.orders;
  n int := 0;
begin
  for o in select * from food.orders
    where status = 'placed' and change_turn = 'customer' and change_until <= now()
    for update skip locked
  loop
    n := n + 1;
    if exists (select 1 from food.order_items i where i.order_id = o.id and i.is_available) then
      update food.orders set change_turn = 'done', change_turn_at = now(), change_until = null, version = version + 1
      where id = o.id;
      perform food.chat_note(o.id, 'No answer from the customer in time. The order continues without the missing items.');
      perform food.notify_item_change(o, 'merchant', 'No answer from the customer. You can accept the order without the missing items.');
      perform food.notify_item_change(o, 'customer', 'The time to choose has ended. Your order continues without the missing items.', 'default');
    else
      update food.orders set change_turn = 'done', change_turn_at = now(), change_until = null,
        status = 'cancelled', version = version + 1
      where id = o.id;
      perform food.chat_note(o.id, 'No items were left and no new items were chosen in time.');
      insert into food.order_events (order_id, from_status, to_status, actor, note)
      values (o.id, 'placed', 'cancelled', 'system', 'No items left, no answer from the customer.');
    end if;
  end loop;
  return n;
end;
$$;
revoke all on function food.expire_item_changes() from public, anon, authenticated;
grant execute on function food.expire_item_changes() to service_role;
select cron.schedule('expire-item-changes', '* * * * *', $$select food.expire_item_changes()$$);

-- ---------------------------------------------------------------- accept waits
-- Same as 20261229002000, plus the two item-change checks before Accept.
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

-- Same as 20261225004000, but an order that waits for the customer is not
-- late, and the store's 10 minutes start again when it is their turn.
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
        case when o.status = 'placed' then o.change_turn_at end)) / 60)::int as minutes,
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
