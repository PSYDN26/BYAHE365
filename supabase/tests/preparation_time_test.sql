-- pgTAP: B365-072 preparation time, estimated arrival and when riders see the job.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(42);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000f1001', '639177300001', '{}'),
  ('00000000-0000-0000-0000-0000000f1002', '639177300002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000f1003', '639177300003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000f1004', '639177300004', '{}');
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-0000000f1002', '00000000-0000-0000-0000-0000000f1003');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000f5001', '00000000-0000-0000-0000-0000000f1002', 'live',
  'Swap Grill', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000f5001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos, is_available) values
  ('00000000-0000-0000-0000-0000000ff001', '00000000-0000-0000-0000-0000000f5001', 'Inasal', 15000, true),
  ('00000000-0000-0000-0000-0000000ff002', '00000000-0000-0000-0000-0000000f5001', 'Halo-halo', 9000, true),
  ('00000000-0000-0000-0000-0000000ff003', '00000000-0000-0000-0000-0000000f5001', 'Leche flan', 10000, true),
  ('00000000-0000-0000-0000-0000000ff004', '00000000-0000-0000-0000-0000000f5001', 'Sold out cake', 5000, false);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000fad01', '00000000-0000-0000-0000-0000000f1001', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000f1001', t, '00000000-0000-0000-0000-0000000f1001/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000f1002', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
