-- pgTAP: B365-028 fare changes make a new version, are audited, keep old fees.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(20);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f601', '639175580001', '{}'),  -- manager (2)
  ('00000000-0000-0000-0000-00000000f602', '639175580002', '{}'),  -- executive (3)
  ('00000000-0000-0000-0000-00000000f603', '639175580003', '{}');  -- customer
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-00000000f601';
update core.profiles set role = 'admin_executive' where id = '00000000-0000-0000-0000-00000000f602';
delete from core.account_roles where user_id in ('00000000-0000-0000-0000-00000000f601', '00000000-0000-0000-0000-00000000f602');
create temp table before as select * from core.compute_fee('food', 5000, 'small');
create temp table fares0 as select version from core.fare_configs where service = 'food';
grant select on before, fares0 to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f601","role":"authenticated"}';
select throws_ok($$select core.admin_set_fare('food', 5900, 2000, 1500, null, 30000, 'Fuel price up')$$,
  '42501', 'not_allowed', 'a manager cannot change fares');
select ok((select count(*) from core.fare_configs where service = 'food') >= 1, 'a manager can read fare versions');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f602","role":"authenticated"}';
select throws_ok($$select core.admin_set_fare('food', 5900, 2000, 1500, null, 30000, '')$$,
  '22023', 'reason_required', 'a reason is required');
select throws_ok($$select core.admin_set_fare('food', 590000, 2000, 1500, null, 30000, 'Typo test')$$,
  '22023', 'fare_out_of_range', 'a typo-sized fee is refused');
select throws_ok($$select core.admin_set_fare('express', 5900, 2000, 1500, '{"huge":100}', 30000, 'Bad size')$$,
  '22023', 'fare_out_of_range', 'unknown parcel size refused');
select is(core.admin_set_fare('food', 5900, 2000, 1500, '{"small":0}', 30000, 'Fuel price up'),
  (select max(version) + 1 from fares0), 'executive makes a new version');
select is((select count(*)::int from core.fare_configs where service = 'food' and is_active), 1, 'one active version only');
select ok((select fee_centavos from core.compute_fee('food', 5000, 'small')) > (select fee_centavos from before),
  'new quotes use the new fare');

-- B365-097: two fixed fees, the whole delivery fee for the rider.
select is((select array_agg(distinct array[rider_share_bp]) from core.fare_configs where is_active), array[array[10000]],
  'every active fare gives the rider everything');
select is((select array[base_fee_centavos, base_distance_m, per_km_centavos, max_distance_m] from core.fare_configs
  where service = 'express' and is_active), array[4900, 2000, 1200, 30000], 'the change kept the prices');
select throws_ok($$select core.admin_set_delivery_fees(500, 700, '')$$, '22023', 'reason_required', 'fees need a reason');
select throws_ok($$select core.admin_set_delivery_fees(-1, 700, 'New fees')$$, '22023', 'fare_out_of_range', 'no fee below zero');
select throws_ok($$select core.admin_set_delivery_fees(null, 700, 'New fees')$$, '22023', 'fare_out_of_range', 'no empty fee');
select lives_ok($$select core.admin_set_delivery_fees(500, 700, 'New fees')$$, 'an executive changes the fees');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f601","role":"authenticated"}';
select throws_ok($$select core.admin_set_delivery_fees(500, 900, 'New fees')$$, '42501', 'not_allowed', 'a manager cannot');
reset role;
create temp table q as select * from core.create_fee_quote('00000000-0000-0000-0000-00000000f603', 'express', 'medium',
  13.4115, 121.1803, 13.4000, 121.1900, 5000, 600, '', '{}');
select is((select array[fee_centavos, rider_pay_centavos, booking_fee_centavos, convenience_fee_centavos] from q),
  array[10500, 10500, 500, 700], 'the quote: 85 + 20 for the parcel, all for the rider, plus the two fees');
select core.admin_set_delivery_fees(0, 0, 'Free week') from (select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-00000000f602","role":"authenticated"}', true)) x;
select is((select booking_fee_centavos + convenience_fee_centavos from core.fee_quotes where id = (select id from q)), 1200,
  'a quote already made keeps its fees');
select is((select detail -> 'before' ->> 'convenience_centavos' from core.audit_log where action = 'fare.fixed_fees' order by id desc limit 1),
  '700', 'the audit log keeps the old fees');
set local role authenticated;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f603","role":"authenticated"}';
select is((select count(*)::int from core.fare_configs where service = 'food'), 1, 'customers see only the active fare');
reset role;
select is((select detail -> 'before' ->> 'base_fee_centavos' from core.audit_log where action = 'fare.set' order by id desc limit 1),
  '4900', 'audit keeps the old and new values');

select * from finish();
rollback;
