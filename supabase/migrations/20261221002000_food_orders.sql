-- Phase 3: orders, state machine, events. Every change goes through a SQL
-- function in ONE transaction, with the idempotency key in the same
-- transaction (No double actions, layers 3 and 4).

create type food.order_status as enum (
  'awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready',
  'picked_up', 'delivered', 'declined', 'cancelled'
);
create type food.order_flow as enum ('store', 'express');
create type food.if_missing as enum ('remove', 'call_me');
create type food.express_payer as enum ('sender', 'recipient');
create type food.actor_kind as enum ('customer', 'merchant', 'rider', 'admin', 'system');

create table food.order_status_rules (
  flow food.order_flow not null,
  from_status food.order_status not null,
  to_status food.order_status not null,
  actor food.actor_kind not null,
  primary key (flow, from_status, to_status, actor)
);

insert into food.order_status_rules (flow, from_status, to_status, actor) values
  -- store orders (food, pasalubong)
  ('store', 'awaiting_deposit', 'placed', 'merchant'),
  ('store', 'placed', 'accepted', 'merchant'),
  ('store', 'placed', 'declined', 'merchant'),
  ('store', 'accepted', 'preparing', 'merchant'),
  ('store', 'preparing', 'ready', 'merchant'),
  ('store', 'ready', 'picked_up', 'rider'),
  ('store', 'picked_up', 'delivered', 'rider'),
  ('store', 'awaiting_deposit', 'cancelled', 'customer'),
  ('store', 'placed', 'cancelled', 'customer'),
  ('store', 'awaiting_deposit', 'cancelled', 'merchant'),
  ('store', 'awaiting_deposit', 'cancelled', 'system'),
  ('store', 'placed', 'cancelled', 'system'),
  ('store', 'accepted', 'cancelled', 'merchant'),
  ('store', 'preparing', 'cancelled', 'merchant'),
  ('store', 'awaiting_deposit', 'cancelled', 'admin'),
  ('store', 'placed', 'cancelled', 'admin'),
  ('store', 'accepted', 'cancelled', 'admin'),
  ('store', 'preparing', 'cancelled', 'admin'),
  ('store', 'ready', 'cancelled', 'admin'),
  ('store', 'picked_up', 'cancelled', 'admin'),
  -- express parcels (no store): rider grab moves placed -> accepted
  ('express', 'placed', 'accepted', 'rider'),
  ('express', 'accepted', 'picked_up', 'rider'),
  ('express', 'picked_up', 'delivered', 'rider'),
  ('express', 'placed', 'cancelled', 'customer'),
  ('express', 'accepted', 'cancelled', 'customer'),
  ('express', 'placed', 'cancelled', 'system'),
  ('express', 'placed', 'cancelled', 'admin'),
  ('express', 'accepted', 'cancelled', 'admin'),
  ('express', 'picked_up', 'cancelled', 'admin');

alter table food.order_status_rules enable row level security;
create policy order_status_rules_read on food.order_status_rules for select to authenticated using (true);
grant select on food.order_status_rules to authenticated;

create sequence food.order_code_seq;

create table food.orders (
  id uuid primary key default gen_random_uuid(),
  -- Short code for people: BY-000123
  code text not null unique default ('BY-' || lpad(nextval('food.order_code_seq')::text, 6, '0')),
  service core.service_kind not null,
  flow food.order_flow not null generated always as (
    case when service = 'express' then 'express'::food.order_flow else 'store'::food.order_flow end
  ) stored,
  status food.order_status not null,
  customer_id uuid not null references auth.users (id),
  store_id uuid references food.stores (id),
  rider_id uuid references auth.users (id),
  quote_id uuid not null unique references core.fee_quotes (id),
  -- Money (centavos). cash_due = what the rider collects at the door.
  items_total_centavos int not null default 0 check (items_total_centavos >= 0),
  delivery_fee_centavos int not null check (delivery_fee_centavos >= 0),
  rider_pay_centavos int not null check (rider_pay_centavos >= 0),
  deposit_centavos int not null default 0 check (deposit_centavos >= 0),
  cash_due_centavos int not null check (cash_due_centavos >= 0),
  if_missing food.if_missing not null default 'remove',
  -- Snapshots: later edits to stores or addresses never change an order.
  pickup_text text not null,
  pickup extensions.geography(point, 4326) not null,
  dropoff_text text not null,
  dropoff extensions.geography(point, 4326) not null,
  dropoff_landmark text,
  note text check (char_length(note) <= 300),
  -- Express only
  parcel_size core.parcel_size,
  parcel_description text check (char_length(parcel_description) <= 200),
  payer food.express_payer,
  recipient_name text check (char_length(recipient_name) <= 80),
  recipient_phone text check (recipient_phone ~ '^\+639[0-9]{9}$'),
  version int not null default 1,
  placed_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((service = 'express') = (store_id is null)),
  check (service <> 'express' or (parcel_size is not null and payer is not null and recipient_phone is not null))
);

