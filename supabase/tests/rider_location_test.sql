-- pgTAP: rider live location (who can send, who can see, cleanup).
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(18);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000006a1', '639173340001', '{}'),                                 -- customer
  ('00000000-0000-0000-0000-0000000006a2', '639173340002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000006a3', '639173340003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000006a4', '639173340004', '{"signup_as":"delivery_rider"}'),     -- other rider
  ('00000000-0000-0000-0000-0000000006a5', '639173340005', '{}');                                 -- stranger
update core.account_roles set status = 'active' where user_id in (
  '00000000-0000-0000-0000-0000000006a2', '00000000-0000-0000-0000-0000000006a3', '00000000-0000-0000-0000-0000000006a4');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000006c1', '00000000-0000-0000-0000-0000000006a2', 'live', 'Store L',
  '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000006e1', '00000000-0000-0000-0000-0000000006a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '');
insert into food.orders (id, service, status, customer_id, store_id, rider_id, quote_id, items_total_centavos, delivery_fee_centavos,
  rider_pay_centavos, deposit_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000006f1', 'food', 'preparing', '00000000-0000-0000-0000-0000000006a1',
  '00000000-0000-0000-0000-0000000006c1', '00000000-0000-0000-0000-0000000006a3', '00000000-0000-0000-0000-0000000006e1',
  20000, 4900, 3920, 0, 24900, 'a', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)');

set local role authenticated;
-- Other rider and customer cannot send.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a4","role":"authenticated"}';
select throws_ok($$select food.rider_ping('00000000-0000-0000-0000-0000000006f1', 13.41, 121.18)$$,
  '42501', 'not_your_job', 'another rider cannot send');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a1","role":"authenticated"}';
select throws_ok($$select food.rider_ping('00000000-0000-0000-0000-0000000006f1', 13.41, 121.18)$$,
  '42501', 'not_your_job', 'the customer cannot send');
select is((select rider_lat from food.order_tracking('00000000-0000-0000-0000-0000000006f1')), null,
  'no rider point before the first ping');

-- Assigned rider sends.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a3","role":"authenticated"}';
select throws_ok($$select food.rider_ping('00000000-0000-0000-0000-0000000006f1', 51.5, -0.12)$$,
  '22023', 'bad_location', 'a point far outside the Philippines is refused');
select is(food.rider_ping('00000000-0000-0000-0000-0000000006f1', 13.4120, 121.1810, 8, 90), true, 'rider ping saved');
select is(food.rider_ping('00000000-0000-0000-0000-0000000006f1', 13.4130, 121.1820, 8, 90), false, 'a ping under 4 s is ignored');
select throws_ok($$select * from food.rider_locations$$, '42501', null, 'the table is not readable directly');

-- Who can see.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a1","role":"authenticated"}';
select is((select round(rider_lat::numeric, 4) from food.order_tracking('00000000-0000-0000-0000-0000000006f1')), 13.4120,
  'customer sees the rider');
select is((select round(dropoff_lng::numeric, 2) from food.order_tracking('00000000-0000-0000-0000-0000000006f1')), 121.19,
  'customer sees the drop-off pin');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a2","role":"authenticated"}';
select isnt((select rider_lat from food.order_tracking('00000000-0000-0000-0000-0000000006f1')), null, 'store owner sees the rider');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a5","role":"authenticated"}';
select throws_ok($$select * from food.order_tracking('00000000-0000-0000-0000-0000000006f1')$$,
  '42501', 'not_allowed', 'a stranger cannot see it');
set local role anon;
select throws_ok($$select * from food.order_tracking('00000000-0000-0000-0000-0000000006f1')$$,
  '42501', null, 'guests cannot call it');

-- An old position stays on the map until the job ends (B365-117).
reset role;
update food.rider_locations set updated_at = now() - interval '40 minutes';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a1","role":"authenticated"}';
select is((select round(extract(epoch from now() - rider_updated_at) / 60)::int from food.order_tracking('00000000-0000-0000-0000-0000000006f1')
  where rider_lat is not null), 40, 'the last position stays, with its time');

-- The online signal moves the rider when the delivery updates are quiet.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a4","role":"authenticated"}';
select food.rider_heartbeat(13.4300, 121.1900);
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a1","role":"authenticated"}';
select is((select round(rider_lat::numeric, 4) from food.order_tracking('00000000-0000-0000-0000-0000000006f1')), 13.4120,
  'the online signal of another rider changes nothing');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a3","role":"authenticated"}';
select food.rider_heartbeat(13.4200, 121.1850);
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a1","role":"authenticated"}';
select results_eq($$select round(rider_lat::numeric, 4), rider_updated_at = now() from food.order_tracking('00000000-0000-0000-0000-0000000006f1')$$,
  $$values (13.4200, true)$$, 'the online signal of the assigned rider moves the icon');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a3","role":"authenticated"}';
select food.rider_heartbeat(13.4210, 121.1850);
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a1","role":"authenticated"}';
select is((select round(rider_lat::numeric, 4) from food.order_tracking('00000000-0000-0000-0000-0000000006f1')), 13.4200,
  'a fresh delivery update is not replaced');

-- Order ends: the point is gone and the rider can no longer send.
reset role;
update food.orders set status = 'delivered' where id = '00000000-0000-0000-0000-0000000006f1';
select is((select count(*)::int from food.rider_locations), 0, 'point deleted when the order ends');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006a3","role":"authenticated"}';
select throws_ok($$select food.rider_ping('00000000-0000-0000-0000-0000000006f1', 13.41, 121.18)$$,
  '23514', 'job_not_active', 'no pings after delivery');
reset role;

select * from finish();
rollback;
