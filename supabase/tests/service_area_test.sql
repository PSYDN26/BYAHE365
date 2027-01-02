-- pgTAP: ENH-002 service-area checks and admin management.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(19);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000005b1', '639175551101', '{}'),                        -- customer
  ('00000000-0000-0000-0000-0000000005b2', '639175551102', '{}'),                        -- manager
  ('00000000-0000-0000-0000-0000000005b3', '639175551103', '{}'),                        -- csr
  ('00000000-0000-0000-0000-0000000005b4', '639175551104', '{"signup_as":"merchant"}');  -- merchant
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000005b2';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000005b3';

-- Point checks (Calapan is inside; Manila is outside).
select is(core.service_area_at(13.4115, 121.1803), 'City of Calapan', 'Calapan is in the service area');
select is(core.service_area_at(14.5995, 120.9842), null, 'Manila is outside');
select throws_ok($$select core.create_fee_quote('00000000-0000-0000-0000-0000000005b1', 'express', 'small',
  14.5995, 120.9842, 13.4235, 121.1966, 3100, 480, 'abc', '{}')$$,
  '22023', 'pickup_outside_service_area', 'pick-up outside is named');
select throws_ok($$select core.create_fee_quote('00000000-0000-0000-0000-0000000005b1', 'express', 'small',
  13.4115, 121.1803, 14.5995, 120.9842, 3100, 480, 'abc', '{}')$$,
  '22023', 'dropoff_outside_service_area', 'drop-off outside is named');

set local role anon;
select throws_ok($$select core.service_area_shapes()$$, '42501', null, 'guests cannot read shapes');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005b1","role":"authenticated"}';
select is((select count(*)::int from core.service_area_shapes()), 15, 'signed-in users get active shapes');
select is((select geojson ->> 'type' from core.service_area_shapes() limit 1), 'MultiPolygon', 'shape is GeoJSON');
select throws_ok($$select * from core.admin_service_areas()$$, '42501', 'not_allowed', 'customers cannot list admin areas');
select throws_ok($$select core.admin_save_service_area(null, 'X', '{"type":"Polygon","coordinates":[[[121.1,13.3],[121.2,13.3],[121.2,13.4],[121.1,13.3]]]}', true)$$,
  '42501', 'not_allowed', 'customers cannot add areas');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005b3","role":"authenticated"}';
select throws_ok($$select core.admin_set_service_area_active(1::smallint, false)$$, '42501', 'not_allowed', 'csr cannot change areas');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005b2","role":"authenticated"}';
select throws_ok($$select core.admin_save_service_area(null, 'Bad', '{"type":"Point","coordinates":[121.1,13.3]}', true)$$,
  '22023', 'bad_shape', 'a point is not an area');
select throws_ok($$select core.admin_save_service_area(null, 'Bowtie', '{"type":"Polygon","coordinates":[[[121.1,13.3],[121.2,13.4],[121.2,13.3],[121.1,13.4],[121.1,13.3]]]}', true)$$,
  '22023', 'bad_shape', 'self-crossing shape refused');
select throws_ok($$select core.admin_save_service_area(null, 'Luzon', '{"type":"Polygon","coordinates":[[[119.5,13.0],[124.5,13.0],[124.5,18.5],[119.5,18.5],[119.5,13.0]]]}', true)$$,
  '22023', 'area_too_large', 'huge area refused');
reset role;
update core.service_areas set is_active = false where id <> 1;
set local role authenticated;
select throws_ok($$select core.admin_set_service_area_active(1::smallint, false)$$,
  '23514', 'last_active_area', 'the last active area stays on');
select lives_ok($$select core.admin_save_service_area(null, 'Puerto Galera pier', '{"type":"Polygon","coordinates":[[[120.90,13.48],[121.00,13.48],[121.00,13.54],[120.90,13.54],[120.90,13.48]]]}', true)$$,
  'manager adds an area');
select lives_ok($$select core.admin_set_service_area_active(1::smallint, false)$$, 'manager turns one off when another is on');
select is(core.service_area_at(13.4115, 121.1803), null, 'turned-off area no longer covers Calapan');
reset role;
select is((select count(*)::int from core.audit_log where action like 'service_area.%'), 2, 'area changes are audited');

-- New store must be inside an active area (Calapan is now off).
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005b4","role":"authenticated"}';
select throws_ok($$select food.create_my_store('Shop', 'restaurant', '1705205051', 'Rizal St.', 13.4115, 121.1803)$$,
  '22023', 'outside_service_area', 'store outside active areas refused');
reset role;

select * from finish();
rollback;