create index orders_customer_idx on food.orders (customer_id, placed_at desc);
create index orders_store_active_idx on food.orders (store_id, placed_at desc)
  where status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up');
create index orders_rider_idx on food.orders (rider_id, placed_at desc);
create index orders_pool_idx on food.orders (placed_at)
  where rider_id is null and status in ('placed', 'accepted', 'preparing', 'ready');
-- One active delivery per rider (MVP rule).
create unique index orders_one_active_per_rider_idx on food.orders (rider_id)
  where rider_id is not null and status in ('accepted', 'preparing', 'ready', 'picked_up');

create trigger orders_set_updated_at
  before update on food.orders
  for each row execute function core.set_updated_at();

create table food.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references food.orders (id) on delete cascade,
  menu_item_id uuid references food.menu_items (id) on delete set null,
  name text not null,
  unit_price_centavos int not null check (unit_price_centavos >= 0),
  qty smallint not null check (qty between 1 and 50),
  is_available boolean not null default true
);

create index order_items_order_idx on food.order_items (order_id);

create table food.order_events (
  id bigint generated always as identity primary key,
  order_id uuid not null references food.orders (id) on delete cascade,
  from_status food.order_status,
  to_status food.order_status not null,
  actor_id uuid references auth.users (id),
  actor food.actor_kind not null,
  note text,
  at timestamptz not null default now()
);

create index order_events_order_idx on food.order_events (order_id, at);

-- ---------------------------------------------------------------- RLS
alter table food.orders enable row level security;
alter table food.order_items enable row level security;
alter table food.order_events enable row level security;

create or replace function food.can_see_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from food.orders o
    where o.id = p_order_id
      and (
        o.customer_id = (select auth.uid())
        or o.rider_id = (select auth.uid())
        or (o.store_id is not null and food.owns_store(o.store_id))
      )
  );
$$;

revoke all on function food.can_see_order(uuid) from public, anon;
grant execute on function food.can_see_order(uuid) to authenticated;

create policy orders_parties_read on food.orders for select to authenticated
  using (
    customer_id = (select auth.uid())
    or rider_id = (select auth.uid())
    or (store_id is not null and food.owns_store(store_id))
  );
create policy order_items_parties_read on food.order_items for select to authenticated
  using (food.can_see_order(order_id));
create policy order_events_parties_read on food.order_events for select to authenticated
  using (food.can_see_order(order_id));

grant select on food.orders, food.order_items, food.order_events to authenticated;

-- ---------------------------------------------------------------- helpers
create or replace function food.actor_of(p_user_id uuid, p_order food.orders)
returns food.actor_kind
language sql
stable
set search_path = ''
as $$
  select case
    when p.role in ('admin_manager', 'admin_executive', 'super_admin', 'csr') and p.status = 'active' then 'admin'::food.actor_kind
    when p_order.customer_id = p_user_id then 'customer'::food.actor_kind
    when p_order.rider_id = p_user_id then 'rider'::food.actor_kind
    when p_order.store_id is not null and exists (
      select 1 from food.stores s where s.id = p_order.store_id and s.owner_id = p_user_id
    ) and p.role = 'merchant' and p.status = 'active' then 'merchant'::food.actor_kind
    else null
  end
  from core.profiles p where p.id = p_user_id;
$$;

-- Standard JSON result for the Edge Functions.
create or replace function food.result(p_http int, p_body jsonb)
returns jsonb
language sql
immutable
as $$ select jsonb_build_object('http_status', p_http, 'body', p_body) $$;

