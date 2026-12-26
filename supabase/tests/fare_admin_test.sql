-- pgTAP: B365-028 fare changes make a new version, are audited, keep old fees.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(10);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f601', '639175580001', '{}'),  -- manager (2)
  ('00000000-0000-0000-0000-00000000f602', '639175580002', '{}'),  -- executive (3)
  ('00000000-0000-0000-0000-00000000f603', '639175580003', '{}');  -- customer
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-00000000f601';
update core.profiles set role = 'admin_executive' where id = '00000000-0000-0000-0000-00000000f602';
delete from core.account_roles where user_id in ('00000000-0000-0000-0000-00000000f601', '00000000-0000-0000-0000-00000000f602');
create temp table before as select * from core.compute_fee('food', 5000, 'small');
grant select on before to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f601","role":"authenticated"}';
select throws_ok($$select core.admin_set_fare('food', 5900, 2000, 1500, null, 8000, 30000, 'Fuel price up')$$,
  '42501', 'not_allowed', 'a manager cannot change fares');
select ok((select count(*) from core.fare_configs where service = 'food') >= 1, 'a manager can read fare versions');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f602","role":"authenticated"}';
select throws_ok($$select core.admin_set_fare('food', 5900, 2000, 1500, null, 8000, 30000, '')$$,
  '22023', 'reason_required', 'a reason is required');
select throws_ok($$select core.admin_set_fare('food', 590000, 2000, 1500, null, 8000, 30000, 'Typo test')$$,
  '22023', 'fare_out_of_range', 'a typo-sized fee is refused');
select throws_ok($$select core.admin_set_fare('express', 5900, 2000, 1500, '{"huge":100}', 8000, 30000, 'Bad size')$$,
  '22023', 'fare_out_of_range', 'unknown parcel size refused');
select is(core.admin_set_fare('food', 5900, 2000, 1500, '{"small":0}', 8000, 30000, 'Fuel price up'),
  2, 'executive makes version 2');
select is((select count(*)::int from core.fare_configs where service = 'food' and is_active), 1, 'one active version only');
select ok((select fee_centavos from core.compute_fee('food', 5000, 'small')) > (select fee_centavos from before),
  'new quotes use the new fare');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f603","role":"authenticated"}';
select is((select count(*)::int from core.fare_configs where service = 'food'), 1, 'customers see only the active fare');
reset role;
select is((select detail -> 'before' ->> 'base_fee_centavos' from core.audit_log where action = 'fare.set' order by id desc limit 1),
  '4900', 'audit keeps the old and new values');

select * from finish();
rollback;
