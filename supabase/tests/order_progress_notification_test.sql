-- pgTAP: B365-049 one replaceable progress notification per order.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(9);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000fd01', '639176100001', '{}'),
  ('00000000-0000-0000-0000-00000000fd02', '639176100002', '{"signup_as":"merchant"}');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000fda01', '00000000-0000-0000-0000-00000000fd02', 'live', 'Progress Grill',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
select ('00000000-0000-0000-0000-0000000fdb0' || n)::uuid, '00000000-0000-0000-0000-00000000fd01', s::core.service_kind,
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service::text = s), ''
from (values (1, 'food'), (2, 'express')) v(n, s);
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos,
  delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000fdc01', 'food', 'preparing', '00000000-0000-0000-0000-00000000fd01',
  '00000000-0000-0000-0000-0000000fda01', '00000000-0000-0000-0000-0000000fdb01', 20000, 4900, 3900, 24900,
  'Progress Grill', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)');
insert into food.orders (id, service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
  cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, parcel_size, payer, recipient_phone)
values ('00000000-0000-0000-0000-0000000fdc02', 'express', 'picked_up', '00000000-0000-0000-0000-00000000fd01',
  '00000000-0000-0000-0000-0000000fdb02', 4900, 3900, 4900, 'Office', 'SRID=4326;POINT(121.18 13.41)',
  'Home', 'SRID=4326;POINT(121.19 13.42)', 'small', 'sender', '+639175600009');
set local session_replication_role = origin;

-- Store moves the food order on; the rider delivers the parcel.
insert into food.order_events (order_id, from_status, to_status, actor) values
  ('00000000-0000-0000-0000-0000000fdc01', 'accepted', 'preparing', 'merchant');
insert into food.order_events (order_id, from_status, to_status, actor) values
  ('00000000-0000-0000-0000-0000000fdc02', 'picked_up', 'delivered', 'rider');
-- The customer's own cancel does not notify the customer.
insert into food.order_events (order_id, from_status, to_status, actor) values
  ('00000000-0000-0000-0000-0000000fdc01', 'placed', 'cancelled', 'customer');

create temp table n as
select body, data from core.notification_outbox
where user_id = '00000000-0000-0000-0000-00000000fd01' order by id;

select is((select count(*)::int from n), 2, 'one alert per step made by someone else');
select is((select body from n limit 1), 'Step 3 of 6: The store is preparing your order.',
  'food order shows step 3 of 6');
select is((select data ->> 'collapse' from n limit 1), 'order-00000000-0000-0000-0000-0000000fdc01',
  'the collapse key is per order, so the next step replaces it');
select is((select (data ->> 'final')::boolean from n limit 1), false, 'preparing is not final');
select is((select data ->> 'type' from n limit 1), 'order', 'it still opens the order');
select is((select body from n offset 1 limit 1), 'Step 4 of 4: Delivered. Thank you!', 'parcel shows 4 of 4');
select is((select (data ->> 'final')::boolean from n offset 1 limit 1), true, 'delivered is final');
select is((select data ->> 'steps' from n offset 1 limit 1), '4', 'Express has 4 steps');

-- A step with no place in the bar (declined) still notifies, without a step.
insert into food.order_events (order_id, from_status, to_status, actor) values
  ('00000000-0000-0000-0000-0000000fdc01', 'placed', 'declined', 'merchant');
select is((select body from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000fd01'
  order by id desc limit 1), 'The store could not take your order.', 'declined has no step number');

select * from finish();
rollback;
