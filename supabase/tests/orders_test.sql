-- pgTAP: place order (server prices, quote checks, deposit), state machine,
-- no double actions, rider pool and grab race, item not available.
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(26);

-- People
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', '639171110001', '{}'),                               -- customer
  ('00000000-0000-0000-0000-0000000000a2', '639171110002', '{"signup_as":"merchant"}'),         -- merchant
  ('00000000-0000-0000-0000-0000000000a3', '639171110003', '{"signup_as":"delivery_rider"}'),   -- rider 1
  ('00000000-0000-0000-0000-0000000000a4', '639171110004', '{"signup_as":"delivery_rider"}');   -- rider 2
update core.account_roles set status = 'active' where user_id in (
  '00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000a4');

-- Store open all week, with a deposit rule: items total >= 1000 pesos -> 50%
insert into food.stores (id, owner_id, status, name, barangay_code, street, location,
  deposit_threshold_centavos, deposit_kind, deposit_value)
values ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000a2', 'live',
  'Kusina ni Aling Nena', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)', 100000, 'percent', 50);
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-00000000c001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-00000000c001', 'Chicken inasal', 12900),
  ('00000000-0000-0000-0000-00000000f002', '00000000-0000-0000-0000-00000000c001', 'Halo-halo', 9500),
  ('00000000-0000-0000-0000-00000000f003', '00000000-0000-0000-0000-00000000c001', 'Lechon tray', 120000);

-- Customer address and quotes
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-00000000ad01', '00000000-0000-0000-0000-0000000000a1', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
create temp table _q1 as select core.create_fee_quote('00000000-0000-0000-0000-0000000000a1', 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}');
create temp table _q2 as select core.create_fee_quote('00000000-0000-0000-0000-0000000000a1', 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}');
create temp table qs as select id, row_number() over (order by created_at, id) n from core.fee_quotes;

