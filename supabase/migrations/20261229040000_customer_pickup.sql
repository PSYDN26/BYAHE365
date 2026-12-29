-- B365-073 (Sherwin, 2026-12-29, D50): customer pick-up orders.
--   The customer collects the order at the store: no rider, no delivery fee.
--   The fee is flat: 5 pesos booking + 5 pesos convenience.
-- Food and Pasalubong stores. The customer pays the store at the counter:
-- items (minus a deposit) + the two fees = cash_due_centavos. The store then
-- owes the two fees to BYAHE365 (cash only, for now).
-- The status "delivered" means "collected" for these orders.

alter table core.dispatch_settings
  add column pickup_booking_fee_centavos int not null default 500 check (pickup_booking_fee_centavos between 0 and 10000),
  add column pickup_convenience_fee_centavos int not null default 500 check (pickup_convenience_fee_centavos between 0 and 10000);

alter table food.orders
  add column fulfilment text not null default 'delivery' check (fulfilment in ('delivery', 'pickup')),
  add column booking_fee_centavos int not null default 0 check (booking_fee_centavos >= 0),
  add column convenience_fee_centavos int not null default 0 check (convenience_fee_centavos >= 0),
  -- Who took the two fees from the customer. Cash for now: the store, which
  -- then owes them to BYAHE365. Online payment can later say "byahe365".
  add column fees_collected_by text check (fees_collected_by in ('store', 'byahe365')),
  -- A pick-up has no road route, so no fee quote.
  alter column quote_id drop not null,
  add constraint orders_delivery_has_quote check (fulfilment = 'pickup' or quote_id is not null),
  -- No path may ever put a rider on a pick-up order.
  add constraint orders_pickup_no_rider check (fulfilment = 'delivery'
    or (store_id is not null and rider_id is null and delivery_fee_centavos = 0 and rider_pay_centavos = 0));
comment on column food.orders.fulfilment is 'delivery = a rider brings it; pickup = the customer collects it at the store (B365-073).';

-- The store hands it over, or ends it when the customer does not come.
-- order_move allows these two steps for pick-up orders only.
insert into food.order_status_rules (flow, from_status, to_status, actor) values
  ('store', 'ready', 'delivered', 'merchant'),
  ('store', 'ready', 'cancelled', 'merchant');

-- ---------------------------------------------------------------- store fees
-- What stores owe BYAHE365. Plus = fees the store took in cash for a collected
-- order; minus = a payment that staff recorded. The sum is what is still owed.
create table food.store_fee_ledger (
  id bigint generated always as identity primary key,
  store_id uuid not null references food.stores (id) on delete cascade,
  order_id uuid unique references food.orders (id) on delete set null,
  amount_centavos int not null check (amount_centavos <> 0),
  note text check (char_length(note) <= 200),
  recorded_by uuid references core.profiles (id),
  created_at timestamptz not null default now()
);
create index store_fee_ledger_store_idx on food.store_fee_ledger (store_id, created_at desc);
-- No direct access: only the functions below.
alter table food.store_fee_ledger enable row level security;
grant all on food.store_fee_ledger to service_role;

create function food.add_store_fees()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into food.store_fee_ledger (store_id, order_id, amount_centavos)
  values (new.store_id, new.id, new.booking_fee_centavos + new.convenience_fee_centavos)
  on conflict (order_id) do nothing;
  return new;
end;
$$;
revoke all on function food.add_store_fees() from public, anon, authenticated;
create trigger orders_add_store_fees after update of status on food.orders
  for each row when (new.status = 'delivered' and old.status is distinct from new.status
    and new.fees_collected_by = 'store' and new.booking_fee_centavos + new.convenience_fee_centavos > 0)
  execute function food.add_store_fees();

create function food.store_fees_owed(p_store uuid)
returns int language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount_centavos), 0)::int from food.store_fee_ledger where store_id = p_store
$$;
revoke all on function food.store_fees_owed(uuid) from public, anon, authenticated;