-- ---------------------------------------------------------------- place order
-- p_payload:
--  store orders: {store_id, quote_id, address_id, items:[{menu_item_id, qty}], if_missing, note}
--  express:      {quote_id, pickup_text, dropoff_text, dropoff_landmark, parcel_description,
--                 payer, recipient_name, recipient_phone, note}
create or replace function food.place_order(
  p_user_id uuid,
  p_key uuid,
  p_request_hash text,
  p_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  idem core.idempotency_result;
  q core.fee_quotes;
  s food.stores;
  a record;
  o food.orders;
  items_total int := 0;
  line record;
  deposit int := 0;
  first_status food.order_status := 'placed';
  result jsonb;
  item_count int;
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome = 'in_progress' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Your order is still being placed.'));
  elsif idem.outcome = 'mismatch' then
    return food.result(422, jsonb_build_object('code', 'key_reused', 'message', 'Please try again.'));
  end if;

  -- The person must be an active customer.
  if not exists (select 1 from core.profiles where id = p_user_id and role = 'customer' and status = 'active') then
    result := jsonb_build_object('code', 'not_customer', 'message', 'Only customer accounts can order.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  -- Cash on delivery is the only payment (D6). It needs approved KYC
  -- (Free KYC and COD eligibility). Never trust a client flag for this.
  if not core.kyc_approved_for(p_user_id) then
    result := jsonb_build_object('code', 'cod_kyc_required',
      'message', 'Verify your ID to use cash on delivery.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  select * into q from core.fee_quotes
  where id = (p_payload ->> 'quote_id')::uuid and user_id = p_user_id
  for update;
  if not found or q.expires_at <= now() or exists (select 1 from food.orders where quote_id = q.id) then
    result := jsonb_build_object('code', 'quote_expired', 'message', 'The delivery fee changed. Please check the new fee.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  if q.service = 'express' then
    if coalesce(p_payload ->> 'recipient_phone', '') !~ '^\+639[0-9]{9}$'
       or coalesce(p_payload ->> 'payer', '') not in ('sender', 'recipient')
       or char_length(coalesce(p_payload ->> 'dropoff_text', '')) < 3
       or char_length(coalesce(p_payload ->> 'pickup_text', '')) < 3 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please complete the parcel details.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    insert into food.orders (
      service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note,
      parcel_size, parcel_description, payer, recipient_name, recipient_phone
    ) values (
      'express', 'placed', p_user_id, q.id, q.fee_centavos, q.rider_pay_centavos,
      -- Cash collected by the rider: from the sender at pickup or the recipient at drop-off.
      q.fee_centavos,
      p_payload ->> 'pickup_text', q.pickup, p_payload ->> 'dropoff_text', q.dropoff,
      nullif(p_payload ->> 'dropoff_landmark', ''), nullif(p_payload ->> 'note', ''),
      q.parcel_size, nullif(p_payload ->> 'parcel_description', ''),
      (p_payload ->> 'payer')::food.express_payer, nullif(p_payload ->> 'recipient_name', ''),
      p_payload ->> 'recipient_phone'
    ) returning * into o;
  else
    select * into s from food.stores where id = (p_payload ->> 'store_id')::uuid;
    if not found or not food.store_is_open(s.id) then
      result := jsonb_build_object('code', 'store_closed', 'message', 'This store is closed right now.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if (s.kind = 'pasalubong') <> (q.service = 'pasalubong') then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    select ad.*, b.name as brgy, c.name as city into a
    from core.addresses ad
    join core.psgc b on b.code = ad.barangay_code
    left join core.psgc c on c.code = b.parent_code
    where ad.id = (p_payload ->> 'address_id')::uuid and ad.user_id = p_user_id and ad.location is not null;

    -- The quote must be for THIS store and THIS address (within 50 m).
    if not found
       or extensions.st_dwithin(q.pickup, s.location, 50) is not true
       or extensions.st_dwithin(q.dropoff, a.location, 50) is not true then
      result := jsonb_build_object('code', 'quote_mismatch', 'message', 'The delivery fee changed. Please check the new fee.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;

    select count(*) into item_count from jsonb_array_elements(coalesce(p_payload -> 'items', '[]'::jsonb));
    if item_count = 0 or item_count > 50 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Your cart is empty.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    insert into food.orders (
      service, status, customer_id, store_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, if_missing, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note
    ) values (
      q.service, 'placed', p_user_id, s.id, q.id, q.fee_centavos, q.rider_pay_centavos,
      0, coalesce((p_payload ->> 'if_missing')::food.if_missing, 'remove'),
      s.name || ', ' || s.street, q.pickup,
      a.street || ', ' || a.brgy || coalesce(', ' || a.city, ''), q.dropoff, a.landmark,
      nullif(p_payload ->> 'note', '')
    ) returning * into o;

    -- Prices come from the menu, never from the app.
    for line in
      select m.id, m.name, m.price_centavos, m.is_available, (e ->> 'qty')::int as qty
      from jsonb_array_elements(p_payload -> 'items') e
      left join food.menu_items m on m.id = (e ->> 'menu_item_id')::uuid and m.store_id = s.id
    loop
      if line.id is null or not line.is_available or line.qty is null or line.qty < 1 or line.qty > 50 then
        raise exception 'item_unavailable' using errcode = 'P0001';
      end if;
      insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty)
      values (o.id, line.id, line.name, line.price_centavos, line.qty);
      items_total := items_total + line.price_centavos * line.qty;
    end loop;

    -- Large-order deposit (D27): based on the items total.
    if s.deposit_threshold_centavos is not null and items_total >= s.deposit_threshold_centavos then
      deposit := case s.deposit_kind
        when 'percent' then (items_total * s.deposit_value + 99) / 100
        else least(s.deposit_value, items_total) end;
      first_status := 'awaiting_deposit';
    end if;

    update food.orders set
      items_total_centavos = items_total,
      deposit_centavos = deposit,
      cash_due_centavos = items_total + delivery_fee_centavos - deposit,
      status = first_status
    where id = o.id
    returning * into o;
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor)
  values (o.id, null, o.status, p_user_id, 'customer');

  result := jsonb_build_object('order_id', o.id, 'code', o.code, 'status', o.status,
    'cash_due_centavos', o.cash_due_centavos, 'deposit_centavos', o.deposit_centavos);
  perform core.idempotency_finish(p_user_id, p_key, 201::smallint, result);
  return food.result(201, result);
exception
  when raise_exception then
    if sqlerrm = 'item_unavailable' then
      -- The whole transaction (order rows) rolls back; record the answer in a new key row.
      result := jsonb_build_object('code', 'item_unavailable', 'message', 'An item in your cart is no longer available.');
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    raise;
end;
$$;

revoke all on function food.place_order(uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function food.place_order(uuid, uuid, text, jsonb) to service_role;

-- ---------------------------------------------------------------- move order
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

revoke all on function food.order_move(uuid, uuid, uuid, food.order_status, food.order_status, text) from public, anon, authenticated;
grant execute on function food.order_move(uuid, uuid, uuid, food.order_status, food.order_status, text) to service_role;

-- ---------------------------------------------------------------- item not available (D24)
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
  if not found or food.actor_of(p_user_id, o) is distinct from 'merchant' or o.status <> 'placed' then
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

revoke all on function food.mark_items_unavailable(uuid, uuid, uuid[]) from public, anon, authenticated;
grant execute on function food.mark_items_unavailable(uuid, uuid, uuid[]) to service_role;

-- ---------------------------------------------------------------- rider pool and grab
-- Pool shows only what a rider needs to decide (no customer name or phone).
create or replace function food.rider_pool()
returns table (
  order_id uuid, code text, service core.service_kind, status food.order_status,
  pickup_text text, pickup_lat double precision, pickup_lng double precision,
  dropoff_lat double precision, dropoff_lng double precision,
  distance_m int, rider_pay_centavos int, cash_due_centavos int, placed_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select o.id, o.code, o.service, o.status, o.pickup_text,
    extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
    extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
    q.distance_m, o.rider_pay_centavos, o.cash_due_centavos, o.placed_at
  from food.orders o
  join core.fee_quotes q on q.id = o.quote_id
  where o.rider_id is null
    and ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
      or (o.flow = 'express' and o.status = 'placed'))
    and exists (
      select 1 from core.profiles p
      where p.id = (select auth.uid()) and p.role = 'delivery_rider' and p.status = 'active'
    )
  order by o.placed_at
  limit 50;
$$;

revoke all on function food.rider_pool() from public, anon;
grant execute on function food.rider_pool() to authenticated;

-- First rider wins (conditional update). Same key = same answer.
create or replace function food.rider_grab(p_user_id uuid, p_key uuid, p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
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

  if not exists (select 1 from core.profiles where id = p_user_id and role = 'delivery_rider' and status = 'active') then
    result := jsonb_build_object('code', 'not_rider', 'message', 'Only approved riders can take orders.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  if exists (select 1 from food.orders where rider_id = p_user_id and status in ('accepted', 'preparing', 'ready', 'picked_up')) then
    result := jsonb_build_object('code', 'busy', 'message', 'Finish your current delivery first.');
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

revoke all on function food.rider_grab(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function food.rider_grab(uuid, uuid, uuid) to service_role;