-- 0) No approved KYC: cash on delivery is refused by the server.
select is((food.place_order('00000000-0000-0000-0000-0000000000a1', '018f0000-0000-7000-8000-00000000aa00', repeat('0', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-00000000c001', 'quote_id', (select id from qs where n = 1),
    'address_id', '00000000-0000-0000-0000-00000000ad01',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f001', 'qty', 1)))) -> 'body') ->> 'code',
  'cod_kyc_required', 'unverified customer cannot place a COD order');
-- Synthetic approved KYC (ID + selfie) for the customer.
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000000a1', t, '00000000-0000-0000-0000-0000000000a1/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000000a2', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;

-- 1) Place order: app sends no prices; server uses the menu.
create temp table r1 as select food.place_order('00000000-0000-0000-0000-0000000000a1', '018f0000-0000-7000-8000-00000000aa01', repeat('a', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-00000000c001', 'quote_id', (select id from qs where n = 1),
    'address_id', '00000000-0000-0000-0000-00000000ad01',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f001', 'qty', 2),
                               jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f002', 'qty', 1),
                               jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f002', 'qty', 1, 'price_centavos', 1)))) as r;
select is((select (r ->> 'http_status')::int from r1), 201, 'order placed');
create temp table o1 as select ((r -> 'body') ->> 'order_id')::uuid as id from r1;
select is((select items_total_centavos from food.orders where id = (select id from o1)), 12900 * 2 + 9500 * 2, 'items priced from the menu');
select is((select cash_due_centavos from food.orders where id = (select id from o1)), 12900 * 2 + 9500 * 2 + 6300 + 1000, 'cash due = items + delivery fee + fixed fees');

-- 2) Same key again (double tap) returns the same order, no second order.
select is((select ((food.place_order('00000000-0000-0000-0000-0000000000a1', '018f0000-0000-7000-8000-00000000aa01', repeat('a', 64), '{}') -> 'body') ->> 'order_id')::uuid), (select id from o1), 'double tap replays the first order');
select is((select count(*)::int from food.orders), 1, 'still one order');

-- 3) Re-using a used quote with a new key is refused.
select is((food.place_order('00000000-0000-0000-0000-0000000000a1', '018f0000-0000-7000-8000-00000000aa02', repeat('b', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-00000000c001', 'quote_id', (select id from qs where n = 1),
    'address_id', '00000000-0000-0000-0000-00000000ad01',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f001', 'qty', 1)))) -> 'body') ->> 'code',
  'quote_expired', 'a quote can be used once');

-- 4) Large order goes to awaiting_deposit with 50% deposit.
create temp table r2 as select food.place_order('00000000-0000-0000-0000-0000000000a1', '018f0000-0000-7000-8000-00000000aa03', repeat('c', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-00000000c001', 'quote_id', (select id from qs where n = 2),
    'address_id', '00000000-0000-0000-0000-00000000ad01',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f003', 'qty', 1)))) as r;
select is((select (r -> 'body') ->> 'status' from r2), 'awaiting_deposit', 'large order waits for deposit');
select is((select deposit_centavos from food.orders where id = ((select r -> 'body' ->> 'order_id' from r2))::uuid), 60000, 'deposit is 50% of items');
select is((select cash_due_centavos from food.orders where id = ((select r -> 'body' ->> 'order_id' from r2))::uuid), 120000 + 6300 + 1000 - 60000, 'cash due minus deposit');

-- 5) State machine
select is((food.order_move('00000000-0000-0000-0000-0000000000a1', '018f0000-0000-7000-8000-00000000bb01', (select id from o1), 'placed', 'accepted', p_prep_minutes => 10) ->> 'http_status')::int, 403, 'customer cannot accept');
select is((food.mark_items_unavailable('00000000-0000-0000-0000-0000000000a2', (select id from o1), array['00000000-0000-0000-0000-00000000f002'::uuid]
  || array(select id from food.order_items where order_id = (select id from o1) and menu_item_id = '00000000-0000-0000-0000-00000000f002')) -> 'body' ->> 'items_total_centavos')::int,
  25800, 'missing item removed from total');
select is((select cash_due_centavos from food.orders where id = (select id from o1)), 25800 + 6300 + 1000, 'cash due updated');
-- The customer had their turn to replace it (item_change_test.sql).
update food.orders set change_turn = 'done' where id = (select id from o1);
select is((food.order_move('00000000-0000-0000-0000-0000000000a2', '018f0000-0000-7000-8000-00000000bb02', (select id from o1), 'placed', 'accepted', p_prep_minutes => 10) ->> 'http_status')::int, 200, 'merchant accepts');
select is((food.order_move('00000000-0000-0000-0000-0000000000a2', '018f0000-0000-7000-8000-00000000bb02', (select id from o1), 'placed', 'accepted', p_prep_minutes => 10) ->> 'http_status')::int, 200, 'double tap on accept replays OK');
select is((food.order_move('00000000-0000-0000-0000-0000000000a2', '018f0000-0000-7000-8000-00000000bb03', (select id from o1), 'placed', 'accepted', p_prep_minutes => 10) -> 'body' ->> 'code'), 'already_moved', 'second accept with new key: already moved');
select is((select count(*)::int from food.order_events where order_id = (select id from o1) and to_status = 'accepted'), 1, 'one accepted event only');

-- 6) Rider pool and grab race (the rider is online next to the store)
insert into food.rider_presence (rider_id, position)
select '00000000-0000-0000-0000-0000000000a3', pickup from food.orders where id = (select id from o1);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 1, 'rider sees the accepted order in the pool');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 0, 'customers see no pool');
reset role;
select is((food.rider_grab('00000000-0000-0000-0000-0000000000a3', '018f0000-0000-7000-8000-00000000cc01', (select id from o1)) ->> 'http_status')::int, 200, 'rider 1 grabs');
select is((food.rider_grab('00000000-0000-0000-0000-0000000000a4', '018f0000-0000-7000-8000-00000000cc02', (select id from o1)) -> 'body' ->> 'code'), 'taken', 'rider 2 is too late');
select is((food.order_move('00000000-0000-0000-0000-0000000000a3', '018f0000-0000-7000-8000-00000000bb04', (select id from o1), 'accepted', 'picked_up') ->> 'http_status')::int, 403, 'rider cannot pick up before ready');
select is((food.order_move('00000000-0000-0000-0000-0000000000a2', '018f0000-0000-7000-8000-00000000bb05', (select id from o1), 'accepted', 'preparing') ->> 'http_status')::int, 200, 'preparing');
select is((food.order_move('00000000-0000-0000-0000-0000000000a2', '018f0000-0000-7000-8000-00000000bb06', (select id from o1), 'preparing', 'ready') ->> 'http_status')::int, 200, 'ready');
select is((food.order_move('00000000-0000-0000-0000-0000000000a3', '018f0000-0000-7000-8000-00000000bb07', (select id from o1), 'ready', 'picked_up') ->> 'http_status')::int, 200, 'picked up');
select is((food.order_move('00000000-0000-0000-0000-0000000000a3', '018f0000-0000-7000-8000-00000000bb08', (select id from o1), 'picked_up', 'delivered') ->> 'http_status')::int, 200, 'delivered');

select * from finish();
rollback;