-- The signed-in owner: what my store owes.
create function food.my_store_fees(p_store uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not food.owns_store(p_store) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  return jsonb_build_object('owed_centavos', food.store_fees_owed(p_store),
    'last_paid_at', (select max(created_at) from food.store_fee_ledger where store_id = p_store and amount_centavos < 0));
end;
$$;
revoke all on function food.my_store_fees(uuid) from public, anon;
grant execute on function food.my_store_fees(uuid) to authenticated;

-- Staff list: stores that owe fees, most first.
create function food.admin_store_fees()
returns table (store_id uuid, name text, owed_centavos int, last_paid_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform core.require_staff(1);
  return query
  select s.id, s.name, sum(l.amount_centavos)::int, max(l.created_at) filter (where l.amount_centavos < 0)
  from food.store_fee_ledger l join food.stores s on s.id = l.store_id
  group by s.id having sum(l.amount_centavos) > 0
  order by 3 desc, 2 limit 500;
end;
$$;
revoke all on function food.admin_store_fees() from public, anon;
grant execute on function food.admin_store_fees() to authenticated;

create function food.admin_record_store_fees(p_store uuid, p_amount_centavos int, p_note text)
returns int language plpgsql security definer set search_path = '' as $$
declare
  me uuid := core.require_staff(1);
  owed int;
begin
  if p_amount_centavos is null or p_amount_centavos <= 0 then
    raise exception 'bad_amount' using errcode = '22023';
  end if;
  -- One payment at a time per store, so two staff cannot double count.
  perform pg_advisory_xact_lock(hashtext('store-fees:' || p_store::text));
  owed := food.store_fees_owed(p_store);
  if p_amount_centavos > owed then
    raise exception 'more_than_owed' using errcode = '22023';
  end if;
  insert into food.store_fee_ledger (store_id, amount_centavos, note, recorded_by)
  values (p_store, -p_amount_centavos, nullif(btrim(coalesce(p_note, '')), ''), me);
  perform core.notify((select owner_id from food.stores where id = p_store), 'Pick-up fees received',
    'Byahe365 recorded ' || food.peso(p_amount_centavos) || ' from your store.', '{"type":"cash","to_app":"web"}');
  perform core.audit('store.fees_paid', 'store', p_store::text,
    jsonb_build_object('amount_centavos', p_amount_centavos, 'owed_before', owed, 'note', p_note));
  return owed - p_amount_centavos;
end;
$$;
revoke all on function food.admin_record_store_fees(uuid, int, text) from public, anon;
grant execute on function food.admin_record_store_fees(uuid, int, text) to authenticated;

-- Same as before, but a pick-up needs no rider, no delivery hours and no
-- distance limit. Only the area and its services count.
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
  if new.fulfilment = 'pickup' then
    st := core.service_status(new.service,
      extensions.st_y(new.pickup::extensions.geometry), extensions.st_x(new.pickup::extensions.geometry));
    if st ->> 'code' in ('outside_service_area', 'service_not_offered') then
      raise exception '%', st ->> 'code' using errcode = '22023';
    end if;
    return new;
  end if;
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

-- Same as 20261227001000, plus fulfilment = 'pickup' (no quote, no address).
create or replace function food.place_order(p_user_id uuid, p_key uuid, p_request_hash text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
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
  voucher uuid := nullif(p_payload ->> 'voucher_id', '')::uuid;
  refusal text;
  d record;
  list_total int := 0;
  voucher_hit boolean := false;
  unit int;
  -- The customer collects it at the store (B365-073).
  collect boolean := coalesce(p_payload ->> 'fulfilment', 'delivery') = 'pickup';
  pay_store text := coalesce(nullif(p_payload ->> 'pay_store', ''), 'rider');
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome = 'in_progress' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Your order is still being placed.'));
  elsif idem.outcome = 'mismatch' then
    return food.result(422, jsonb_build_object('code', 'key_reused', 'message', 'Please try again.'));
  end if;

  if coalesce(p_payload ->> 'fulfilment', 'delivery') not in ('delivery', 'pickup')
     or (collect and p_payload ->> 'store_id' is null) then
    result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
    perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
    return food.result(400, result);
  end if;

  if pay_store not in ('rider', 'customer') then
    perform core.idempotency_finish(p_user_id, p_key, 422::smallint,
      jsonb_build_object('code', 'bad_pay_store', 'message', 'Choose who pays the store.'));
    return food.result(422, jsonb_build_object('code', 'bad_pay_store', 'message', 'Choose who pays the store.'));
  end if;

  -- The person must be an active customer.
  if not core.has_role(p_user_id, 'customer') then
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

  -- A pick-up has no trip, so no quote.
  if not collect then
    select * into q from core.fee_quotes
    where id = (p_payload ->> 'quote_id')::uuid and user_id = p_user_id
    for update;
    if not found or q.expires_at <= now() or exists (select 1 from food.orders where quote_id = q.id) then
      -- Say WHICH check failed, so a loop can be traced (Sherwin, Dec 22).
      result := jsonb_build_object('code', 'quote_expired',
        'reason', case when q.id is null then 'quote_not_found'
                       when q.expires_at <= now() then 'quote_too_old'
                       else 'quote_used' end,
        'message', 'The delivery fee changed. Please check the new fee.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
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
    if not collect and (s.kind = 'pasalubong') <> (q.service = 'pasalubong') then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    if not collect then
      select ad.*, b.name as brgy, c.name as city into a
      from core.addresses ad
      join core.psgc b on b.code = ad.barangay_code
      left join core.psgc c on c.code = b.parent_code
      where ad.id = (p_payload ->> 'address_id')::uuid and ad.user_id = p_user_id and ad.location is not null;

      -- The quote must be for THIS store and THIS address (within 50 m).
      if not found
         or extensions.st_dwithin(q.pickup, s.location, 50) is not true
         or extensions.st_dwithin(q.dropoff, a.location, 50) is not true then
        result := jsonb_build_object('code', 'quote_mismatch',
          'reason', case when a.id is null then 'address_not_found'
                         when extensions.st_dwithin(q.pickup, s.location, 50) is not true then 'store_moved'
                         else 'address_moved' end,
          'pickup_off_m', round(extensions.st_distance(q.pickup, s.location)),
          'dropoff_off_m', case when a.id is not null then round(extensions.st_distance(q.dropoff, a.location)) end,
          'message', 'The delivery fee changed. Please check the new fee.');
        perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
        return food.result(409, result);
      end if;
    end if;

    select count(*) into item_count from jsonb_array_elements(coalesce(p_payload -> 'items', '[]'::jsonb));
    if item_count = 0 or item_count > 50 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Your cart is empty.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    -- Voucher (B365-050): must be claimed, live and within its rules.
    if voucher is not null then
      refusal := food.voucher_refusal(p_user_id, voucher, s.id, true);
      if refusal is not null then
        result := jsonb_build_object('code', refusal, 'message', food.voucher_message(refusal));
        perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
        return food.result(409, result);
      end if;
    end if;

    if collect then
      insert into food.orders (
        service, status, customer_id, store_id, fulfilment, fees_collected_by,
        booking_fee_centavos, convenience_fee_centavos,
        delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, if_missing,
        pickup_text, pickup, dropoff_text, dropoff, note
      ) select
        case when s.kind = 'pasalubong' then 'pasalubong' else 'food' end::core.service_kind, 'placed', p_user_id, s.id,
        'pickup', 'store', ds.pickup_booking_fee_centavos, ds.pickup_convenience_fee_centavos,
        0, 0, 0, coalesce((p_payload ->> 'if_missing')::food.if_missing, 'remove'),
        s.name || ', ' || s.street, s.location, s.name || ', ' || s.street, s.location,
        nullif(p_payload ->> 'note', '')
      from core.dispatch_settings ds returning * into o;
    else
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
    end if;

    -- Prices come from the menu, never from the app.
    for line in
      select m.id, m.name, m.price_centavos, m.is_available, (e ->> 'qty')::int as qty
      from jsonb_array_elements(p_payload -> 'items') e
      left join food.menu_items m on m.id = (e ->> 'menu_item_id')::uuid and m.store_id = s.id
    loop
      if line.id is null or not line.is_available or line.qty is null or line.qty < 1 or line.qty > 50 then
        raise exception 'item_unavailable' using errcode = 'P0001';
      end if;
      -- Biggest discount that applies (auto or the voucher), no stacking.
      select * into d from food.item_discount(line.id, s.id, voucher);
      unit := food.discounted(line.price_centavos, d.percent);
      voucher_hit := voucher_hit or coalesce(d.is_voucher, false);
      insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty,
        list_price_centavos, discount_percent, promotion_id)
      values (o.id, line.id, line.name, unit, line.qty, line.price_centavos, coalesce(d.percent, 0), d.promotion_id);
      items_total := items_total + unit * line.qty;
      list_total := list_total + line.price_centavos * line.qty;
    end loop;

    if voucher is not null then
      if not voucher_hit then
        raise exception 'voucher_no_items' using errcode = 'P0001';
      elsif coalesce((select min_spend_centavos from food.promotions where id = voucher), 0) > list_total then
        raise exception 'voucher_min_spend' using errcode = 'P0001';
      end if;
      insert into food.voucher_uses (order_id, promotion_id, user_id) values (o.id, voucher, p_user_id);
    end if;

    -- Large-order deposit (D27): based on the (discounted) items total.
    if s.deposit_threshold_centavos is not null and items_total >= s.deposit_threshold_centavos then
      deposit := case s.deposit_kind
        when 'percent' then (items_total * s.deposit_value + 99) / 100
        else least(s.deposit_value, items_total) end;
      first_status := 'awaiting_deposit';
    end if;
    -- B365-051: the customer may pay the store directly (outside the app,
    -- e.g. GCash) for the whole items total; it works like a full deposit.
    -- A pick-up is always paid at the counter.
    if pay_store = 'customer' and not collect and items_total > 0 then
      deposit := items_total;
      first_status := 'awaiting_deposit';
    end if;

    update food.orders set
      items_total_centavos = items_total,
      discount_centavos = list_total - items_total,
      voucher_id = case when voucher_hit then voucher end,
      deposit_centavos = deposit,
      store_paid_by = case when collect then null when deposit >= items_total then 'customer' else 'rider' end,
      cash_due_centavos = items_total + delivery_fee_centavos + booking_fee_centavos + convenience_fee_centavos - deposit,
      status = first_status
    where id = o.id
    returning * into o;
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor)
  values (o.id, null, o.status, p_user_id, 'customer');

  result := jsonb_build_object('order_id', o.id, 'code', o.code, 'status', o.status,
    'cash_due_centavos', o.cash_due_centavos, 'deposit_centavos', o.deposit_centavos,
    'discount_centavos', o.discount_centavos);
  perform core.idempotency_finish(p_user_id, p_key, 201::smallint, result);
  return food.result(201, result);
exception
  when raise_exception then
    if sqlerrm in ('voucher_no_items', 'voucher_min_spend') then
      result := jsonb_build_object('code', sqlerrm, 'message', food.voucher_message(sqlerrm));
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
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

-- Cash = delivery fee or pick-up fees + what the deposit does not cover.
create or replace function food.recount_order(p_order uuid)
returns food.orders language sql security definer set search_path = '' as $$
  update food.orders o set
    items_total_centavos = t.total,
    discount_centavos = t.discount,
    cash_due_centavos = o.delivery_fee_centavos + o.booking_fee_centavos + o.convenience_fee_centavos
      + greatest(t.total - o.deposit_centavos, 0),
    version = o.version + 1
  from (
    select coalesce(sum(i.unit_price_centavos * i.qty), 0)::int as total,
      coalesce(sum((coalesce(i.list_price_centavos, i.unit_price_centavos) - i.unit_price_centavos) * i.qty), 0)::int as discount
    from food.order_items i where i.order_id = p_order and i.is_available
  ) t
  where o.id = p_order
  returning o.*
$$;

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
    'cash_due_centavos', o.delivery_fee_centavos + o.booking_fee_centavos + o.convenience_fee_centavos
      + greatest(total - o.deposit_centavos, 0),
    'store_refund_centavos', greatest(o.deposit_centavos - total, 0)));
