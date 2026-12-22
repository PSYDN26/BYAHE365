-- pgTAP: D21 automatic featured stores.
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(13);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000007a1', '639173350001', '{}'),                        -- customer
  ('00000000-0000-0000-0000-0000000007a2', '639173350002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000007a3', '639173350003', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000007a4', '639173350004', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000007a5', '639173350005', '{}');                        -- manager
update core.account_roles set status = 'active' where user_id in (
  '00000000-0000-0000-0000-0000000007a2', '00000000-0000-0000-0000-0000000007a3', '00000000-0000-0000-0000-0000000007a4');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000007a5';

-- Only these test stores are live, so other seed data does not interfere.
update food.stores set status = 'paused';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location, rating_avg, rating_count) values
  ('00000000-0000-0000-0000-0000000007c1', '00000000-0000-0000-0000-0000000007a2', 'live', 'Near Grill',
   '1705205001', 'Rizal St. A', 'SRID=4326;POINT(121.181 13.411)', 4.0, 2),
  ('00000000-0000-0000-0000-0000000007c2', '00000000-0000-0000-0000-0000000007a3', 'live', 'Far Famous',
   '1705205001', 'Rizal St. B', 'SRID=4326;POINT(121.30 13.30)', 4.9, 200),
  ('00000000-0000-0000-0000-0000000007c3', '00000000-0000-0000-0000-0000000007a4', 'live', 'Closed Cafe',
   '1705205001', 'Rizal St. C', 'SRID=4326;POINT(121.182 13.412)', 5.0, 100);
-- Open all day, every day, for c1 and c2; c3 has no hours (closed).
insert into food.store_hours (store_id, weekday, opens, closes)
select s, d, '00:00', '23:59'
from unnest(array['00000000-0000-0000-0000-0000000007c1', '00000000-0000-0000-0000-0000000007c2']::uuid[]) s,
     generate_series(0, 6) d;

-- Manual mode (default) with no picks: empty list (the app falls back).
select is((select count(*)::int from food.home_suggestions()), 0, 'manual mode with no picks is empty');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a1","role":"authenticated"}';
select throws_ok($$select core.admin_save_home_settings('auto', 5::smallint, 35::smallint, 20::smallint, 25::smallint, 20::smallint)$$,
  '42501', 'not_allowed', 'customers cannot change settings');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a5","role":"authenticated"}';
select throws_ok($$select core.admin_save_home_settings('auto', 9::smallint, 35::smallint, 20::smallint, 25::smallint, 20::smallint)$$,
  '22023', 'bad_settings', 'count must be 3 to 5');
select throws_ok($$select core.admin_save_home_settings('auto', 5::smallint, 0::smallint, 0::smallint, 0::smallint, 0::smallint)$$,
  '22023', 'bad_settings', 'weights cannot all be zero');
select lives_ok($$select core.admin_save_home_settings('auto', 5::smallint, 35::smallint, 20::smallint, 25::smallint, 20::smallint)$$,
  'manager turns on automatic mode');

-- Guest, no location: reviews decide; closed store skipped.
set local role anon;
select is((select array_agg(store_id::text order by score desc) from food.home_suggestions()),
  array['00000000-0000-0000-0000-0000000007c2', '00000000-0000-0000-0000-0000000007c1'],
  'guest sees open stores by reviews; closed store skipped');

-- Customer near c1 with past orders at c1: c1 goes first, with reasons.
reset role;
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
select ('00000000-0000-0000-0000-0000000007e' || g)::uuid, '00000000-0000-0000-0000-0000000007a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, ''
from generate_series(1, 3) g;
insert into food.orders (service, status, customer_id, store_id, quote_id, items_total_centavos, delivery_fee_centavos,
  rider_pay_centavos, deposit_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
select 'food', 'delivered', '00000000-0000-0000-0000-0000000007a1', '00000000-0000-0000-0000-0000000007c1',
  ('00000000-0000-0000-0000-0000000007e' || g)::uuid, 20000, 4900, 3920, 0, 24900,
  'a', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)'
from generate_series(1, 3) g;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a1","role":"authenticated"}';
select is((select store_id::text from food.home_suggestions('restaurant', 13.41, 121.18) order by score desc limit 1),
  '00000000-0000-0000-0000-0000000007c1', 'past orders and distance lift the near store');
select is((select reasons from food.home_suggestions('restaurant', 13.41, 121.18) where store_id = '00000000-0000-0000-0000-0000000007c1'),
  array['You ordered 3x', 'Near you'], 'reasons explain the pick');
select ok((select bool_and(score between 0 and 1) from food.home_suggestions('restaurant', 13.41, 121.18)), 'scores are 0 to 1');

-- Another customer does not see this customer's orders in the score.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a5","role":"authenticated"}';
select is((select reasons from food.home_suggestions('restaurant', 13.41, 121.18) where store_id = '00000000-0000-0000-0000-0000000007c1'),
  array['Near you'], 'order history is private to each customer');
reset role;
select is((select count(*)::int from core.audit_log where action = 'home.settings'), 1, 'settings change is audited');

-- Staging runs pg-safeupdate on Data API calls: a settings UPDATE needs WHERE.
reset role;
select ok(pg_get_functiondef('core.admin_save_home_settings'::regproc) ~* 'updated_at = now\(\)\s+where id',
  'home settings save has a WHERE (pg-safeupdate)');
select ok(pg_get_functiondef('core.admin_save_dispatch_settings'::regproc) ~* 'updated_at = now\(\)\s+where id',
  'dispatch settings save has a WHERE (pg-safeupdate)');

select * from finish();
rollback;
