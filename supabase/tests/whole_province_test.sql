-- pgTAP: one area per town of Oriental Mindoro (B365-113). Only Calapan City is
-- on (B365-114); the others work as soon as staff switch them on.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(27);

-- Only Calapan
select is((select string_agg(name, ', ') from core.service_areas where is_active), 'City of Calapan', 'only Calapan is on');
select is((select count(*)::int from core.service_areas where town_code is not null), 15, 'every town keeps its area');
select is((select string_agg(name, ', ') from core.psgc where parent_code = '1705200000' and in_service), 'City of Calapan', 'only Calapan can be chosen');
select is(core.service_area_at(12.5870, 121.5190), null, 'Roxas is outside');
select is((select count(*)::int from core.barangay_shapes b join core.psgc p using (code), core.service_areas a
  where p.parent_code = '1705205000' and a.town_code = '1705205000' and not st_covers(a.area::geometry, b.area::geometry)), 0,
  'all of Calapan is inside');
select is(core.address_at(12.5870, 121.5190) ->> 'in_service', 'false', 'a pin in Roxas cannot be saved');

-- Staff open one town.
insert into auth.users (id, phone, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000011b1', '639171130002', '{}');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000011b1';
create temp table roxas as select id from core.service_areas where name = 'Roxas';
grant select on roxas to authenticated;
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000011b1","role":"authenticated"}';
select lives_ok($$select core.admin_set_service_area_active((select id from roxas), true)$$, 'staff switch Roxas on');
reset role;
select is((select count(*)::int from core.psgc b join core.psgc c on c.code = b.parent_code
  where b.in_service and b.level = 'barangay' and c.name <> 'City of Calapan' and c.name <> 'Roxas'), 0, 'no other town opens with it');
select is((select bool_and(in_service) from core.psgc where name = 'Roxas' and parent_code = '1705200000'
  or parent_code = (select town_code from core.service_areas where name = 'Roxas')), true, 'Roxas and its barangays can be chosen');

-- The rest checks the province with every town on.
update core.service_areas set is_active = true where not is_active;

-- Areas
select is((select count(*)::int from core.service_areas where is_active), 15, '14 towns and Calapan City are active');
select is((select count(*)::int from core.service_areas a left join core.psgc c
  on c.name = a.name and c.parent_code = '1705200000' where c.code is null), 0, 'areas have the official town names');
select is((select count(*)::int from core.service_areas where not st_isvalid(area::geometry)), 0, 'all outlines are valid');
select is((select count(*)::int from core.barangay_shapes b
  where not st_covers((select st_union(area::geometry) from core.service_areas), b.area::geometry)), 0,
  'all 426 barangays are inside, also at the borders between towns');
select ok((select st_area(st_union(area::geometry)::geography) / 1e6 from core.service_areas) between 4100 and 4450,
  'the size is that of the province (about 4,240 km2)');

-- Town centers
select is((select string_agg(coalesce(core.service_area_at(v.lat, v.lng), 'none'), ', ' order by v.n) from (values
  (1, 13.4117, 121.1803), (2, 13.5010, 120.9540), (3, 13.3230, 121.3030), (4, 13.0350, 121.4830),
  (5, 12.7480, 121.4840), (6, 12.5870, 121.5190), (7, 12.5210, 121.4380), (8, 12.3260, 121.3450)) v(n, lat, lng)),
  'City of Calapan, Puerto Galera, Naujan, Pinamalayan, Bongabong, Roxas, Mansalay, Bulalacao',
  'town centers from north to south are in their own town');
select is(core.service_area_at(13.17, 121.10), 'Naujan', 'the mountain side is inside too');
select is(core.service_area_at(12.3520, 121.0670), null, 'San Jose, Occidental Mindoro is outside');
select is(core.service_area_at(13.7565, 121.0583), null, 'Batangas City is outside');
select is((select count(*)::int from core.psgc where not in_service and code like '17052%'), 0, 'every town and barangay can be chosen');
select is(core.address_at(12.5870, 121.5190) ->> 'in_service', 'true', 'a pin in Roxas can be saved');

-- Riders are counted for each town, and across a border when they are close.
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000011a1', '639171130001', '{"signup_as":"delivery_rider"}');
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-0000000011a1';
insert into food.rider_presence (rider_id, position)
values ('00000000-0000-0000-0000-0000000011a1', 'SRID=4326;POINT(121.1803 13.4117)');
select is(core.service_status('food', 13.4117, 121.1803) ->> 'code', 'ok', 'rider in Calapan: Calapan is open');
select is(core.service_status('food', 12.5870, 121.5190) ->> 'code', 'no_riders', 'rider in Calapan: Roxas waits for a rider');
select is(core.service_status('food', 12.5870, 121.5190) ->> 'area', 'Roxas', 'the message names the town');
-- A pick-up just over the border of Calapan, in Naujan.
create temp table edge as
  select st_y(p) as lat, st_x(p) as lng from (
    select st_closestpoint(st_buffer(n.area::geometry, -0.004), c.area::geometry) as p
    from core.service_areas n, core.service_areas c where n.name = 'Naujan' and c.name = 'City of Calapan') q;
select is((select core.service_area_at(lat, lng) from edge), 'Naujan', 'the test point is in Naujan');
update food.rider_presence set position = (
  select st_closestpoint(st_buffer(c.area::geometry, -0.004), st_setsrid(st_makepoint(e.lng, e.lat), 4326))::geography
  from core.service_areas c, edge e where c.name = 'City of Calapan')
where rider_id = '00000000-0000-0000-0000-0000000011a1';
select is((select core.service_status('food', lat, lng) ->> 'code' from edge), 'ok', 'a close rider over the border counts');
select is(core.riders_online_in((select id from core.service_areas where name = 'Naujan')), 0, 'the admin list still counts riders inside the town');

set local role authenticated;
select throws_ok($$select core.riders_online_for(1::smallint, 'SRID=4326;POINT(121.18 13.41)')$$, '42501', null, 'the rider count is not open to people');
reset role;

select * from finish();
rollback;
