-- pgTAP: smart service areas (services and hours per area, store road limit,
-- rider presence and nearby jobs, pause when no rider is online).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(24);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000006c1', '639176661101', '{}'),                               -- customer
  ('00000000-0000-0000-0000-0000000006c2', '639176661102', '{"signup_as":"merchant"}'),         -- merchant
  ('00000000-0000-0000-0000-0000000006c3', '639176661103', '{"signup_as":"delivery_rider"}'),   -- rider near
  ('00000000-0000-0000-0000-0000000006c4', '639176661104', '{"signup_as":"delivery_rider"}'),   -- rider far
  ('00000000-0000-0000-0000-0000000006c5', '639176661105', '{}'),                               -- manager
  ('00000000-0000-0000-0000-0000000006c6', '639176661106', '{}');                               -- csr
update core.account_roles set status = 'active' where user_id in (
  '00000000-0000-0000-0000-0000000006c2', '00000000-0000-0000-0000-0000000006c3', '00000000-0000-0000-0000-0000000006c4');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000006c5';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000006c6';
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000006c1', t, '00000000-0000-0000-0000-0000000006c1/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000006c5', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;

insert into food.stores (id, owner_id, status, name, barangay_code, street, location, delivery_limit_m)
values ('00000000-0000-0000-0000-0000000006d1', '00000000-0000-0000-0000-0000000006c2', 'live',
  'Smart Area Kitchen', '1705205001', 'Rizal St. 9', 'SRID=4326;POINT(121.1803 13.4115)', 3000);
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000006d1', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000006e1', '00000000-0000-0000-0000-0000000006d1', 'Pancit', 9900);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000006a1', '00000000-0000-0000-0000-0000000006c1', '1705205001', 'Mabini St. 7', 'SRID=4326;POINT(121.1966 13.4235)');

-- Store column and setting defaults
select col_default_is('food', 'stores', 'delivery_limit_m', '7000', 'default store limit is 7 km');
select is((select pause_without_riders from core.dispatch_settings), true, 'pause without riders is on by default');

-- 1) No rider online: service status says so, and placing an order is refused.
select is(core.service_status('express', 13.4115, 121.1803) ->> 'code', 'no_riders', 'no rider online -> no_riders');
select is(core.service_status('express', 14.5995, 120.9842) ->> 'code', 'outside_service_area', 'Manila is outside');
create temp table q_far as select (core.create_fee_quote('00000000-0000-0000-0000-0000000006c1', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}')).id;
create temp table q_ok as select (core.create_fee_quote('00000000-0000-0000-0000-0000000006c1', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 2900, 450, 'p', '{}')).id;
select throws_ok($$select food.place_order('00000000-0000-0000-0000-0000000006c1', '018f0000-0000-7000-8000-0000000006f1', repeat('a', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000006d1', 'quote_id', (select id from q_ok),
    'address_id', '00000000-0000-0000-0000-0000000006a1',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000006e1', 'qty', 1))))$$,
  '22023', 'no_riders_online', 'order pauses when no rider is online');

-- 2) Riders go online (heartbeat as themselves).
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c3","role":"authenticated"}';
select lives_ok($$select food.rider_heartbeat(13.4120, 121.1810)$$, 'rider near the store goes online');
select is(food.rider_is_online(), true, 'rider is online');
select throws_ok($$select food.rider_heartbeat(35.0, 139.0)$$, '22023', 'bad_location', 'location outside PH refused');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c4","role":"authenticated"}';
select lives_ok($$select food.rider_heartbeat(12.5, 121.4)$$, 'far rider (south Mindoro) goes online');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c1","role":"authenticated"}';
select throws_ok($$select food.rider_heartbeat(13.41, 121.18)$$, '42501', 'not_rider', 'customers cannot send heartbeats');
select throws_ok($$select count(*) from food.rider_presence$$, '42501', null, 'presence table is not readable');
select is(core.service_status('food', 13.4115, 121.1803) ->> 'code', 'ok', 'with riders online the area is ok');
reset role;

-- 3) Store road limit: 3.1 km road trip > 3 km limit is refused, 2.9 km is OK.
select throws_ok($$select food.place_order('00000000-0000-0000-0000-0000000006c1', '018f0000-0000-7000-8000-0000000006f2', repeat('b', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000006d1', 'quote_id', (select id from q_far),
    'address_id', '00000000-0000-0000-0000-0000000006a1',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000006e1', 'qty', 1))))$$,
  '22023', 'beyond_store_limit', 'trip longer than the store limit is refused');
create temp table placed as select food.place_order('00000000-0000-0000-0000-0000000006c1', '018f0000-0000-7000-8000-0000000006f3', repeat('c', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000006d1', 'quote_id', (select id from q_ok),
    'address_id', '00000000-0000-0000-0000-0000000006a1',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000006e1', 'qty', 1)))) as r;
select is((select (r ->> 'http_status')::int from placed), 201, 'trip inside the limit is placed');
update food.orders set status = 'accepted' where id = ((select r from placed) -> 'body' ->> 'order_id')::uuid;

-- 4) Rider pool: only online riders near the pick-up see the job.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c3","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 1, 'near rider sees the job');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c4","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 0, 'far rider does not');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c3","role":"authenticated"}';
select lives_ok($$select food.rider_go_offline()$$, 'rider goes offline');
select is((select count(*)::int from food.rider_pool()), 0, 'offline rider sees no jobs');
reset role;

-- 5) Area services and hours (admin, audited).
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c6","role":"authenticated"}';
select throws_ok($$select core.admin_set_service_area_rules((select id from core.service_areas order by id limit 1), '{food}', null, null)$$,
  '42501', null, 'CSR cannot change area rules');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000006c5","role":"authenticated"}';
select throws_ok($$select core.admin_set_service_area_rules((select id from core.service_areas order by id limit 1), '{}', null, null)$$,
  '22023', 'bad_rules', 'an area needs at least one service');
select lives_ok($$select core.admin_set_service_area_rules((select id from core.service_areas order by id limit 1), '{food,pasalubong}', null, null)$$,
  'manager sets Food + Pasalubong only');
reset role;
select throws_ok($$select core.create_fee_quote('00000000-0000-0000-0000-0000000006c1', 'express', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 2900, 450, 'p', '{}')$$,
  '22023', 'service_not_offered', 'Express is refused where the area does not offer it');
-- Hours that are closed right now (a one-minute window 12 hours away).
update core.service_areas set services = '{food,pasalubong,express}',
  opens_at = ((now() at time zone 'Asia/Manila') + interval '12 hours')::time,
  closes_at = ((now() at time zone 'Asia/Manila') + interval '12 hours 1 minute')::time;
select is(core.service_status('food', 13.4115, 121.1803) ->> 'code', 'area_closed', 'closed hours -> area_closed');
select ok(exists (select 1 from core.audit_log where action = 'service_area.rules'), 'rule change is audited');

select * from finish();
rollback;
