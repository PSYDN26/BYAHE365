-- B365-097 (Sherwin, 2026-12-30, D61): no percentage in the delivery price.
--   Delivery fee = base fee (covers the first km) + a fee per km after that,
--   up to the longest trip. The rider gets the WHOLE delivery fee.
--   Byahe365 gets two fixed fees on every delivery: booking + convenience.
-- The customer pays all of it; the rider hands in the two fixed fees. Quotes and
-- orders already made keep their amounts. Pick-up fees (B365-073) stay separate.

alter table core.dispatch_settings
  add column delivery_booking_fee_centavos int not null default 500 check (delivery_booking_fee_centavos between 0 and 10000),
  add column delivery_convenience_fee_centavos int not null default 500 check (delivery_convenience_fee_centavos between 0 and 10000);

-- 0 = a quote from before this rule: the customer saw no such fees.
alter table core.fee_quotes
  add column booking_fee_centavos int not null default 0 check (booking_fee_centavos >= 0),
  add column convenience_fee_centavos int not null default 0 check (convenience_fee_centavos >= 0);

-- The same prices as a new version, with the whole fee for the rider. Old
-- versions keep the share they had, for the record.
alter table core.fare_configs alter column rider_share_bp set default 10000;
with old as (
  update core.fare_configs set is_active = false where is_active and rider_share_bp <> 10000 returning *
)
insert into core.fare_configs (service, version, base_fee_centavos, base_distance_m, per_km_centavos,
  size_addon_centavos, max_distance_m, is_active)
select o.service, (select max(v.version) + 1 from core.fare_configs v where v.service = o.service),
  o.base_fee_centavos, o.base_distance_m, o.per_km_centavos, o.size_addon_centavos, o.max_distance_m, false
from old o;
update core.fare_configs c set is_active = true
where c.version = (select max(v.version) from core.fare_configs v where v.service = c.service)
  and not exists (select 1 from core.fare_configs v where v.service = c.service and v.is_active);
alter table core.fare_configs add constraint fare_configs_rider_gets_all check (not is_active or rider_share_bp = 10000);

create or replace function core.compute_fee(
  p_service core.service_kind,
  p_distance_m int,
  p_size core.parcel_size default 'small',
  out fee_centavos int,
  out fare_version int,
  out rider_pay_centavos int
)
language plpgsql
stable
set search_path = ''
as $$
declare
  c core.fare_configs%rowtype;
  extra_tenths int;
  raw int;
begin
  select * into c from core.fare_configs where service = p_service and is_active;
  if not found then
    raise exception 'no active fare for %', p_service using errcode = 'P0002';
  end if;
  if p_distance_m < 0 or p_distance_m > c.max_distance_m then
    raise exception 'distance_out_of_range' using errcode = '22023';
  end if;

  extra_tenths := ceil(greatest(p_distance_m - c.base_distance_m, 0) / 100.0)::int;
  raw := c.base_fee_centavos + (extra_tenths * c.per_km_centavos + 9) / 10;
  fee_centavos := ceil(raw / 100.0)::int * 100
    + coalesce((c.size_addon_centavos ->> p_size::text)::int, 0);
  fare_version := c.version;
  -- The rider gets the whole delivery fee (B365-097).
  rider_pay_centavos := fee_centavos;
end;
$$;

-- Same as 20261222006000, plus the two fixed fees, so the price the customer
-- saw stays the price when staff change the fees.
create or replace function core.create_fee_quote(
  p_user_id uuid,
  p_service core.service_kind,
  p_size core.parcel_size,
  p_pickup_lat double precision,
  p_pickup_lng double precision,
  p_dropoff_lat double precision,
  p_dropoff_lng double precision,
  p_distance_m int,
  p_duration_s int,
  p_polyline6 text,
  p_h3_r9_cells text[]
)
returns core.fee_quotes
language plpgsql
set search_path = ''
as $$
declare
  pickup extensions.geography := extensions.st_setsrid(extensions.st_makepoint(p_pickup_lng, p_pickup_lat), 4326)::extensions.geography;
  dropoff extensions.geography := extensions.st_setsrid(extensions.st_makepoint(p_dropoff_lng, p_dropoff_lat), 4326)::extensions.geography;
  fee record;
  q core.fee_quotes;
  st jsonb;
