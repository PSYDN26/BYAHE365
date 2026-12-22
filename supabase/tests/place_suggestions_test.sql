-- pgTAP: ENH-004 community places (suggest, privacy, limits, checks,
-- review, reports, search side by side, photo storage rules).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(35);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000008a1', '639178881101', '{}'),   -- customer 1
  ('00000000-0000-0000-0000-0000000008a2', '639178881102', '{}'),   -- customer 2
  ('00000000-0000-0000-0000-0000000008a3', '639178881103', '{}'),   -- csr
  ('00000000-0000-0000-0000-0000000008a4', '639178881104', '{}');   -- customer 3
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000008a3';

select core.osm_places_load('[
  {"id":"n1","name":"Calapan City","category":"city","lat":13.4115,"lng":121.1803},
  {"id":"n2","name":"Lalud","category":"village","lat":13.4000,"lng":121.1700},
  {"id":"n3","name":"Calapan Public Market","category":"marketplace","lat":13.4140,"lng":121.1790}
]'::jsonb);
select core.osm_places_swap();
select core.overture_places_load('[
  {"id":"ov1","name":"Kape ni Juan Coffee","category":"cafe","lat":13.40205,"lng":121.17205}
]'::jsonb);
select core.overture_places_swap();

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a1","role":"authenticated"}';

-- 1) Privacy and validation
select throws_ok($$select core.suggest_place('Call 09171234567', 'cafe', 13.402, 121.172)$$, '22023', 'private_details', 'phone numbers refused');
select throws_ok($$select core.suggest_place('Blk 3 Lot 4 Sampaguita', 'landmark', 13.402, 121.172)$$, '22023', 'private_details', 'block/lot numbers refused');
select throws_ok($$select core.suggest_place('Bahay ni Lola', 'landmark', 13.402, 121.172)$$, '22023', 'private_details', 'homes refused');
select throws_ok($$select core.suggest_place('Kape ni Juan', 'residence', 13.402, 121.172)$$, '22023', 'bad_category', 'home category refused');
select throws_ok($$select core.suggest_place('Kape ni Juan', 'cafe', 14.5995, 120.9842)$$, '22023', 'outside_service_area', 'outside the service area refused');
select throws_ok($$select core.suggest_place('Kape ni Juan', 'cafe', 13.402, 121.172, null, '00000000-0000-0000-0000-0000000008a1/place-x.webp')$$, '22023', 'bad_photo', 'photo must exist');

-- 2) A good suggestion gets checks
create temp table s1 as select core.suggest_place('Kape ni Juan', 'cafe', 13.4020, 121.1720, 'Beside the chapel', null, 13.4025, 121.1722) as id;
select is((select status::text from core.place_suggestions where id = (select id from s1)), 'pending', 'starts pending');
select is((select checks -> 'overture' ->> 'id' from core.place_suggestions where id = (select id from s1)), 'ov1', 'Overture name match found');
select is((select checks -> 'barangay' ->> 'name' from core.place_suggestions where id = (select id from s1)), 'Lalud', 'nearest barangay found');
select ok((select (checks ->> 'gps_distance_m')::int < 200 from core.place_suggestions where id = (select id from s1)), 'submitter GPS near the pin');
select is((select (checks ->> 'score')::int from core.place_suggestions where id = (select id from s1)), 50, 'score = Overture 30 + GPS 20');
select is((select count(*)::int from core.search_places('kape ni juan', 13.4, 121.17)), 0, 'pending is not searchable');

-- 3) Another person suggests the same place: counts as independent
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a2","role":"authenticated"}';
create temp table s2 as select core.suggest_place('Kape ni Juan', 'cafe', 13.4021, 121.1721) as id;
select is((select (checks ->> 'other_people')::int from core.place_suggestions where id = (select id from s2)), 1, 'other person counted');
select is((select count(*)::int from core.place_suggestions), 1, 'people only see their own suggestions');

-- 4) Daily limit (10)
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a4","role":"authenticated"}';
select core.suggest_place('Place ' || g, 'landmark', 13.41, 121.18) from generate_series(1, 10) g;
select throws_ok($$select core.suggest_place('Place 11', 'landmark', 13.41, 121.18)$$, '22023', 'daily_limit', 'eleventh in a day refused');

-- 5) Review: customers cannot; CSR approves, rejects, merges
select throws_ok($$select core.review_place_suggestion((select id from s1), 'approve')$$, '42501', 'not_allowed', 'customers cannot review');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a3","role":"authenticated"}';
select is((select count(*)::int from core.place_suggestion_queue()), 12, 'CSR sees the queue');
select is((select (checks ->> 'other_people')::int from core.place_suggestion_queue() where id = (select id from s1)), 1,
  'queue re-checks live (second person now counted)');
select lives_ok($$select core.review_place_suggestion((select id from s1), 'approve')$$, 'CSR approves');
select throws_ok($$select core.review_place_suggestion((select id from s1), 'approve')$$, '23514', 'already_reviewed', 'no double review');
select throws_ok($$select core.review_place_suggestion((select id from s2), 'reject', '')$$, '22023', 'note_needed', 'reject needs a reason');
select throws_ok($$select core.review_place_suggestion((select id from s2), 'merge', null, 'osm:n999')$$, '22023', 'bad_merge_target', 'merge target must exist');
select lives_ok($$select core.review_place_suggestion((select id from s2), 'merge', null,
  'community:' || (select place_id from core.place_suggestions where id = (select id from s1)))$$, 'duplicate merged into the approved place');
select is((select count(*)::int from core.community_places), 1, 'only one public place');
select is((select count(*)::int from core.community_place_history), 1, 'history row written (staff can read it)');
reset role;
select ok(exists (select 1 from core.audit_log where action = 'place.approve'), 'approval is audited');
set local role authenticated;

-- 6) Search shows OSM and community side by side
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a1","role":"authenticated"}';
select is((select source from core.search_places('kape ni juan', 13.4, 121.17) limit 1), 'community', 'approved place is searchable');
select is((select source from core.search_places('public market') limit 1), 'osm', 'OSM still searchable');

-- 7) Reports: 3 open reports hide a place until staff check it
select lives_ok($$select core.report_place('osm', 'n3', 'closed')$$, 'report 1');
select lives_ok($$select core.report_place('osm', 'n3', 'closed')$$, 'same person again is ignored');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a2","role":"authenticated"}';
select core.report_place('osm', 'n3', 'wrong_location');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a4","role":"authenticated"}';
select core.report_place('osm', 'n3', 'closed');
select is((select count(*)::int from core.search_places('public market')), 0, '3 open reports hide the place');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a3","role":"authenticated"}';
select is((select reports from core.place_report_queue() where place_id = 'n3'), 3, 'staff see 3 reports');
select lives_ok($$select core.resolve_place_reports('osm', 'n3', 'keep')$$, 'staff keep the place');
select is((select count(*)::int from core.search_places('public market')), 1, 'kept place is back in search');

-- 8) Photo storage rules
select ok(not core.can_upload_place_photo('00000000-0000-0000-0000-0000000008a1/place-x.webp'), 'cannot upload into another person''s folder');

select * from finish();
rollback;
