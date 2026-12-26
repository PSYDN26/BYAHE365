-- pgTAP: B365-034 route confirmation before pick-up; off-route warning.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(12);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000fb01', '639175900001', '{}'),                            -- customer
  ('00000000-0000-0000-0000-00000000fb02', '639175900002', '{"signup_as":"delivery_rider"}'), -- rider
  ('00000000-0000-0000-0000-00000000fb03', '639175900003', '{}');                            -- stranger
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-00000000fb02';
-- Route: a straight road from (121.18, 13.41) to (121.19, 13.42).
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000fbaa1', '00000000-0000-0000-0000-00000000fb01', 'express',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 1560, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'express'),
  extensions.st_asencodedpolyline(extensions.st_geomfromtext('LINESTRING(121.18 13.41, 121.19 13.42)', 4326), 6));
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
  cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, parcel_size, payer, recipient_phone, rider_id)
values ('00000000-0000-0000-0000-0000000fbb01', 'express', 'accepted', '00000000-0000-0000-0000-00000000fb01',
  '00000000-0000-0000-0000-0000000fbaa1', 4900, 3900, 4900, 'Office', 'SRID=4326;POINT(121.18 13.41)',
  'Home', 'SRID=4326;POINT(121.19 13.42)', 'small', 'sender', '+639175900009', '00000000-0000-0000-0000-00000000fb02');
set local session_replication_role = origin;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fb01","role":"authenticated"}';
select ok((select polyline6 from food.order_route('00000000-0000-0000-0000-0000000fbb01')) <> '',
  'the customer can see the route');
select throws_ok($$select food.rider_confirm_route('00000000-0000-0000-0000-0000000fbb01')$$, '42501', 'not_your_job',
  'only the rider confirms the route');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fb03","role":"authenticated"}';
select throws_ok($$select * from food.order_route('00000000-0000-0000-0000-0000000fbb01')$$, '42501', 'not_allowed',
  'strangers cannot see the route');
reset role;

select is(food.order_move('00000000-0000-0000-0000-00000000fb02', gen_random_uuid(),
  '00000000-0000-0000-0000-0000000fbb01', 'accepted', 'picked_up') -> 'body' ->> 'code', 'route_not_confirmed',
  'pick-up waits for the route confirmation');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fb02","role":"authenticated"}';
select ok(food.rider_confirm_route('00000000-0000-0000-0000-0000000fbb01') is not null, 'the rider confirms the route');
select is(food.rider_route_check('00000000-0000-0000-0000-0000000fbb01') ->> 'off', null,
  'no warning before pick-up');
reset role;
select is((food.order_move('00000000-0000-0000-0000-00000000fb02', gen_random_uuid(),
  '00000000-0000-0000-0000-0000000fbb01', 'accepted', 'picked_up') ->> 'http_status')::int, 200, 'then pick-up works');

-- On the road (the line's middle).
insert into food.rider_locations (order_id, rider_id, position, accuracy_m)
values ('00000000-0000-0000-0000-0000000fbb01', '00000000-0000-0000-0000-00000000fb02',
  'SRID=4326;POINT(121.185 13.415)', 10);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fb02","role":"authenticated"}';
select is(food.rider_route_check('00000000-0000-0000-0000-0000000fbb01') ->> 'off', 'false', 'on the route: no warning');
reset role;
-- About 1 km off the road.
update food.rider_locations set position = 'SRID=4326;POINT(121.192 13.408)', updated_at = now()
where order_id = '00000000-0000-0000-0000-0000000fbb01';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fb02","role":"authenticated"}';
select ok((food.rider_route_check('00000000-0000-0000-0000-0000000fbb01') ->> 'meters')::int > 300,
  'off the route: the distance is reported');
reset role;
select ok((select off_route_since is not null from food.orders where id = '00000000-0000-0000-0000-0000000fbb01'),
  'leaving the route is recorded');
select is((select array[delivery_fee_centavos, rider_pay_centavos, cash_due_centavos] from food.orders
  where id = '00000000-0000-0000-0000-0000000fbb01'), array[4900, 3900, 4900], 'the fee and pay never change');
update food.rider_locations set position = 'SRID=4326;POINT(121.188 13.418)', updated_at = now()
where order_id = '00000000-0000-0000-0000-0000000fbb01';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fb02","role":"authenticated"}';
select is(food.rider_route_check('00000000-0000-0000-0000-0000000fbb01') ->> 'off', 'false',
  'back on the route clears the warning');

select * from finish();
rollback;
