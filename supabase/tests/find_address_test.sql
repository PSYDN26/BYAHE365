-- B365-101: a typed address gives spots to choose from, without the phone's location.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = extensions, public;
select plan(19);
-- Some points are in other towns, so open all of them here.
update core.service_areas set is_active = true where not is_active;

insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-00000000fa01', '639171190101', now());
delete from core.osm_places where true;
delete from core.osm_streets where true;
delete from core.osm_house_numbers where true;
-- San Vicente East is around 121.1803, 13.4115. w3 is a second piece of w1.
select core.osm_streets_load('[
  {"id": "w1", "name": "J.P. Rizal Street", "line": [[121.1800, 13.4110], [121.1806, 13.4120]]},
  {"id": "w3", "name": "J.P. Rizal Street", "line": [[121.1806, 13.4120], [121.1808, 13.4122]]},
  {"id": "w2", "name": "J.P. Rizal Street", "line": [[121.3020, 13.3230], [121.3040, 13.3250]]},
  {"id": "w4", "name": "Mabini Street", "line": [[121.1798, 13.4112], [121.1804, 13.4118]]},
  {"id": "w5", "name": "Rizal Avenue", "line": [[120.9840, 14.5990], [120.9844, 14.6000]]}]'::jsonb);
select core.osm_streets_swap();
select core.osm_house_numbers_load('[
  {"id": "n5", "number": "12-A", "street": "J.P. Rizal Street", "lat": 13.41152, "lng": 121.18032}]'::jsonb);
select core.osm_house_numbers_swap();
insert into core.osm_places (id, name, category, location) values
  ('n9', 'Test Bakery', 'bakery', 'SRID=4326;POINT(121.1804 13.4116)'),
  ('n8', 'Test Bakery Naujan', 'bakery', 'SRID=4326;POINT(121.3030 13.3240)');

set local role anon;
select throws_ok($$select * from core.find_address('rizal')$$, '42501', null, 'guests cannot search addresses');
reset role;

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000fa01", "role": "authenticated"}';

select is((select count(*)::int from core.find_address('45 Rizal St.', '1705205051')), 1, 'pieces of one street are one choice');
select is((select name from core.find_address('45 Rizal St.', '1705205051')), 'J.P. Rizal Street', 'the street is found without its full name');
select is((select subtitle from core.find_address('45 Rizal St.', '1705205051')), 'Street, San Vicente East, City of Calapan', 'it says where');
select ok((select core.address_at(lat, lng) -> 'barangays' ? '1705205051' from core.find_address('45 Rizal St.', '1705205051')),
  'the suggested spot goes with the chosen barangay');
select is((select id from core.find_address('12-A J.P. Rizal Street', '1705205051') limit 1), 'n5', 'a mapped house number comes first');
select is((select id from core.find_address('No. 12 - A Rizal', '1705205051') limit 1), 'n5', 'other ways to write the number');
select is((select name from core.find_address('mabinni street', '1705205051') limit 1), 'Mabini Street', 'a typing mistake still finds it');
select is((select count(*)::int from core.find_address('Bonifacio Street', '1705205051')), 0, 'the word street alone matches nothing');
select is((select count(*)::int from core.find_address('123', '1705205051')), 0, 'a number alone matches nothing');
select is((select id from core.find_address('Blk 2 Lot 5', '1705205051', 'Near the Test Bakery') limit 1), 'n9', 'the landmark helps');
select is((select count(*)::int from core.find_address('Test Bakery', '1705205051')), 1, 'places in another barangay are left out');
select is((select count(*)::int from core.find_address('rizal', 'nope')), 0, 'an unknown barangay gives nothing');

-- No barangay: the search field of the map.
select is((select count(*)::int from core.find_address('rizal')), 2, 'one choice for each barangay, none outside the service area');
select is((select id from core.find_address('rizal', null, null, 13.3240, 121.3030) limit 1), 'w2', 'the near one first');
select is((select id from core.find_address('test bakery', null, null, 13.4115, 121.1803) limit 1), 'n9', 'places are still found');
select is((select count(*)::int from core.find_address('')), 0, 'nothing typed gives nothing');
select is((select count(*)::int from core.find_address(repeat('a', 200))), 0, 'a very long text gives nothing');
select is((select count(*)::int from core.find_address('100%_\')), 0, 'special signs do no harm');

select * from finish();
rollback;
