-- pgTAP: the QA merchant and rider (B365-091). Numbers here are made up.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(23);

insert into auth.users (id, phone, phone_confirmed_at, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000de01', '639176880001', now(), '{}'),   -- super admin
  ('00000000-0000-0000-0000-00000000de02', '639176880002', now(), '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-00000000de03', '639176880003', now(), '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-00000000de04', '639176880004', now(), '{}');   -- customer
delete from core.account_roles where user_id = '00000000-0000-0000-0000-00000000de01';
update core.profiles set role = 'super_admin' where id = '00000000-0000-0000-0000-00000000de01';
create function pg_temp.go(a text, m text, r text) returns jsonb language sql as $$
  select core.setup_test_accounts(('00000000-0000-0000-0000-00000000' || a)::uuid,
    ('00000000-0000-0000-0000-00000000' || m)::uuid, ('00000000-0000-0000-0000-00000000' || r)::uuid) $$;

delete from vault.secrets where name in ('project_url', 'qa_accounts');
select throws_ok($$ select pg_temp.go('de01', 'de02', 'de03') $$, '42501', 'not_staging', 'refused outside staging');
select throws_ok($$ select core.qa_accounts_save('{}') $$, '42501', 'not_staging', 'nothing is saved outside staging');
select vault.create_secret('https://jpvzoqzzxdulxlvomofe.supabase.co', 'project_url');
select throws_ok($$ select pg_temp.go('de04', 'de02', 'de03') $$, '42501', 'not_allowed', 'a customer cannot');
select throws_ok($$ select pg_temp.go('de01', 'de02', 'de02') $$, '22023', 'same_number', 'two different people are needed');
select throws_ok($$ select pg_temp.go('de01', 'de01', 'de03') $$, '42501', 'staff_account', 'a staff login is never turned into a merchant');
select ok(not has_function_privilege('authenticated', 'core.setup_test_accounts(uuid, uuid, uuid)', 'execute')
  and not has_function_privilege('service_role', 'core.qa_accounts_saved()', 'execute'), 'no app role can call these');

create temp table r1 as select pg_temp.go('de01', 'de02', 'de03') as j;
select is((select j->>'open' from r1), 'true', 'the store is open now');
select is((select (j->>'items')::int from r1), 6, 'the store has items');
select ok(core.has_role('00000000-0000-0000-0000-00000000de02', 'merchant'), 'merchant is active');
select ok(core.has_role('00000000-0000-0000-0000-00000000de03', 'delivery_rider'), 'rider is active');
select ok(core.kyc_approved_for('00000000-0000-0000-0000-00000000de02', 'merchant'), 'merchant papers are approved');
select ok(core.kyc_approved_for('00000000-0000-0000-0000-00000000de03', 'delivery_rider'), 'rider papers are approved');
select is_empty($$ select 1 from kyc_private.ready_roles('00000000-0000-0000-0000-00000000de03') $$, 'nothing waits for staff');
select is(core.service_status('food', 13.4115, 121.1803)->>'code', 'no_riders', 'inside the area; the rider goes online in the app');

-- The merchant's number also orders in the Customer app, from the own store (D41).
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000de02","role":"authenticated"}', true);
select is(core.add_my_role('customer')::text, 'active', 'the merchant adds the customer role at once');
select ok(core.kyc_approved_for('00000000-0000-0000-0000-00000000de02', 'customer'), 'and is approved for cash orders');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000de03","role":"authenticated"}', true);
select food.rider_heartbeat(13.4115, 121.1803);
select set_config('request.jwt.claims', '', true);
insert into core.fee_quotes (id, user_id, service, parcel_size, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6, h3_r9_cells, expires_at)
select '00000000-0000-0000-0000-00000000de99', s.owner_id, 'food', 'small', s.location, s.location, 1000, 200, 4900,
  3900, 1, '', '{}', now() + interval '10 minutes'
from food.stores s where s.owner_id = '00000000-0000-0000-0000-00000000de02';
insert into core.addresses (id, user_id, barangay_code, street, location)
select '00000000-0000-0000-0000-00000000de98', s.owner_id, s.barangay_code, 'Rizal St. 1', s.location from food.stores s where s.owner_id = '00000000-0000-0000-0000-00000000de02';
create temp table o1 as select food.place_order('00000000-0000-0000-0000-00000000de02', gen_random_uuid(), repeat('a', 64),
  jsonb_build_object('store_id', s.id, 'quote_id', '00000000-0000-0000-0000-00000000de99', 'address_id', '00000000-0000-0000-0000-00000000de98',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', (select id from food.menu_items i where i.store_id = s.id limit 1), 'qty', 1)))) as j
  from food.stores s where s.owner_id = '00000000-0000-0000-0000-00000000de02';
select is((select j->>'http_status' from o1), '201', 'the merchant orders from the own store');

-- Again, after a test closed the store.
update food.stores set status = 'paused', accepting_orders = false where owner_id = '00000000-0000-0000-0000-00000000de02';
select is(pg_temp.go('de01', 'de02', 'de03')->>'open', 'true', 'a second press opens the store again');
select is((select count(*)::int from food.stores where owner_id = '00000000-0000-0000-0000-00000000de02'), 1, 'still one store');
select is((select count(*)::int from core.kyc_documents where user_id in
  ('00000000-0000-0000-0000-00000000de02', '00000000-0000-0000-0000-00000000de03')), 10, 'papers are not added twice');

select core.qa_accounts_save('{"merchant":"a"}');
select core.qa_accounts_save('{"merchant":"b"}');
select is(core.qa_accounts_saved()->>'merchant', 'b', 'the last numbers are kept');
select is((select count(*)::int from vault.secrets where name = 'qa_accounts'), 1, 'saved once');
select lives_ok($$ select core.wipe_test_data('00000000-0000-0000-0000-00000000de01', 'WIPE STAGING') $$, 'the wipe removes them again');

select * from finish();
rollback;
