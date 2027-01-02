-- place_order: say which quote check failed (reason + metres off), so the
-- "fee changed" loop Sherwin hit on Dec 22 can be traced from the app.
-- Same checks as before; only the error body gains fields.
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