begin
  if core.service_area_at(p_pickup_lat, p_pickup_lng) is null then
    raise exception 'pickup_outside_service_area' using errcode = '22023';
  end if;
  if core.service_area_at(p_dropoff_lat, p_dropoff_lng) is null then
    raise exception 'dropoff_outside_service_area' using errcode = '22023';
  end if;
  foreach st in array array[
    core.service_status(p_service, p_pickup_lat, p_pickup_lng),
    core.service_status(p_service, p_dropoff_lat, p_dropoff_lng)
  ] loop
    if st ->> 'code' in ('service_not_offered', 'area_closed', 'outside_service_area') then
      raise exception '%', st ->> 'code' using errcode = '22023';
    end if;
  end loop;

  select * into fee from core.compute_fee(p_service, p_distance_m, p_size);

  insert into core.fee_quotes (
    user_id, service, parcel_size, pickup, dropoff, distance_m, duration_s,
    fee_centavos, rider_pay_centavos, fare_version, polyline6, h3_r9_cells,
    booking_fee_centavos, convenience_fee_centavos
  ) select
    p_user_id, p_service, p_size, pickup, dropoff, p_distance_m, p_duration_s,
    fee.fee_centavos, fee.rider_pay_centavos, fee.fare_version, p_polyline6, p_h3_r9_cells,
    ds.delivery_booking_fee_centavos, ds.delivery_convenience_fee_centavos
  from core.dispatch_settings ds returning * into q;
  return q;
end;
$$;

-- Same as 20261225002000, without the rider share.
drop function core.admin_set_fare(core.service_kind, int, int, int, jsonb, int, int, text);
create function core.admin_set_fare(
  p_service core.service_kind,
  p_base_fee_centavos int,
  p_base_distance_m int,
  p_per_km_centavos int,
  p_size_addon_centavos jsonb,
  p_max_distance_m int,
  p_reason text
)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := core.require_staff(3);
  old core.fare_configs%rowtype;
  next_version int;
  addon jsonb := coalesce(p_size_addon_centavos, '{"small":0,"medium":0,"large":0}'::jsonb);
begin
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  -- Sane limits so a typo cannot make a ₱5,000 delivery.
  if p_base_fee_centavos not between 0 and 50000
     or p_base_distance_m not between 0 and 10000
     or p_per_km_centavos not between 0 and 10000
     or p_max_distance_m not between 1000 and 60000
     or jsonb_typeof(addon) <> 'object'
     or exists (select 1 from jsonb_each(addon) e
                where e.key not in ('small', 'medium', 'large')
                   or jsonb_typeof(e.value) <> 'number'
                   or (e.value)::text::int not between 0 and 50000) then
    raise exception 'fare_out_of_range' using errcode = '22023';
  end if;

  select * into old from core.fare_configs where service = p_service and is_active;
  select coalesce(max(version), 0) + 1 into next_version from core.fare_configs where service = p_service;

  update core.fare_configs set is_active = false where service = p_service and is_active;
  insert into core.fare_configs (service, version, base_fee_centavos, base_distance_m, per_km_centavos,
    size_addon_centavos, max_distance_m, is_active)
  values (p_service, next_version, p_base_fee_centavos, p_base_distance_m, p_per_km_centavos,
    jsonb_build_object('small', coalesce((addon ->> 'small')::int, 0),
                       'medium', coalesce((addon ->> 'medium')::int, 0),
                       'large', coalesce((addon ->> 'large')::int, 0)),
    p_max_distance_m, true);

  perform core.audit('fare.set', 'fare_config', p_service::text || ':' || next_version,
    jsonb_build_object('reason', btrim(p_reason), 'from_version', old.version,
      'before', case when old.version is null then null else jsonb_build_object(
        'base_fee_centavos', old.base_fee_centavos, 'base_distance_m', old.base_distance_m,
        'per_km_centavos', old.per_km_centavos, 'size_addon_centavos', old.size_addon_centavos,
        'rider_share_bp', old.rider_share_bp, 'max_distance_m', old.max_distance_m) end,
      'after', jsonb_build_object(
        'base_fee_centavos', p_base_fee_centavos, 'base_distance_m', p_base_distance_m,
        'per_km_centavos', p_per_km_centavos, 'size_addon_centavos', addon,
        'max_distance_m', p_max_distance_m)));
  return next_version;
end;
$$;
revoke all on function core.admin_set_fare(core.service_kind, int, int, int, jsonb, int, text) from public, anon;
grant execute on function core.admin_set_fare(core.service_kind, int, int, int, jsonb, int, text) to authenticated;

