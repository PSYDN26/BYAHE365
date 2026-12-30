-- B365-094 Sherwin, 2026-12-30: the staging rider needs completed orders in the
-- lists, not only a cash balance, so he can test the cash limit by hand (M-48).
-- Replaces core.set_test_rider_cash. STAGING only (core.wipe_allowed).
--
-- Adds delivered cash orders for the test rider, up to just under the current
-- limit, so that one more real delivery reaches it. Only adds, never changes or
-- removes anything. At PHP 500 this is about 45 orders. Safe to press again,
-- also after a remittance.
drop function core.set_test_rider_cash(uuid);

-- p_actor is null only for the owner's workflow step (staging-db.yml).
create function core.add_test_rider_orders(p_actor uuid)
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
  least_share int;
  n int := 0;
  dist int;
  fee int;
  pay int;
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
  least_share := f.base_fee_centavos - f.base_fee_centavos * f.rider_share_bp / 10000;
  if least_share is null or least_share <= 0 then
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
  while owed + least_share < lim and n < 600 loop
    -- Most trips are 1 to 2 km; every fourth one is 3 km.
    dist := case when n % 4 = 3 then 3000 else 1000 + 250 * (n % 4) end;
    fee := f.base_fee_centavos + greatest(ceil((dist - f.base_distance_m) / 1000.0), 0)::int * f.per_km_centavos;
    pay := fee * f.rider_share_bp / 10000;
    if owed + fee - pay >= lim then
      dist := 1000;
      fee := f.base_fee_centavos;
      pay := fee - least_share;
    end if;
    -- About five orders a day, the last one half an hour ago.
    done_at := now() - interval '30 minutes' - n * interval '5 hours';
    drop_at := extensions.st_project(s.location, dist * 0.7, radians((n * 47) % 360));

    insert into core.fee_quotes (user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
      rider_pay_centavos, fare_version, polyline6, created_at, expires_at)
    values (c, svc, s.location, drop_at, dist, dist / 6, fee, pay, f.version, '',
      done_at - interval '40 minutes', done_at - interval '30 minutes')
    returning id into q;
    insert into food.orders (service, status, customer_id, store_id, rider_id, quote_id, delivery_fee_centavos,
      rider_pay_centavos, cash_due_centavos, store_paid_by, pickup_text, pickup, dropoff_text, dropoff, note,
      prep_minutes, placed_at, updated_at)
    values (svc, 'delivered', c, s.id, r, q, fee, pay, 0, 'rider', s.name || ', ' || s.street, s.location,
      'Test address ' || n + 1 || ', near ' || s.name, drop_at, 'Test order, not real', 15,
      done_at - interval '40 minutes', done_at)
    returning id into o;
    -- One or two items from the menu.
    insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty, list_price_centavos)
    select o, m.id, m.name, m.price_centavos, 1, m.price_centavos from food.menu_items m
    where m.store_id = s.id and m.is_available order by md5(m.id::text || n) limit 1 + n % 2;
    select sum(i.unit_price_centavos * i.qty) into total from food.order_items i where i.order_id = o;
    update food.orders set items_total_centavos = total, cash_due_centavos = total + fee where id = o;
    insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note, at)
    values
      (o, null, 'placed', c, 'customer', null, done_at - interval '40 minutes'),
      (o, 'placed', 'accepted', s.owner_id, 'merchant', null, done_at - interval '38 minutes'),
      (o, 'accepted', 'preparing', s.owner_id, 'merchant', null, done_at - interval '36 minutes'),
      (o, 'preparing', 'preparing', r, 'rider', 'rider assigned', done_at - interval '30 minutes'),
      (o, 'preparing', 'ready', s.owner_id, 'merchant', null, done_at - interval '22 minutes'),
      (o, 'ready', 'picked_up', r, 'rider', null, done_at - interval '15 minutes'),
      (o, 'picked_up', 'delivered', r, 'rider', null, done_at);
    owed := owed + fee - pay;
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

-- Only the owner calls this: the Edge Function's connection and the workflow.
revoke all on function core.add_test_rider_orders(uuid) from public, anon, authenticated, service_role;
