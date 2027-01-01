-- pgTAP: old alerts step aside (B365-106), why a voucher gives nothing
-- (B365-107), customer names on the store's history (B365-111).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(14);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000f7001', '639177700001', '{"display_name":"Ana Maria Reyes"}'),
  ('00000000-0000-0000-0000-0000000f7002', '639177700002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000f7003', '639177700003', '{"signup_as":"merchant"}');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000f7a01', '00000000-0000-0000-0000-0000000f7002', 'live', 'QA Grill',
  '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');

-- Alerts of two orders, a chat message and a store alert.
insert into core.notification_outbox (user_id, title, body, data)
select '00000000-0000-0000-0000-0000000f7001', t, 'b', d::jsonb from (values
  ('a1', '{"type":"order","order_id":"A","collapse":"order-A","final":false}'),
  ('items', '{"type":"order","order_id":"A","collapse":"items-A"}'),
  ('chat', '{"type":"chat","order_id":"A"}'),
  ('store', '{"type":"order","order_id":"A","to_app":"web"}'),
  ('b1', '{"type":"order","order_id":"B","collapse":"order-B","final":false}')) v(t, d);
create function pg_temp.unread() returns text language sql as $$
  select string_agg(title, ',' order by id) from core.notification_outbox
  where user_id = '00000000-0000-0000-0000-0000000f7001' and read_at is null $$;
select is(pg_temp.unread(), 'a1,items,chat,store,b1', 'all unread at first');
insert into core.notification_outbox (user_id, title, body, data) values
  ('00000000-0000-0000-0000-0000000f7001', 'a2', 'b', '{"type":"order","order_id":"A","collapse":"order-A","final":false}');
select is(pg_temp.unread(), 'items,chat,store,b1,a2', 'the next step retires the step before it, nothing else');
insert into core.notification_outbox (user_id, title, body, data) values
  ('00000000-0000-0000-0000-0000000f7001', 'a3', 'b', '{"type":"order","order_id":"A","collapse":"order-A","final":true}');
select is(pg_temp.unread(), 'chat,store,b1,a3', 'the last step closes the order''s alerts; chat, the store page and other orders stay');

-- Voucher not bigger than the store discount.
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000f7b01', '00000000-0000-0000-0000-0000000f7a01', 'Inasal', 10000),
  ('00000000-0000-0000-0000-0000000f7b02', '00000000-0000-0000-0000-0000000f7a01', 'Rice', 2000);
insert into food.promotions (id, store_id, kind, title, code, percent, starts_on, ends_on) values
  ('00000000-0000-0000-0000-0000000f7c01', '00000000-0000-0000-0000-0000000f7a01', 'auto', 'Sale', null, 10, food.manila_today(), food.manila_today()),
  ('00000000-0000-0000-0000-0000000f7c02', '00000000-0000-0000-0000-0000000f7a01', 'voucher', 'Ten', 'TEN10', 10, food.manila_today(), food.manila_today());
insert into food.promotion_items (promotion_id, item_id) values
  ('00000000-0000-0000-0000-0000000f7c01', '00000000-0000-0000-0000-0000000f7b01'),
  ('00000000-0000-0000-0000-0000000f7c02', '00000000-0000-0000-0000-0000000f7b01');
insert into food.voucher_claims (promotion_id, user_id) values
  ('00000000-0000-0000-0000-0000000f7c02', '00000000-0000-0000-0000-0000000f7001');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000f7001","role":"authenticated"}';
create temp table p as select food.price_cart('00000000-0000-0000-0000-0000000f7a01',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000f7b01","qty":1}]', '00000000-0000-0000-0000-0000000f7c02') j;
select is((select j ->> 'voucher_refused' from p), 'voucher_not_better', 'same percent as the store discount: says so');
select matches((select j ->> 'voucher_message' from p), 'already the same or bigger', 'in plain words');
select is((select (j ->> 'items_total_centavos')::int from p), 9000, 'the store discount still counts');
select is(food.price_cart('00000000-0000-0000-0000-0000000f7a01',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000f7b02","qty":1}]', '00000000-0000-0000-0000-0000000f7c02') ->> 'voucher_refused',
  'voucher_no_items', 'an item it does not cover keeps its own reason');
reset role;
delete from food.promotion_items where promotion_id = '00000000-0000-0000-0000-0000000f7c01';
set local role authenticated;
select is((food.price_cart('00000000-0000-0000-0000-0000000f7a01',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000f7b01","qty":1}]', '00000000-0000-0000-0000-0000000f7c02') ->> 'voucher_applied')::boolean,
  true, 'without a store discount the claimed voucher is used');
reset role;

-- Names for the store.
select is(food.short_name('Ana Maria Reyes'), 'Ana R.', 'first name and first letter of the last name');
select is(food.short_name(' Ana '), 'Ana', 'one name stays');
select is(food.short_name(null), null, 'no name');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000f7d01', '00000000-0000-0000-0000-0000000f7001', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'food'), '');
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos,
  delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000f7e01', 'food', 'delivered', '00000000-0000-0000-0000-0000000f7001',
  '00000000-0000-0000-0000-0000000f7a01', '00000000-0000-0000-0000-0000000f7d01', 10000, 4900, 3900, 14900,
  'QA Grill', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)');
set local session_replication_role = origin;
create function pg_temp.names() returns text language sql as $$
  select string_agg(customer_name, ',') from food.store_customer_names('00000000-0000-0000-0000-0000000f7a01',
    now() - interval '1 day', now() + interval '1 day') $$;
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000f7002","role":"authenticated"}';
select is(pg_temp.names(), 'Ana R.', 'the owner sees who ordered');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000f7003","role":"authenticated"}';
select is(pg_temp.names(), null, 'another merchant sees nothing');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000f7001","role":"authenticated"}';
select is(pg_temp.names(), null, 'a customer sees nothing');
select * from finish();
rollback;