-- The two fixed fees, the same for every service. Executive level (3)+.
create function core.admin_set_delivery_fees(p_booking_centavos int, p_convenience_centavos int, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  before core.dispatch_settings;
begin
  perform core.require_staff(3);
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  if (p_booking_centavos between 0 and 10000 and p_convenience_centavos between 0 and 10000) is not true then
    raise exception 'fare_out_of_range' using errcode = '22023';
  end if;
  select * into before from core.dispatch_settings for update;
  update core.dispatch_settings set delivery_booking_fee_centavos = p_booking_centavos,
    delivery_convenience_fee_centavos = p_convenience_centavos, updated_at = now() where id;
  perform core.audit('fare.fixed_fees', 'dispatch_settings', 'singleton',
    jsonb_build_object('reason', btrim(p_reason),
      'before', jsonb_build_object('booking_centavos', before.delivery_booking_fee_centavos,
        'convenience_centavos', before.delivery_convenience_fee_centavos),
      'after', jsonb_build_object('booking_centavos', p_booking_centavos,
        'convenience_centavos', p_convenience_centavos)));
end;
$$;
revoke all on function core.admin_set_delivery_fees(int, int, text) from public, anon;
grant execute on function core.admin_set_delivery_fees(int, int, text) to authenticated;

-- Same as 20261229090000, plus the two fixed fees of a delivery.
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
  -- 'limited' = passed the automatic check, staff did not look yet (B365-081).
  cod text;
  cap core.kyc_auto_settings;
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
  cod := core.cod_level(p_user_id);
  if cod = 'none' then
    result := jsonb_build_object('code', 'cod_kyc_required',
      'message', 'Verify your ID to use cash on delivery.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  if cod = 'limited' then
    select * into cap from core.kyc_auto_settings;
    -- One order at a time per person here, so two taps can't pass the limit.
    perform pg_advisory_xact_lock(hashtextextended('cod_limited:' || p_user_id, 0));
    if (select count(*) from food.orders x where x.customer_id = p_user_id
        and x.status not in ('delivered', 'declined', 'cancelled')) >= cap.max_open_orders then
      result := jsonb_build_object('code', 'cod_limit_open', 'message',
        'You can have ' || cap.max_open_orders || ' open order' || case when cap.max_open_orders = 1 then '' else 's' end
        || ' until our staff check your ID.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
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
      booking_fee_centavos, convenience_fee_centavos, cash_due_centavos,
      pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note,
      parcel_size, parcel_description, payer, recipient_name, recipient_phone,
      sender_name, sender_phone
    ) values (
      'express', 'placed', p_user_id, q.id, q.fee_centavos, q.rider_pay_centavos,
      q.booking_fee_centavos, q.convenience_fee_centavos,
      -- Cash collected by the rider: from the sender at pickup or the recipient at drop-off.
      q.fee_centavos + q.booking_fee_centavos + q.convenience_fee_centavos,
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
        booking_fee_centavos, convenience_fee_centavos,
        cash_due_centavos, if_missing, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note
      ) values (
        q.service, 'placed', p_user_id, s.id, q.id, q.fee_centavos, q.rider_pay_centavos,
        q.booking_fee_centavos, q.convenience_fee_centavos,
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

  if cod = 'limited' and food.order_value(o) > cap.max_order_centavos then
    raise exception 'cod_limit_value' using errcode = 'P0001';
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
    if sqlerrm = 'cod_limit_value' then
      result := jsonb_build_object('code', sqlerrm, 'message', 'Your orders can be up to ₱'
        || trim(to_char(cap.max_order_centavos / 100, '999,999')) || ' in total until our staff check your ID.');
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

-- Same as 20261230170000, with the fixed fees as Byahe365's share.
create or replace function core.add_test_rider_orders(p_actor uuid)
returns jsonb language plpgsql set search_path = '' as $$
declare
  saved jsonb := core.qa_accounts_saved();
  r uuid;
  c uuid;
  s food.stores;
  f core.fare_configs;
  svc core.service_kind;
  lim int;
  was int;
  owed int;
  booking int;
  convenience int;
  share int;
  n int := 0;
  dist int;
  fee int;
  total int;
  done_at timestamptz;
  drop_at extensions.geography;
  q uuid;
  o uuid;
begin
  if not core.wipe_allowed() then
    raise exception 'not_staging' using errcode = '42501';
  end if;
  if p_actor is not null and not exists (
      select 1 from core.profiles where id = p_actor and role = 'super_admin' and status = 'active') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  -- The saved QA rider, or the only approved rider there is.
  select u.id into r from auth.users u
  where u.phone = ltrim(saved ->> 'rider', '+') and core.has_role(u.id, 'delivery_rider');
  if r is null and (select count(*) from core.account_roles a
      where a.role = 'delivery_rider' and core.has_role(a.user_id, 'delivery_rider')) = 1 then
    select a.user_id into r from core.account_roles a
    where a.role = 'delivery_rider' and core.has_role(a.user_id, 'delivery_rider');
  end if;
  if r is null then
    raise exception 'no_test_rider' using errcode = 'P0002';
  end if;
  -- The saved QA merchant's store first. Never the rider's own store.
  select st.* into s from food.stores st join auth.users u on u.id = st.owner_id
  where st.status = 'live' and st.erased_at is null and st.owner_id <> r
    and exists (select 1 from food.menu_items m where m.store_id = st.id and m.is_available)
  order by (u.phone = ltrim(saved ->> 'merchant', '+')) is true desc, st.created_at limit 1;
  if s.id is null then
    raise exception 'no_test_store' using errcode = 'P0002';
  end if;
  -- A customer; without one, the store owner (D41).
  select p.id into c from core.profiles p
  where p.id <> r and p.id <> s.owner_id and core.has_role(p.id, 'customer') order by p.created_at limit 1;
  c := coalesce(c, s.owner_id);

  svc := case when s.kind = 'pasalubong' then 'pasalubong' else 'food' end;
  select * into f from core.fare_configs where service = svc and is_active order by version desc limit 1;
  -- What each delivery adds: the two fixed fees (B365-097).
  select delivery_booking_fee_centavos, delivery_convenience_fee_centavos into booking, convenience
  from core.dispatch_settings;
  share := booking + convenience;
  if f.version is null or share <= 0 then
    raise exception 'no_share' using errcode = '22023';
  end if;

  -- The same lock as food.admin_record_remittance.
  perform pg_advisory_xact_lock(hashtext('remit:' || r::text));
  select rider_cash_limit_centavos into lim from core.dispatch_settings;
  was := food.rider_cash_owed(r);
  if was >= lim then
    raise exception 'at_limit' using errcode = '22023';
  end if;
  owed := was;

  -- No alerts, chat lines or online-rider checks for orders that are already
  -- over. Part of this transaction: an error switches them on again too.
  alter table food.orders disable trigger user;
  alter table food.order_events disable trigger user;
  while owed + share < lim and n < 600 loop
    -- Most trips are 1 to 2 km; every fourth one is 3 km.
    dist := case when n % 4 = 3 then 3000 else 1000 + 250 * (n % 4) end;
    fee := f.base_fee_centavos + greatest(ceil((dist - f.base_distance_m) / 1000.0), 0)::int * f.per_km_centavos;
    -- About five orders a day, the last one half an hour ago.
    done_at := now() - interval '30 minutes' - n * interval '5 hours';
    drop_at := extensions.st_project(s.location, dist * 0.7, radians((n * 47) % 360));

    insert into core.fee_quotes (user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
      rider_pay_centavos, booking_fee_centavos, convenience_fee_centavos, fare_version, polyline6, created_at, expires_at)
    values (c, svc, s.location, drop_at, dist, dist / 6, fee, fee, booking, convenience, f.version, '',
      done_at - interval '40 minutes', done_at - interval '30 minutes')
    returning id into q;
    insert into food.orders (service, status, customer_id, store_id, rider_id, quote_id, delivery_fee_centavos,
      rider_pay_centavos, booking_fee_centavos, convenience_fee_centavos, cash_due_centavos, store_paid_by, pickup_text, pickup, dropoff_text, dropoff, note,
      prep_minutes, placed_at, updated_at)
    values (svc, 'delivered', c, s.id, r, q, fee, fee, booking, convenience, 0, 'rider', s.name || ', ' || s.street, s.location,
      'Test address ' || n + 1 || ', near ' || s.name, drop_at, 'Test order, not real', 15,
      done_at - interval '40 minutes', done_at)
    returning id into o;
    -- One or two items from the menu.
    insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty, list_price_centavos)
    select o, m.id, m.name, m.price_centavos, 1, m.price_centavos from food.menu_items m
    where m.store_id = s.id and m.is_available order by md5(m.id::text || n) limit 1 + n % 2;
    select sum(i.unit_price_centavos * i.qty) into total from food.order_items i where i.order_id = o;
    update food.orders set items_total_centavos = total, cash_due_centavos = total + fee + share where id = o;
    insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note, at)
    values
      (o, null, 'placed', c, 'customer', null, done_at - interval '40 minutes'),
      (o, 'placed', 'accepted', s.owner_id, 'merchant', null, done_at - interval '38 minutes'),
      (o, 'accepted', 'preparing', s.owner_id, 'merchant', null, done_at - interval '36 minutes'),
      (o, 'preparing', 'preparing', r, 'rider', 'rider assigned', done_at - interval '30 minutes'),
      (o, 'preparing', 'ready', s.owner_id, 'merchant', null, done_at - interval '22 minutes'),
      (o, 'ready', 'picked_up', r, 'rider', null, done_at - interval '15 minutes'),
      (o, 'picked_up', 'delivered', r, 'rider', null, done_at);
    owed := owed + share;
    n := n + 1;
  end loop;
  alter table food.orders enable trigger user;
  alter table food.order_events enable trigger user;

  owed := food.rider_cash_owed(r);
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_actor, 'staging.test_rider_orders', 'profile', r::text,
    jsonb_build_object('orders', n, 'before', was, 'after', owed));
  return jsonb_build_object('rider', (select display_name from core.profiles where id = r), 'orders', n,
    'owed_centavos', owed, 'limit_centavos', lim);
end;
$$;
