-- pgTAP: B365-054 alerts go to the right app; B365-055 online is remembered.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(15);

-- a1 is a customer AND a rider with one number; a2 is another rider; a3 the store.
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000a5a1', '639176540001', '{}'),
  ('00000000-0000-0000-0000-00000000a5a2', '639176540002', '{}'),
  ('00000000-0000-0000-0000-00000000a5a3', '639176540003', '{"signup_as":"merchant"}');
insert into core.account_roles (user_id, role, status) values
  ('00000000-0000-0000-0000-00000000a5a1', 'delivery_rider', 'active'),
  ('00000000-0000-0000-0000-00000000a5a2', 'delivery_rider', 'active')
on conflict (user_id, role) do update set status = 'active';
insert into core.device_tokens (token, user_id, platform, app) values
  ('token-a1-customer-000000', '00000000-0000-0000-0000-00000000a5a1', 'android', 'customer'),
  ('token-a1-partner-0000000', '00000000-0000-0000-0000-00000000a5a1', 'android', 'partner'),
  ('token-a2-customer-000000', '00000000-0000-0000-0000-00000000a5a2', 'android', 'customer'),
  ('token-a2-partner-0000000', '00000000-0000-0000-0000-00000000a5a2', 'android', 'partner');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000a5b01', '00000000-0000-0000-0000-00000000a5a3', 'live', 'Two Hats Grill',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000a5c01', '00000000-0000-0000-0000-00000000a5a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'food'), '');
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos,
  delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000a5d01', 'food', 'accepted', '00000000-0000-0000-0000-00000000a5a1',
  '00000000-0000-0000-0000-0000000a5b01', '00000000-0000-0000-0000-0000000a5c01', 20000, 4900, 3900, 24900,
  'Two Hats Grill', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)');
set local session_replication_role = origin;

-- The store accepts: the customer hears about the order, the other rider about a job.
insert into food.order_events (order_id, from_status, to_status, actor) values
  ('00000000-0000-0000-0000-0000000a5d01', 'placed', 'accepted', 'merchant');

select is((select data ->> 'to_app' from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000a5a1'),
  'customer', 'an order alert to the customer is for the Customer app');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000a5a1'
  and title = 'New job'), 0, 'no job alert for your own order');
select is((select data ->> 'to_app' from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000a5a2'),
  'partner', 'a job alert is for the Rider app');
select is((select data ->> 'job' from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000a5a2'),
  'new', 'a free job is marked as new');

-- A chat message to the rider who has the job.
update food.orders set rider_id = '00000000-0000-0000-0000-00000000a5a2' where id = '00000000-0000-0000-0000-0000000a5d01';
insert into core.notification_outbox (user_id, title, body, data) values
  ('00000000-0000-0000-0000-00000000a5a2', 'Chat', 'Hi', '{"type":"chat","order_id":"00000000-0000-0000-0000-0000000a5d01"}'),
  ('00000000-0000-0000-0000-00000000a5a3', 'Store', 'Hi', '{"type":"order","order_id":"00000000-0000-0000-0000-0000000a5d01"}'),
  ('00000000-0000-0000-0000-00000000a5a1', 'News', 'Hi', '{}');
select is((select data - 'order_id' from core.notification_outbox where title = 'Chat'
  and user_id = '00000000-0000-0000-0000-00000000a5a2'),
  '{"type":"chat","to_app":"partner"}'::jsonb, 'the rider of the order gets chat in the Rider app, not as a new job');
select ok(not (select data ? 'to_app' from core.notification_outbox where title = 'Store'
  and user_id = '00000000-0000-0000-0000-00000000a5a3'), 'store alerts go to every app of the owner');

create temp table sent as select * from core.claim_notifications(500);
select is((select tokens from sent where user_id = '00000000-0000-0000-0000-00000000a5a1' and title <> 'News'),
  array['token-a1-customer-000000'], 'only the Customer app phone token is used');
select is((select tokens from sent where user_id = '00000000-0000-0000-0000-00000000a5a2' and title = 'New job'),
  array['token-a2-partner-0000000'], 'only the Rider app phone token is used');
select is((select cardinality(tokens) from sent where title = 'News' and user_id = '00000000-0000-0000-0000-00000000a5a1'),
  2, 'an alert for no app goes to all');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000a5a1","role":"authenticated"}';
select is(core.unread_notifications('partner'), 1, 'the Rider app badge leaves out customer alerts');
select is(core.unread_notifications(), 2, 'older apps still count everything');
select is(core.mark_notifications_read(p_app => 'partner'), 1, 'the Rider app marks only its own alerts as read');

-- Online is remembered while the app is closed, until switched off.
select food.rider_heartbeat(13.41, 121.18);
reset role;
update food.rider_presence set seen_at = now() - interval '2 hours' where rider_id = '00000000-0000-0000-0000-00000000a5a1';
set local role authenticated;
select is(food.rider_is_online(), true, 'app closed for 2 hours: still switched on');
select is((select count(*)::int from food.rider_pool()), 0, 'but no jobs until a fresh location');
select food.rider_go_offline();
select is(food.rider_is_online(), false, 'switched off stays off');

select * from finish();
rollback;
