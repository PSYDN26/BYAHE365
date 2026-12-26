-- pgTAP: merchant store setup, media path rule, deposit timeout.
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(8);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', '639172220001', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000000b2', '639172220002', '{}');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select throws_ok($$select food.create_my_store('Tindahan', 'pasalubong', '1705205001', 'Rizal St.', 13.41, 121.18)$$,
  '42501', 'not_merchant', 'customers cannot open a store');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}';
create temp table s1 as select food.create_my_store('Pasalubong Center', 'pasalubong', '1705205001', 'Rizal St.', 13.41, 121.18) as id;
select is((select status::text from food.stores where id = (select id from s1)), 'pending_review', 'new store waits for review');
select throws_ok($$select food.create_my_store('Second', 'restaurant', '1705205001', 'Rizal St.', 13.41, 121.18)$$,
  '23505', null, 'one store per merchant');
select throws_ok($$select food.create_my_store('Far', 'restaurant', '1705205001', 'Rizal St.', 40, 121.18)$$,
  '22023', 'bad_location', 'location must be in the Philippines');
-- Pending merchant does not own the store for edits yet.
select is(food.owns_media_path((select id from s1)::text || '/logo.webp'), false, 'pending merchant cannot upload yet');
reset role;
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-0000000000b1';
set local role authenticated;
select is(food.owns_media_path((select id from s1)::text || '/logo.webp'), true, 'active owner can upload');
select is(food.owns_media_path('not-a-uuid/logo.webp'), false, 'bad path refused');
reset role;

-- Deposit timeout: a 31-minute-old awaiting_deposit order is cancelled.
update food.stores set status = 'live' where id = (select id from s1);
insert into core.fee_quotes (id, user_id, service, parcel_size, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
select '00000000-0000-0000-0000-00000000e001', '00000000-0000-0000-0000-0000000000b2', 'food', 'small',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '';
insert into food.orders (service, status, customer_id, store_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
  cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, placed_at)
values ('pasalubong', 'awaiting_deposit', '00000000-0000-0000-0000-0000000000b2', (select id from s1),
  '00000000-0000-0000-0000-00000000e001', 4900, 3920, 4900, 'a', 'SRID=4326;POINT(121.18 13.41)', 'b',
  'SRID=4326;POINT(121.19 13.42)', now() - interval '31 minutes');
select is(food.expire_deposits(), 1, 'old deposit order cancelled');

select * from finish();
rollback;
