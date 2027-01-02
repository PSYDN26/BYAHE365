-- pgTAP: B365-073 customer pick-up orders (no rider, flat 10-peso fee).
begin;
-- No rider is online, and new deliveries pause without riders.
update core.dispatch_settings set pause_without_riders = true;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(60);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e1001', '639177400001', '{}'),
  ('00000000-0000-0000-0000-0000000e1002', '639177400002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000e1003', '639177400003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000e1004', '639177400004', '{}'),
  ('00000000-0000-0000-0000-0000000e1005', '639177400005', '{}');
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-0000000e1002', '00000000-0000-0000-0000-0000000e1003');
delete from core.account_roles where user_id = '00000000-0000-0000-0000-0000000e1004';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000e1004';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location, delivery_limit_m)
values ('00000000-0000-0000-0000-0000000e5001', '00000000-0000-0000-0000-0000000e1002', 'live',
  'Pick Grill', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)', 1000);
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000e5001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos, is_available) values
  ('00000000-0000-0000-0000-0000000ef001', '00000000-0000-0000-0000-0000000e5001', 'Inasal', 15000, true),
  ('00000000-0000-0000-0000-0000000ef002', '00000000-0000-0000-0000-0000000e5001', 'Halo-halo', 9000, true);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000ead01', '00000000-0000-0000-0000-0000000e1001', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000e1001', t, '00000000-0000-0000-0000-0000000e1001/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000e1002', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
create temp table q as select (core.create_fee_quote('00000000-0000-0000-0000-0000000e1001', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 900, 480, 'p', '{}')).id;

