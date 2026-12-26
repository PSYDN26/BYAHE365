-- pgTAP: B365-033 in-app calls.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(14);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000fd01', '639176100001', '{}'),                            -- customer
  ('00000000-0000-0000-0000-00000000fd02', '639176100002', '{"signup_as":"delivery_rider"}'), -- rider
  ('00000000-0000-0000-0000-00000000fd03', '639176100003', '{"signup_as":"merchant"}'),       -- store owner
  ('00000000-0000-0000-0000-00000000fd04', '639176100004', '{}');                            -- stranger
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000fda01', '00000000-0000-0000-0000-00000000fd03', 'live', 'Call Grill',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000fdb01', '00000000-0000-0000-0000-00000000fd01', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'food'), '');
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos,
  delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, rider_id)
values ('00000000-0000-0000-0000-0000000fdc01', 'food', 'preparing', '00000000-0000-0000-0000-00000000fd01',
  '00000000-0000-0000-0000-0000000fda01', '00000000-0000-0000-0000-0000000fdb01', 20000, 4900, 3900, 24900,
  'Call Grill', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)',
  '00000000-0000-0000-0000-00000000fd02');
set local session_replication_role = origin;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd04","role":"authenticated"}';
select throws_ok($$select food.start_call('00000000-0000-0000-0000-0000000fdc01', 'rider')$$, '42501', 'not_allowed',
  'a stranger cannot call about the order');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd01","role":"authenticated"}';
select throws_ok($$select food.start_call('00000000-0000-0000-0000-0000000fdc01', 'customer')$$, '22023', 'no_one_to_call',
  'you cannot call yourself');
create temp table c1 as select food.start_call('00000000-0000-0000-0000-0000000fdc01', 'rider') as id;
select ok((select id from c1) is not null, 'the customer calls the rider');
select throws_ok($$select food.start_call('00000000-0000-0000-0000-0000000fdc01', 'store')$$, '22023', 'line_busy',
  'one live call per order');
select ok(food.send_call_signal((select id from c1), 'offer', '{"sdp":"v=0"}') > 0, 'the caller sends the offer');
select throws_ok($$select food.answer_call((select id from c1))$$, '22023', 'call_over', 'the caller cannot answer');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd02","role":"authenticated"}';
select is((select count(*)::int from food.call_signals), 1, 'the rider reads the offer');
select lives_ok($$select food.answer_call((select id from c1))$$, 'the rider answers');
select is((select status from food.calls where id = (select id from c1)), 'active', 'the call is active');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd03","role":"authenticated"}';
select is((select count(*)::int from food.call_signals), 0, 'the store cannot read their signals');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd02","role":"authenticated"}';
select is(food.end_call((select id from c1)), 'ended', 'hanging up ends the call');

-- The store calls the customer; the customer declines.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd03","role":"authenticated"}';
create temp table c2 as select food.start_call('00000000-0000-0000-0000-0000000fdc01', 'customer') as id;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd01","role":"authenticated"}';
select is(food.end_call((select id from c2)), 'declined', 'the customer declines');
reset role;
select ok(exists (select 1 from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000fd02'
  and data ->> 'type' = 'call'), 'the callee gets an incoming call alert');
update food.orders set status = 'delivered' where id = '00000000-0000-0000-0000-0000000fdc01';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fd01","role":"authenticated"}';
select throws_ok($$select food.start_call('00000000-0000-0000-0000-0000000fdc01', 'rider')$$, '22023', 'order_not_active',
  'no calls after the order ends');

select * from finish();
rollback;
