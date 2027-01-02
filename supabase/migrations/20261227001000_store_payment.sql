-- B365-051: two ways to pay the store (Sherwin, 2026-12-27).
-- 1. The rider pays the store in cash at pick-up and collects the full amount
--    from the customer (default).
-- 2. The customer pays the store directly, outside the app (e.g. GCash to the
--    store's deposit QR). It works like a full deposit: the order waits for
--    the store to confirm, and the rider collects only the delivery fee.
-- The rider's cash owed to BYAHE365 now leaves out the money paid to the store.

alter table food.orders
  add column if not exists store_paid_by text
    check (store_paid_by in ('rider', 'customer'));

comment on column food.orders.store_paid_by is
  'Store orders: who pays the store for the items. rider = cash at pick-up; customer = paid directly before.';

-- Existing store orders: the rider paid the store, unless a full deposit was asked.
update food.orders set store_paid_by =
  case when deposit_centavos >= items_total_centavos then 'customer' else 'rider' end
where store_id is not null and store_paid_by is null;

-- What the rider hands to the store at pick-up.
create or replace function food.store_cash(o food.orders)
returns int language sql immutable set search_path = '' as $$
  select case when o.store_id is null then 0
    else greatest(o.items_total_centavos - o.deposit_centavos, 0) end
$$;
revoke all on function food.store_cash(food.orders) from public, anon;
grant execute on function food.store_cash(food.orders) to authenticated;

-- Cash the rider owes BYAHE365: what was collected, minus what was paid to
-- the store at pick-up, minus the rider's own pay.
create or replace function food.rider_cash_owed(p_rider uuid)
returns int language sql stable security definer set search_path = '' as $$
  select (coalesce((select sum(greatest(o.cash_due_centavos - food.store_cash(o) - o.rider_pay_centavos, 0))
                    from food.orders o where o.rider_id = p_rider and o.status = 'delivered'), 0)
        - coalesce((select sum(r.amount_centavos) from food.rider_remittances r
                    where r.rider_id = p_rider), 0))::int
$$;
revoke all on function food.rider_cash_owed(uuid) from public, anon, authenticated;

-- place_order (from 20261226003000) takes pay_store: rider | customer.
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
    if pay_store = 'customer' and items_total > 0 then
      deposit := items_total;
      first_status := 'awaiting_deposit';
    end if;

    update food.orders set
      items_total_centavos = items_total,
      discount_centavos = list_total - items_total,
      voucher_id = case when voucher_hit then voucher end,
      deposit_centavos = deposit,
      store_paid_by = case when deposit >= items_total then 'customer' else 'rider' end,
      cash_due_centavos = items_total + delivery_fee_centavos - deposit,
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

-- rider_pool (from 20261225005000) also says what the rider pays the store.
drop function food.rider_pool();
create or replace function food.rider_pool()
 RETURNS TABLE(order_id uuid, code text, service core.service_kind, status food.order_status, pickup_text text, pickup_lat double precision, pickup_lng double precision, dropoff_lat double precision, dropoff_lng double precision, distance_m integer, rider_pay_centavos integer, cash_due_centavos integer, placed_at timestamp with time zone, store_cash_centavos integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
  select o.id, o.code, o.service, o.status, o.pickup_text,
    extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
    extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
    q.distance_m, o.rider_pay_centavos, o.cash_due_centavos, o.placed_at, food.store_cash(o)
  from food.orders o
  join core.fee_quotes q on q.id = o.quote_id
  join food.rider_presence r on r.rider_id = (select auth.uid())
  cross join core.dispatch_settings ds
  where o.rider_id is null
    and ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
      or (o.flow = 'express' and o.status = 'placed'))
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
