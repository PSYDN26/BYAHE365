-- B365-075 (Sherwin, 2026-12-29): the person who books a parcel can be the
-- recipient, so the order can also name the person who hands it over at the
-- pick-up. Both fields are optional. The rider reads them on the order.
alter table food.orders
  add column sender_name text check (char_length(sender_name) <= 80),
  add column sender_phone text check (sender_phone ~ '^\+639[0-9]{9}$');

-- Same as 20261229040000, plus sender_name and sender_phone for Express.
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
       or (coalesce(p_payload ->> 'sender_phone', '') <> '' and p_payload ->> 'sender_phone' !~ '^\+639[0-9]{9}$')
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
      parcel_size, parcel_description, payer, recipient_name, recipient_phone,
      sender_name, sender_phone
    ) values (
      'express', 'placed', p_user_id, q.id, q.fee_centavos, q.rider_pay_centavos,
      -- Cash collected by the rider: from the sender at pickup or the recipient at drop-off.
      q.fee_centavos,
      p_payload ->> 'pickup_text', q.pickup, p_payload ->> 'dropoff_text', q.dropoff,
      nullif(p_payload ->> 'dropoff_landmark', ''), nullif(p_payload ->> 'note', ''),
      q.parcel_size, nullif(p_payload ->> 'parcel_description', ''),
      (p_payload ->> 'payer')::food.express_payer, nullif(p_payload ->> 'recipient_name', ''),
      p_payload ->> 'recipient_phone',
      nullif(left(btrim(p_payload ->> 'sender_name'), 80), ''), nullif(p_payload ->> 'sender_phone', '')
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

-- Same as 20261229004000, plus the two new fields: erased with the recipient's.
create or replace function core.run_retention()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  done constant food.order_status[] := '{delivered,declined,cancelled}';
  c jsonb := '{}';
  n int;
  old_orders uuid[];
begin
  c := c || jsonb_build_object('accounts', core.erase_closed());

  -- Orders of erased customers: only the barangay stays.
  with o as (
    update food.orders x set
      dropoff_text = core.barangay_only(x.dropoff_text), dropoff = core.coarse_point(x.dropoff),
      dropoff_landmark = null, note = null, parcel_description = null,
      recipient_name = null, recipient_phone = null, sender_name = null, sender_phone = null,
      -- Express is picked up at the customer's own place.
      pickup_text = case when x.store_id is null then core.barangay_only(x.pickup_text) else x.pickup_text end,
      pickup = case when x.store_id is null then core.coarse_point(x.pickup) else x.pickup end,
      personal_erased_at = now()
    where x.personal_erased_at is null and x.status = any (done) and not food.order_on_hold(x.id)
      and exists (select 1 from core.account_deletions d
        where d.user_id = x.customer_id and d.scope = 'account' and d.erased_at is not null)
    returning x.quote_id, x.dropoff, x.pickup
  ), q as (
    update core.fee_quotes f set polyline6 = '', h3_r9_cells = '{}', dropoff = o.dropoff, pickup = o.pickup
    from o where f.id = o.quote_id returning 1)
  select count(*) into n from q;
  c := c || jsonb_build_object('orders_cleaned', n);

  -- Pick-up address of a closed store: 2 years, like the merchant's details.
  update food.orders o set pickup_text = s.name, pickup = core.coarse_point(o.pickup)
  from food.stores s
  where s.id = o.store_id and s.erased_at < now() - interval '23 months' and o.pickup_text <> s.name
    and not exists (select 1 from core.closed_partners k
      where k.user_id = s.owner_id and k.role = 'merchant' and k.purge_after > now());

  -- Chat photos 90 days, chat text 180 days after the order. Everyone.
  insert into core.erase_files (bucket, path)
  select 'chat', f.name from storage.objects f
  join food.orders o on o.id = food.order_of_path(f.name)
  where f.bucket_id = 'chat' and o.placed_at < now() - interval '90 days'
    and o.status = any (done) and not food.order_on_hold(o.id)
  on conflict do nothing;
  get diagnostics n = row_count;
  c := c || jsonb_build_object('chat_photos', n);
  update food.order_messages m set photo_path = null, body = coalesce(m.body, 'Photo erased after 90 days.')
  from food.orders o
  where o.id = m.order_id and m.photo_path is not null and o.placed_at < now() - interval '90 days'
    and o.status = any (done) and not food.order_on_hold(o.id);
  delete from food.order_messages m using food.orders o
  where o.id = m.order_id and o.placed_at < now() - interval '180 days'
    and o.status = any (done) and not food.order_on_hold(o.id);
  get diagnostics n = row_count;
  c := c || jsonb_build_object('chat_messages', n);

  -- Reports and support tickets: 2 years after they are closed.
  delete from food.support_tickets where status = 'closed' and closed_at < now() - interval '2 years';
  delete from food.message_reports where status <> 'open' and created_at < now() - interval '2 years';

  -- ID documents past their date. A role added again needs them: clear the date.
  update core.kyc_documents d set purge_after = null
  where d.purge_after is not null and exists (select 1 from core.account_roles r
    where r.user_id = d.user_id and r.status <> 'deleted' and d.doc_type = any (core.kyc_required_documents(r.role)));
  insert into core.erase_files (bucket, path)
  select 'kyc', d.storage_path from core.kyc_documents d where d.purge_after <= now()
  on conflict do nothing;
  delete from core.kyc_documents where purge_after <= now();
  get diagnostics n = row_count;
  c := c || jsonb_build_object('id_documents', n);

  delete from core.closed_partners where purge_after <= now();
  delete from core.banned_keys where purge_after <= now();
  perform set_config('core.retention', '1', true);
  delete from core.audit_log where at < now() - interval '2 years';
  perform set_config('core.retention', '', true);

  -- Orders of erased customers: 7 years. The rider's cash balance is carried.
  select coalesce(array_agg(o.id), '{}') into old_orders from food.orders o
  where o.placed_at < now() - interval '7 years' and o.personal_erased_at is not null
    and not food.order_on_hold(o.id);
  if cardinality(old_orders) > 0 then
    insert into food.rider_cash_carry as k (rider_id, amount_centavos)
    select o.rider_id, sum(greatest(o.cash_due_centavos - food.store_cash(o) - o.rider_pay_centavos, 0))
    from food.orders o where o.id = any (old_orders) and o.rider_id is not null and o.status = 'delivered'
    group by o.rider_id
    on conflict (rider_id) do update set amount_centavos = k.amount_centavos + excluded.amount_centavos;
    update food.support_tickets set order_id = null where order_id = any (old_orders);
    delete from food.orders where id = any (old_orders);
  end if;
  c := c || jsonb_build_object('old_orders', cardinality(old_orders));
  return c;
end;
$$;
