-- pgTAP: B365-036 store ratings.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(10);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000fc01', '639176000001', '{}'),                     -- customer
  ('00000000-0000-0000-0000-00000000fc02', '639176000002', '{"signup_as":"merchant"}'), -- owner
  ('00000000-0000-0000-0000-00000000fc03', '639176000003', '{}');                     -- other customer
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000fca01', '00000000-0000-0000-0000-00000000fc02', 'live', 'Rating Grill',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
select ('00000000-0000-0000-0000-0000000fcb0' || n)::uuid, '00000000-0000-0000-0000-00000000fc01', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'food'), ''
from generate_series(1, 3) n;
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos,
  delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
select ('00000000-0000-0000-0000-0000000fcc0' || n)::uuid, 'food', s::food.order_status,
  '00000000-0000-0000-0000-00000000fc01', '00000000-0000-0000-0000-0000000fca01',
  ('00000000-0000-0000-0000-0000000fcb0' || n)::uuid, 20000, 4900, 3900, 24900,
  'Rating Grill', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)'
from (values (1, 'delivered'), (2, 'delivered'), (3, 'preparing')) v(n, s);
insert into food.order_events (order_id, from_status, to_status, actor, at) values
  ('00000000-0000-0000-0000-0000000fcc01', 'picked_up', 'delivered', 'rider', now() - interval '1 day'),
  ('00000000-0000-0000-0000-0000000fcc02', 'picked_up', 'delivered', 'rider', now() - interval '9 days');
set local session_replication_role = origin;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fc03","role":"authenticated"}';
select throws_ok($$select food.rate_order('00000000-0000-0000-0000-0000000fcc01', 5)$$, '42501', 'not_allowed',
  'only the customer of the order can rate it');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fc01","role":"authenticated"}';
select throws_ok($$select food.rate_order('00000000-0000-0000-0000-0000000fcc03', 5)$$, '22023', 'cannot_rate',
  'an order still in progress cannot be rated');
select throws_ok($$select food.rate_order('00000000-0000-0000-0000-0000000fcc01', 6)$$, '22023', 'bad_stars',
  'stars are 1 to 5');
select throws_ok($$select food.rate_order('00000000-0000-0000-0000-0000000fcc02', 4)$$, '22023', 'too_late',
  'after 7 days it is too late');
select is((food.rate_order('00000000-0000-0000-0000-0000000fcc01', 4, 'Hot and fast') ->> 'rating_count')::int, 1,
  'the customer rates a delivered order');
select throws_ok($$select food.rate_order('00000000-0000-0000-0000-0000000fcc01', 1)$$, '23505', 'already_rated',
  'only once per order');
select is((select stars from food.store_ratings where order_id = '00000000-0000-0000-0000-0000000fcc01')::int, 4,
  'the customer can read their own rating');
reset role;
select is((select rating_avg from food.stores where id = '00000000-0000-0000-0000-0000000fca01'), 4.0::numeric(2,1),
  'the store shows its average');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fc02","role":"authenticated"}';
select is((select note from food.store_ratings where order_id = '00000000-0000-0000-0000-0000000fcc01'), 'Hot and fast',
  'the store owner reads the note');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fc03","role":"authenticated"}';
select is((select count(*)::int from food.store_ratings), 0, 'other customers cannot read notes');

select * from finish();
rollback;
