-- pgTAP: ENH-003 place search (OSM index load/swap, search ranking, access).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(15);
-- Some points are in other towns, so open all of them here.
update core.service_areas set is_active = true where not is_active;

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000007a1', '639177771101', '{}');

-- Load two batches as the import job does (service role).
select is(core.osm_places_load('[
  {"id":"n1","name":"Calapan City","category":"city","lat":13.4115,"lng":121.1803},
  {"id":"n2","name":"Jollibee Calapan Bayanan","category":"fast_food","lat":13.4130,"lng":121.1790},
  {"id":"n3","name":"Jollibee Naujan","category":"fast_food","lat":13.3240,"lng":121.3030},
  {"id":"w4","name":"Calapan Port","alt":"Calapan Pier","category":"ferry_terminal","lat":13.4280,"lng":121.1960}
]'::jsonb), 4, 'first batch loaded');
select is(core.osm_places_load('[
  {"id":"n5","name":"Lalud","category":"village","lat":13.4000,"lng":121.1700},
  {"id":"n6","name":"Manila Bay Kiosk","category":"cafe","lat":14.5995,"lng":120.9842},
  {"id":"n7","name":"Bad Point","category":"cafe","lat":35.0,"lng":139.0},
  {"id":"n2","name":"Duplicate","category":"cafe","lat":13.41,"lng":121.18}
]'::jsonb), 2, 'outside-PH point and duplicate id skipped');
select is(core.osm_places_swap(), 6, 'swap makes 6 rows live');
select is((select count(*)::int from core.osm_places_import), 0, 'loading area emptied');
select is((select town from core.osm_places where id = 'n2'), 'Calapan City', 'nearest town filled in');
select throws_ok($$select core.osm_places_swap()$$, '22023', null, 'empty import is refused');
select core.osm_places_load('[{"id":"n9","name":"Only One","category":"cafe","lat":13.41,"lng":121.18}]'::jsonb);
select throws_ok($$select core.osm_places_swap()$$, '22023', null, 'import much smaller than live is refused');
truncate core.osm_places_import;

-- Search as a signed-in user.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a1","role":"authenticated"}';
select is((select count(*)::int from core.search_places('jollibee', 13.4115, 121.1803)), 2, 'both Jollibee found');
select is((select id from core.search_places('jollibee', 13.4115, 121.1803) limit 1), 'n2', 'nearest Jollibee first');
select is((select id from core.search_places('jollibee', 13.3240, 121.3030) limit 1), 'n3', 'ranking follows the point');
select is((select id from core.search_places('jolibe', 13.4115, 121.1803) limit 1), 'n2', 'typo still finds it');
select is((select id from core.search_places('calapan pier') limit 1), 'w4', 'alternate name matches');
select is((select count(*)::int from core.search_places('manila bay')), 0, 'places outside the service area are hidden');
select is((select count(*)::int from core.search_places('a')), 0, 'one letter returns nothing');
select throws_ok($$select count(*) from core.osm_places$$, '42501', null, 'table is not readable directly');

select * from finish();
rollback;