exception when invalid_parameter_value or invalid_text_representation then
  return food.item_change_error(sqlerrm);
end;
$$;

-- Same as 20261229030000. A pick-up has a ready time only.
create or replace function food.set_order_times()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  lead interval := make_interval(mins => (select rider_lead_minutes from core.dispatch_settings));
  drive interval := make_interval(mins => (select ceil(q.duration_s / 60.0)::int from core.fee_quotes q where q.id = new.quote_id));
begin
  if new.fulfilment = 'pickup' then
    if new.status = 'accepted' then
      new.ready_due_at := now() + make_interval(mins => new.prep_minutes);
    end if;
    return new;
  end if;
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

-- Riders never see, hear about or take a pick-up order.
create or replace function food.tell_riders(p_order uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  o food.orders;
begin
  update food.orders set riders_told_at = now()
  where id = p_order and fulfilment = 'delivery' and rider_id is null and riders_told_at is null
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

create or replace function food.rider_pool()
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
  where o.rider_id is null and o.fulfilment = 'delivery'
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
  where id = p_order_id and rider_id is null and fulfilment = 'delivery'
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
  if o.fulfilment = 'pickup' or not ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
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

-- Late orders: a pick-up waits for the customer, not for a rider.
drop function food.admin_late_orders();
create function food.admin_late_orders()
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
        when o.flow = 'store' and o.status = 'placed' then 10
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
revoke all on function food.admin_late_orders() from public, anon;
grant execute on function food.admin_late_orders() to authenticated;

-- Same as 20261229030000, plus the two store steps for pick-up orders.
create or replace function food.order_move(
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

  -- Only a pick-up order goes from the store to the customer (B365-073).
  if o.fulfilment = 'delivery' and p_from = 'ready' and who = 'merchant' then
    result := jsonb_build_object('code', 'not_allowed', 'message', 'The rider picks up this order.');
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

-- The words only: a pick-up customer pays at the store.
create or replace function food.store_confirm_items(p_order uuid, p_key uuid, p_missing uuid[] default '{}',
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
      || case when o.fulfilment = 'pickup' then '. Cash to pay at the store: ' else '. Cash to pay the rider: ' end || food.peso(o.cash_due_centavos) || '.');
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

-- Same as 20261229030000, plus the pick-up words.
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