create function pg_temp.place(who text, extra jsonb default '{}') returns jsonb language sql as $$
  select food.place_order(('00000000-0000-0000-0000-0000000e100' || who)::uuid, gen_random_uuid(), repeat('1', 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000e5001', 'fulfilment', 'pickup',
      'items', '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":1},
                 {"menu_item_id":"00000000-0000-0000-0000-0000000ef002","qty":1}]'::jsonb) || extra)
$$;
create function pg_temp.act(who text) returns void language sql as $$
  select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000e100' || who || '","role":"authenticated"}', true)
$$;
create function pg_temp.move(who text, o uuid, a text, b text, prep int default null) returns text language sql as $$
  select coalesce(r -> 'body' ->> 'code', r -> 'body' ->> 'status') from
    food.order_move(('00000000-0000-0000-0000-0000000e100' || who)::uuid, gen_random_uuid(), o, a::food.order_status,
      b::food.order_status, p_prep_minutes => prep) r
$$;
create function pg_temp.told(who text, words text) returns int language sql as $$
  select count(*)::int from core.notification_outbox
  where user_id = ('00000000-0000-0000-0000-0000000e100' || who)::uuid and body like '%' || words || '%'
$$;

-- 1. Placing: no quote, no address, no rider online.
create temp table r1 as select pg_temp.place('1') r;
create temp table o1 as select (r -> 'body' ->> 'order_id')::uuid id from r1;
select is((select r ->> 'http_status' from r1), '201', 'placed without a quote, an address or a rider online');
select is((select array[items_total_centavos, delivery_fee_centavos, booking_fee_centavos, convenience_fee_centavos, rider_pay_centavos, cash_due_centavos]
  from food.orders where id = (select id from o1)), array[24000, 0, 500, 500, 0, 25000], '240 items + 5 + 5 = 250, no delivery fee');
select is((select fulfilment || ' ' || service || ' ' || dropoff_text from food.orders where id = (select id from o1)),
  'pickup food Pick Grill, Rizal St.', 'a food order collected at the store');
select is(pg_temp.told('2', 'Customer pick-up, no rider'), 1, 'the store alert says pick-up');
select throws_ok($$select pg_temp.place('1', jsonb_build_object('fulfilment', 'delivery', 'quote_id', (select id from q),
  'address_id', '00000000-0000-0000-0000-0000000ead01'))$$, 'no_riders_online', 'a delivery still needs a rider online');
select is(pg_temp.place('1', '{"fulfilment":"delivery"}') -> 'body' ->> 'code', 'quote_expired', 'a delivery still needs a quote');
select is(pg_temp.place('1', '{"fulfilment":"drone"}') -> 'body' ->> 'code', 'bad_request', 'an unknown way is refused');
select is(pg_temp.place('1', '{"store_id":null}') -> 'body' ->> 'code', 'bad_request', 'a pick-up needs a store');
select is(pg_temp.place('5') -> 'body' ->> 'code', 'cod_kyc_required', 'the ID rule for cash orders stays');
update food.stores set status = 'paused' where id = '00000000-0000-0000-0000-0000000e5001';
select is(pg_temp.place('1') -> 'body' ->> 'code', 'store_closed', 'a closed store takes no pick-up');
update food.stores set status = 'live' where id = '00000000-0000-0000-0000-0000000e5001';
select is((select count(*)::int from food.orders where customer_id = '00000000-0000-0000-0000-0000000e1001'), 1, 'refused orders leave nothing');

-- 2. The store: preparation time, then a ready time. No arrival, no rider.
insert into food.rider_presence (rider_id, position) values ('00000000-0000-0000-0000-0000000e1003', 'SRID=4326;POINT(121.1803 13.4115)');
select is(pg_temp.move('2', (select id from o1), 'placed', 'accepted'), 'prep_time_needed', 'the preparation time is still needed');
select is(pg_temp.move('2', (select id from o1), 'placed', 'accepted', 15), 'accepted', 'accepted with 15 minutes');
select is((select (extract(epoch from ready_due_at - now()) / 60)::int from food.orders where id = (select id from o1)), 15, 'ready in 15 minutes');
select ok((select eta_at is null and rider_open_at is null from food.orders where id = (select id from o1)), 'no arrival time and no time for riders');
select is(pg_temp.told('1', 'Step 2 of 5: The store confirmed your order. Ready for you at about'), 1, 'the customer gets the ready time');
select is(pg_temp.move('2', (select id from o1), 'accepted', 'delivered'), 'not_allowed', 'the store cannot skip steps');
select is(pg_temp.move('2', (select id from o1), 'accepted', 'preparing'), 'preparing', 'preparing');
select is(pg_temp.move('2', (select id from o1), 'preparing', 'ready'), 'ready', 'ready');
select ok((select eta_at is null and rider_open_at is null from food.orders where id = (select id from o1)), 'ready does not open it to riders');
select is(pg_temp.told('1', 'Your order is ready. Collect it at Pick Grill, Rizal St.. Show '), 1, 'the customer is told to come');
select is(pg_temp.told('1', 'and pay ₱250.00.'), 1, 'with the cash to bring');
select is((select channel from core.notification_outbox where body like '%Collect it at Pick Grill%'), 'alert', 'and it rings');

-- 3. Riders and staff.
select is(food.open_jobs_to_riders(), 0, 'the cron job does not open it');
select is(food.tell_riders((select id from o1)), false, 'riders are not told');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000e1003' and title = 'New job'), 0, 'no job alert');
select pg_temp.act('3');
select is((select count(*)::int from food.rider_pool()), 0, 'not in the job list');
select is(food.rider_grab('00000000-0000-0000-0000-0000000e1003', gen_random_uuid(), (select id from o1)) -> 'body' ->> 'code', 'taken', 'a rider cannot take it');
select throws_ok($$update food.orders set rider_id = '00000000-0000-0000-0000-0000000e1003' where id = (select id from o1)$$,
  '23514', null, 'the table itself refuses a rider');
select pg_temp.act('4');
select throws_ok($$select food.admin_assign_rider((select id from o1), '00000000-0000-0000-0000-0000000e1003', 'late order')$$,
  'cannot_assign_now', 'staff cannot give it to a rider');
select is((select count(*)::int from food.admin_late_orders()), 0, 'not late yet');
update food.order_events set at = now() - interval '61 minutes' where order_id = (select id from o1);
select is((select reason || ' ' || fulfilment from food.admin_late_orders()), 'Customer has not collected pickup', 'after an hour staff see it');

-- 4. Handing over.
select is(pg_temp.move('1', (select id from o1), 'ready', 'delivered'), 'not_allowed', 'the customer cannot close it');
select is(pg_temp.move('2', (select id from o1), 'ready', 'delivered'), 'delivered', 'the store hands it over');
select is(pg_temp.told('1', 'Step 5 of 5: Collected. Thank you!'), 1, 'the customer is thanked');
select is((select body from food.order_messages where order_id = (select id from o1) order by id desc limit 1),
  'Collected. This chat is now read-only.', 'the chat closes');

-- The store took the 10 pesos in cash and owes them to BYAHE365.
create function pg_temp.owed() returns int language sql as $$ select food.store_fees_owed('00000000-0000-0000-0000-0000000e5001') $$;
select is(pg_temp.owed(), 1000, 'the store owes 10 pesos after the hand-over');
update food.orders set version = version + 1, status = 'delivered' where id = (select id from o1);
select is(pg_temp.owed(), 1000, 'counted one time');
select pg_temp.act('2');
select is(food.my_store_fees('00000000-0000-0000-0000-0000000e5001') ->> 'owed_centavos', '1000', 'the owner sees it');
select throws_ok($$select * from food.admin_store_fees()$$, '42501', null, 'the owner cannot open the staff list');
select throws_ok($$select food.admin_record_store_fees('00000000-0000-0000-0000-0000000e5001', 1000, null)$$, '42501', null, 'or record a payment');
select pg_temp.act('1');
select throws_ok($$select food.my_store_fees('00000000-0000-0000-0000-0000000e5001')$$, 'not_allowed', 'a customer sees nothing');
select pg_temp.act('4');
select is((select name || ' ' || owed_centavos from food.admin_store_fees()), 'Pick Grill 1000', 'staff see who owes');
select throws_ok($$select food.admin_record_store_fees('00000000-0000-0000-0000-0000000e5001', 1001, null)$$, 'more_than_owed', 'not more than owed');
select throws_ok($$select food.admin_record_store_fees('00000000-0000-0000-0000-0000000e5001', 0, null)$$, 'bad_amount', 'not zero');
select is(food.admin_record_store_fees('00000000-0000-0000-0000-0000000e5001', 600, 'receipt 1'), 400, 'a part payment leaves 4 pesos');
select is(pg_temp.told('2', 'Byahe365 recorded ₱6.00 from your store.'), 1, 'the store is told');
select is(food.admin_record_store_fees('00000000-0000-0000-0000-0000000e5001', 400, null), 0, 'the rest is paid');

-- 5. The customer does not come.
create temp table o2 as select (pg_temp.place('1') -> 'body' ->> 'order_id')::uuid id;
select is(pg_temp.move('2', (select id from o2), 'placed', 'accepted', 5) || pg_temp.move('2', (select id from o2), 'accepted', 'preparing')
  || pg_temp.move('2', (select id from o2), 'preparing', 'ready'), 'acceptedpreparingready', 'a second order is ready');
select is(pg_temp.move('2', (select id from o2), 'ready', 'cancelled'), 'cancelled', 'the store can end it');
select is(pg_temp.owed(), 0, 'nothing is owed for an order nobody collected');

-- 6. Missing items: the fees stay in the total.
create temp table o3 as select (pg_temp.place('1') -> 'body' ->> 'order_id')::uuid id;
select is(food.mark_items_unavailable('00000000-0000-0000-0000-0000000e1002', (select id from o3),
  (select array_agg(id) from food.order_items where order_id = (select id from o3) and name = 'Halo-halo')) -> 'body' ->> 'cash_due_centavos',
  '16000', '150 + 10 after one item is out');
select pg_temp.act('1');
select is(food.preview_item_change((select id from o3), '[]') -> 'body' ->> 'cash_due_centavos', '16000', 'the preview has the fees too');

-- 7. A deposit. Paying the store directly has no meaning at the counter.
select is((pg_temp.place('1', '{"pay_store":"customer"}') -> 'body' ->> 'cash_due_centavos')::int, 25000, 'pay_store is ignored');
update food.stores set deposit_threshold_centavos = 20000, deposit_kind = 'percent', deposit_value = 50 where id = '00000000-0000-0000-0000-0000000e5001';
create temp table r4 as select pg_temp.place('1') r;
select is((select r -> 'body' ->> 'status' from r4), 'awaiting_deposit', 'a large pick-up still asks a deposit');
select is((select (r -> 'body' ->> 'cash_due_centavos')::int from r4), 13000, '250 minus the deposit of 120');

-- 8. A delivery does not get the new store steps.
update core.dispatch_settings set pause_without_riders = false;
update food.stores set deposit_threshold_centavos = null, deposit_kind = null, deposit_value = null;
create temp table o5 as select (pg_temp.place('1', jsonb_build_object('fulfilment', 'delivery', 'quote_id', (select id from q),
  'address_id', '00000000-0000-0000-0000-0000000ead01')) -> 'body' ->> 'order_id')::uuid id;
select is((select booking_fee_centavos + convenience_fee_centavos from food.orders where id = (select id from o5)), 1000, 'a delivery has its own two fixed fees');
update food.orders set status = 'ready' where id = (select id from o5);
select is(pg_temp.move('2', (select id from o5), 'ready', 'delivered'), 'not_allowed', 'the store cannot close a delivery');
select is(pg_temp.move('2', (select id from o5), 'ready', 'cancelled'), 'not_allowed', 'or cancel it when it is ready');
select throws_ok($$update food.orders set quote_id = null where id = (select id from o5)$$, '23514', null, 'a delivery keeps its quote');

select * from finish();
rollback;