create temp table _q as select core.create_fee_quote('00000000-0000-0000-0000-0000000f1001', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') from generate_series(1, 7);
create temp table qs as select id, row_number() over (order by created_at, id) n from core.fee_quotes
  where user_id = '00000000-0000-0000-0000-0000000f1001';

-- Every order: 1 Inasal (150) + 1 Halo-halo (90).
create function pg_temp.place(n int, pay text default 'rider') returns uuid language sql as $$
  select (food.place_order('00000000-0000-0000-0000-0000000f1001', gen_random_uuid(), repeat(n::text, 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000f5001', 'quote_id', (select id from qs where qs.n = place.n),
      'address_id', '00000000-0000-0000-0000-0000000fad01', 'pay_store', pay,
      'items', '[{"menu_item_id":"00000000-0000-0000-0000-0000000ff001","qty":1},
                 {"menu_item_id":"00000000-0000-0000-0000-0000000ff002","qty":1}]'::jsonb)) -> 'body' ->> 'order_id')::uuid
$$;
create function pg_temp.act(who text) returns void language sql as $$
  select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f100' || who || '","role":"authenticated"}', true)
$$;
create function pg_temp.line(o uuid, item text) returns uuid language sql as $$
  select id from food.order_items where order_id = o and name = item order by added_later desc limit 1
$$;
create function pg_temp.mark(o uuid, variadic items text[]) returns jsonb language sql as $$
  select food.mark_items_unavailable('00000000-0000-0000-0000-0000000f1002', o,
    (select array_agg(pg_temp.line(o, i)) from unnest(items) i))
$$;
create function pg_temp.move(o uuid, a text, b text, prep int default null) returns text language sql as $$
  select coalesce(r -> 'body' ->> 'code', r -> 'body' ->> 'status') from
    food.order_move('00000000-0000-0000-0000-0000000f1002', gen_random_uuid(), o, a::food.order_status, b::food.order_status,
      p_prep_minutes => prep) r
$$;
create function pg_temp.grab(o uuid) returns text language sql as $$
  select coalesce(r -> 'body' ->> 'code', r -> 'body' ->> 'status') from
    food.rider_grab('00000000-0000-0000-0000-0000000f1003', gen_random_uuid(), o) r
$$;
-- What the rider sees in the job list.
create function pg_temp.pool(o uuid) returns int language sql as $$
  select pg_temp.act('3'); select count(*)::int from food.rider_pool() where order_id = o
$$;
create function pg_temp.jobs(o uuid) returns int language sql as $$
  select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000f1003'
    and title = 'New job' and data ->> 'order_id' = o::text
$$;
create function pg_temp.mins(t timestamptz) returns int language sql as $$ select (extract(epoch from t - now()) / 60)::int $$;
create function pg_temp.told(who text, words text) returns int language sql as $$
  select count(*)::int from core.notification_outbox
  where user_id = ('00000000-0000-0000-0000-0000000f100' || who)::uuid and body like '%' || words || '%'
$$;

insert into food.rider_presence (rider_id, position) values ('00000000-0000-0000-0000-0000000f1003', 'SRID=4326;POINT(121.1803 13.4115)');

-- 1. A 25-minute order: the store must give the time (drive time is 8 minutes).
create temp table o1 as select pg_temp.place(1) id;
select is((select data ->> 'sound' from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000f1002'
  and title like 'New order%'), 'new_order', 'the store alert has the new-order sound');
select is(pg_temp.move((select id from o1), 'placed', 'accepted'), 'prep_time_needed', 'no preparation time, no accept');
select is(pg_temp.move((select id from o1), 'placed', 'accepted', 0), 'bad_prep_time', '0 minutes is refused');
select is(pg_temp.move((select id from o1), 'placed', 'accepted', 121), 'bad_prep_time', 'more than 120 minutes is refused');
select is((select status::text from food.orders where id = (select id from o1)), 'placed', 'a refused accept changes nothing');
select is(pg_temp.move((select id from o1), 'placed', 'accepted', 25), 'accepted', 'accepted with 25 minutes');
select is((select array[pg_temp.mins(ready_due_at), pg_temp.mins(rider_open_at), pg_temp.mins(eta_at)] from food.orders
  where id = (select id from o1)), array[25, 15, 33], 'ready in 25, riders in 15, arrives in 33 minutes');
select is(pg_temp.told('1', 'The store confirmed your order. Preparation: about 25 minutes. Arrives about'), 1, 'the customer gets the confirmation');
select is((select count(*)::int from food.order_messages where order_id = (select id from o1) and body = 'Order accepted. Preparation: about 25 minutes.'),
  1, 'the chat says it too');

-- 2. Riders: nothing until 10 minutes are left.
select is(pg_temp.pool((select id from o1)), 0, 'riders do not see it yet');
select is(pg_temp.jobs((select id from o1)), 0, 'riders are not alerted yet');
select is(pg_temp.grab((select id from o1)), 'not_open_yet', 'a rider cannot take it yet');
select is(food.open_jobs_to_riders(), 0, 'the cron job opens nothing early');
select is(pg_temp.move((select id from o1), 'accepted', 'preparing'), 'preparing', 'the store starts preparing');
select is(pg_temp.pool((select id from o1)), 0, 'preparing does not open it');
-- 15 minutes later.
update food.orders set ready_due_at = ready_due_at - interval '15 minutes', rider_open_at = rider_open_at - interval '15 minutes',
  eta_at = eta_at - interval '15 minutes' where id = (select id from o1);
select is(pg_temp.pool((select id from o1)), 1, 'with 10 minutes left riders see it');
select is(food.open_jobs_to_riders(), 1, 'the cron job alerts riders');
select is(food.open_jobs_to_riders(), 0, 'only one time');
select is(pg_temp.jobs((select id from o1)), 1, 'the rider has one alert');
select is(pg_temp.move((select id from o1), 'preparing', 'ready'), 'ready', 'ready');
select is(pg_temp.jobs((select id from o1)), 1, 'ready does not alert again');
select is(pg_temp.grab((select id from o1)), 'ready', 'the rider takes it');
select is((food.order_move('00000000-0000-0000-0000-0000000f1003', gen_random_uuid(), (select id from o1), 'ready', 'picked_up') ->> 'http_status')::int,
  200, 'picked up');
select is((select pg_temp.mins(eta_at) from food.orders where id = (select id from o1)), 8, 'after pick-up: only the drive is left');
update food.orders set status = 'delivered' where id = (select id from o1);

-- 3. Ready before the set time opens the job at once.
create temp table o2 as select pg_temp.place(2) id;
select pg_temp.move((select id from o2), 'placed', 'accepted', 40), pg_temp.move((select id from o2), 'accepted', 'preparing');
select is(pg_temp.pool((select id from o2)), 0, '40 minutes: hidden');
select is(pg_temp.move((select id from o2), 'preparing', 'ready'), 'ready', 'ready early');
select is(pg_temp.pool((select id from o2)), 1, 'riders see it at once');
select is(pg_temp.jobs((select id from o2)), 1, 'and are alerted at once');
select is((select pg_temp.mins(eta_at) from food.orders where id = (select id from o2)), 18, 'the arrival moves earlier');

-- 4. Short preparation: open at once. A late kitchen moves the arrival later.
create temp table o3 as select pg_temp.place(3) id;
select pg_temp.move((select id from o3), 'placed', 'accepted', 5);
select is(pg_temp.pool((select id from o3)), 1, '5 minutes: riders see it at once');
select is(pg_temp.jobs((select id from o3)), 1, 'and are alerted at once');
select is((select pg_temp.mins(eta_at) from food.orders where id = (select id from o3)), 18, 'the rider still needs time to come');
select pg_temp.move((select id from o3), 'accepted', 'preparing');
update food.orders set eta_at = now() - interval '3 minutes' where id = (select id from o3);
select pg_temp.move((select id from o3), 'preparing', 'ready');
select is((select pg_temp.mins(eta_at) from food.orders where id = (select id from o3)), 8, 'the arrival is never in the past');

-- 5. Staff: "No rider yet" counts from when riders could see the job.
create temp table o4 as select pg_temp.place(4) id;
select pg_temp.move((select id from o4), 'placed', 'accepted', 30);
update food.order_events set at = now() - interval '12 minutes' where order_id = (select id from o4);
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000f1004';
select pg_temp.act('4');
select is((select count(*)::int from food.admin_late_orders() where order_id = (select id from o4)), 0, 'waiting for the kitchen is not "No rider yet"');
update food.orders set rider_open_at = now() - interval '11 minutes' where id = (select id from o4);
select is((select reason from food.admin_late_orders() where order_id = (select id from o4)), 'No rider yet', '11 minutes open without a rider is late');

-- 6. An item change ends with the same preparation time.
create temp table o5 as select pg_temp.place(5) id;
update food.orders set change_turn = 'store' where id = (select id from o5);
select pg_temp.act('2');
select is(food.store_confirm_items((select id from o5), gen_random_uuid()) -> 'body' ->> 'code', 'prep_time_needed', 'confirming new items needs the time too');
select is(food.store_confirm_items((select id from o5), gen_random_uuid(), p_prep_minutes => 20) -> 'body' ->> 'status', 'accepted', 'confirmed with 20 minutes');
select is((select pg_temp.mins(rider_open_at) from food.orders where id = (select id from o5)), 10, 'riders in 10 minutes');

-- 7. Pasalubong does not change.
create temp table o6 as select pg_temp.place(6) id;
update food.orders set service = 'pasalubong' where id = (select id from o6);
select is(pg_temp.move((select id from o6), 'placed', 'accepted'), 'accepted', 'pasalubong needs no preparation time');
select is(pg_temp.pool((select id from o6)), 1, 'riders see it at once, as before');
select is(pg_temp.jobs((select id from o6)), 1, 'and are alerted once');
select ok((select eta_at is null and ready_due_at is null from food.orders where id = (select id from o6)), 'no times on pasalubong');

select * from finish();
rollback;
