-- B365-071: a pin gives its address, and a pin outside the chosen barangay is refused.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = extensions, public;
select plan(24);

select is((select count(*)::int from core.barangay_shapes), 426, 'every barangay of the province has an outline');
select is((select count(*)::int from core.psgc p where p.level = 'barangay'
  and not exists (select 1 from core.barangay_shapes b where b.code = p.code)), 0, 'no barangay is missing');
select is((select count(*)::int from core.barangay_shapes where not extensions.st_isvalid(area::extensions.geometry)), 0, 'outlines are valid');
select is((select count(*)::int from core.barangay_shapes b
  where not core.pin_in_barangay(b.code, extensions.st_setsrid(extensions.st_makepoint(
    (core.barangay_center(b.code) ->> 'lng')::float8, (core.barangay_center(b.code) ->> 'lat')::float8), 4326)::extensions.geography)),
  0, 'every barangay centre is in its barangay');

insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-00000000a1d1', '639171190001', now()),
  ('00000000-0000-0000-0000-00000000a1d2', '639171190002', now());
insert into core.account_roles (user_id, role, status) values
  ('00000000-0000-0000-0000-00000000a1d2', 'merchant', 'active')
  on conflict (user_id, role) do update set status = 'active';

-- Map data around the test pin (121.1803, 13.4115).
delete from core.osm_places where true;
delete from core.osm_streets where true;
delete from core.osm_house_numbers where true;
select is(core.osm_streets_load('[
  {"id": "w1", "name": "J.P. Rizal Street", "line": [[121.1800, 13.4110], [121.1806, 13.4120]]},
  {"id": "w2", "name": "Far Road", "line": [[121.1900, 13.4110], [121.1906, 13.4120]]},
  {"id": "w3", "name": "", "line": [[121.1803, 13.4115], [121.1804, 13.4115]]}]'::jsonb), 2, 'named streets load');
select is(core.osm_streets_swap(), 2, 'streets go live');
select throws_ok('select core.osm_streets_swap()', '22023', null, 'an empty load does not remove the streets');
select is(core.osm_house_numbers_load('[
  {"id": "n5", "number": "12-A", "street": "", "lat": 13.41152, "lng": 121.18032}]'::jsonb), 1, 'house numbers load');
select is(core.osm_house_numbers_swap(), 1, 'house numbers go live');
insert into core.osm_places (id, name, category, location) values
  ('n9', 'Test Bakery', 'bakery', 'SRID=4326;POINT(121.1804 13.4116)'),
  ('n10', 'San Vicente', 'village', 'SRID=4326;POINT(121.1803 13.4115)');

set local role anon;
select throws_ok('select core.address_at(13.4115, 121.1803)', '42501', null, 'guests cannot look up addresses');
reset role;

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000a1d1", "role": "authenticated"}';
create temp table a as select core.address_at(13.4115, 121.1803) as j;
select is((select j ->> 'barangay' from a), 'San Vicente East', 'pin gives the barangay');
select is((select j ->> 'city_code' from a), '1705205000', 'pin gives the city');
select is((select j ->> 'street' from a), 'J.P. Rizal Street', 'pin gives the nearest street');
select is((select j ->> 'house_number' from a), '12-A', 'pin gives a mapped house number');
select is((select j ->> 'near' from a), 'Test Bakery', 'nearest landmark, not a settlement');
select ok((select j -> 'barangays' ? '1705205051' from a), 'the barangay is one of the allowed ones');
select is(core.address_at(13.6, 121.0), null, 'nothing at sea');
select throws_ok('select * from core.barangay_shapes', '42501', null, 'outlines are not readable directly');

-- Saved address: Lalud and the pin in San Vicente East do not go together.
select throws_ok($$insert into core.addresses (barangay_code, street, location)
  select code, 'Rizal St. 12', 'SRID=4326;POINT(121.1803 13.4115)' from core.psgc where name = 'Lalud' and parent_code = '1705205000'$$,
  '22023', 'pin_address_mismatch', 'pin in another barangay is refused');
select lives_ok($$insert into core.addresses (barangay_code, street, location)
  values ('1705205051', 'Rizal St. 12', 'SRID=4326;POINT(121.1803 13.4115)')$$, 'pin in the chosen barangay is saved');
select throws_ok($$update core.addresses set barangay_code = '1705205049' where street = 'Rizal St. 12'$$,
  '22023', 'pin_address_mismatch', 'changing only the barangay is refused');
select throws_ok($$update core.addresses set location = 'SRID=4326;POINT(121.1966 13.4235)' where street = 'Rizal St. 12'$$,
  '22023', 'pin_address_mismatch', 'moving only the pin is refused');

-- New store: the same rule.
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000a1d2", "role": "authenticated"}';
select throws_ok($$select food.create_my_store('Tindahan', 'restaurant', '1705205049', 'Rizal St.', 13.4115, 121.1803)$$,
  '22023', 'pin_address_mismatch', 'store pin in another barangay is refused');
select lives_ok($$select food.create_my_store('Tindahan', 'restaurant', '1705205051', 'Rizal St.', 13.4115, 121.1803)$$,
  'store pin in the chosen barangay is saved');

select * from finish();
rollback;
