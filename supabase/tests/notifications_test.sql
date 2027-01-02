-- pgTAP: notification outbox rows for order and chat events; device tokens.
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(7);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', '639174440001', '{}'),
  ('00000000-0000-0000-0000-0000000000e2', '639174440002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000000e3', '639174440003', '{"signup_as":"delivery_rider"}');
update core.account_roles set status = 'active' where user_id in (
  '00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000e3');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-00000000c0e1', '00000000-0000-0000-0000-0000000000e2', 'live', 'Store E',
  '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-00000000e0e1', '00000000-0000-0000-0000-0000000000e1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '');
insert into food.orders (id, service, status, customer_id, store_id, quote_id, delivery_fee_centavos,
  rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000000f2', 'food', 'placed', '00000000-0000-0000-0000-0000000000e1',
  '00000000-0000-0000-0000-00000000c0e1', '00000000-0000-0000-0000-00000000e0e1', 4900, 3920, 4900,
  'Store E, Rizal St.', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)');

insert into food.order_events (order_id, to_status, actor_id, actor)
values ('00000000-0000-0000-0000-0000000000f2', 'placed', '00000000-0000-0000-0000-0000000000e1', 'customer');
select is((select channel from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000e2'), 'alert',
  'merchant gets a loud new-order alert');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000e1'), 0,
  'customer is not told about their own action');

update food.orders set status = 'accepted' where id = '00000000-0000-0000-0000-0000000000f2';
insert into food.order_events (order_id, from_status, to_status, actor_id, actor)
values ('00000000-0000-0000-0000-0000000000f2', 'placed', 'accepted', '00000000-0000-0000-0000-0000000000e2', 'merchant');
select is((select body from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000e1'),
  'Step 2 of 6: Your order was accepted.', 'customer told about accept, with the step');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000e3'), 1,
  'free rider told about the new job');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}';
create temp table _m as select food.send_message('00000000-0000-0000-0000-0000000000f2', 'Pakidagdag po ng sauce');
create temp table _d as select 1 as ok from core.register_device('fcm-token-aaaaaaaaaaaaaaaaaaaa', 'android', 'customer');
reset role;
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000e2'
  and title like 'Message from the customer%'), 1, 'merchant told about the chat message');
select is((select array_length(tokens, 1) from core.claim_notifications(500) where user_id = '00000000-0000-0000-0000-0000000000e1' limit 1), 1,
  'claim returns the device tokens');
select is((select count(*)::int from core.claim_notifications(500)), 0, 'claimed rows are locked (no double send)');

select * from finish();
rollback;
