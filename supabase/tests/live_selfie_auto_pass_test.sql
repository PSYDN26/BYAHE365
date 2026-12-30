-- pgTAP: B365-081, live selfie, automatic pass for cash orders and its limits.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(50);

create function pg_temp.u(k int) returns uuid language sql immutable as
  $$ select ('00000000-0000-0000-0000-0000000079' || lpad(k::text, 2, '0'))::uuid $$;
create function pg_temp.login(k int, aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated', 'aal', aal)::text, true) $$;
-- Sends one paper as the owner would, and what the phone found.
create function pg_temp.send(p int, t text, tag text, hints jsonb, num text default null, notice text default 'kyc-v4') returns void
language plpgsql as $$
declare d uuid;
begin
  perform pg_temp.login(p);
  insert into storage.objects (bucket_id, name) values ('kyc', pg_temp.u(p) || '/' || t || '-' || tag || '.webp');
  insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version, created_at)
  values (pg_temp.u(p), t::core.kyc_doc_type, pg_temp.u(p) || '/' || t || '-' || tag || '.webp', notice, clock_timestamp()) returning id into d;
  perform core.kyc_save_checks(d, hints, num);
  -- What the Edge Function does; here both faces always match (face_match_test has the rest).
  perform core.kyc_save_face_check(pg_temp.u(p), (x ->> 'id_doc')::uuid, (x ->> 'selfie_doc')::uuid,
    '{"score":0.7,"same":0.8,"id_face":true,"selfie_face":true,"turned":true,"face_follows":true,"eyes_follow":true}')
  from core.kyc_face_task(pg_temp.u(p)) x where x is not null;
end $$;
create function pg_temp.good_id() returns jsonb language sql as
  $$ select '{"v":1,"sharp":true,"bright":true,"face":true,"name":"match","adult":true}'::jsonb $$;
create function pg_temp.good_selfie() returns jsonb language sql as
  $$ select '{"v":1,"sharp":true,"face":true,"live":{"oval":true,"closer":true,"turn":true,"colors":true}}'::jsonb $$;
create function pg_temp.level(p int) returns text language sql as $$ select core.cod_level(pg_temp.u(p)) $$;
create function pg_temp.kase(p int) returns jsonb language sql as
  $$ select c from jsonb_array_elements(core.kyc_review_queue()) c where c ->> 'user_id' = pg_temp.u(p)::text $$;
create function pg_temp.docs(p int) returns uuid[] language sql as
  $$ select array_agg((d ->> 'id')::uuid) from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d $$;
create function pg_temp.back(p int, t text) returns jsonb language sql as
  $$ select jsonb_build_object(d ->> 'id', 'Not clear') from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d where d ->> 'type' = t $$;

insert into auth.users (id, phone, raw_user_meta_data)
select pg_temp.u(k), '6391779000' || lpad(k::text, 2, '0'), '{}' from generate_series(1, 14) k;
insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(20), '639177900020', '{"signup_as":"delivery_rider"}'),
  (pg_temp.u(21), '639177900021', '{"signup_as":"merchant"}'),
  (pg_temp.u(90), '639177900090', '{}');
update core.profiles set role = 'super_admin' where id = pg_temp.u(90);
delete from core.account_roles where user_id = pg_temp.u(90);

-- 1) The start values.
select is((select to_jsonb(s) - 'id' - 'updated_at' from core.kyc_auto_settings s),
  '{"enabled": true, "max_open_orders": 1, "max_order_centavos": 50000, "hold_repeat_numbers": true, "face_pass": 0.50, "face_reject": 0.25, "max_face_tries": 3, "need_eyes": false, "need_phone": false}', 'on, PHP 500, one open order, and the first face cut-offs');

-- 2) All checks pass: cash orders are on, and the papers still wait for staff.
select is(pg_temp.level(1), 'none', 'nothing sent, no cash orders');
select pg_temp.send(1, 'government_id', 'a', pg_temp.good_id(), 'A1234567001');
select is(pg_temp.level(1), 'none', 'the ID alone is not enough');
select pg_temp.send(1, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(1), 'limited', 'ID and live selfie pass');
select is(core.my_cod_status(), '{"level": "limited", "max_open_orders": 1, "max_order_centavos": 50000}', 'the app gets the limits');
select ok(core.my_cod_eligible(), 'the app may show the order button');
select ok(not core.kyc_approved_for(pg_temp.u(1), 'customer'), 'it is not a staff approval');
select is((select count(*)::int from core.audit_log where action = 'kyc.face_check' and detail ->> 'result' = 'pass' and target_id = pg_temp.u(1)::text), 1, 'it is in the audit log');

-- 3) Everything doubtful waits for staff.
select pg_temp.send(2, 'government_id', 'a', pg_temp.good_id() || '{"name":"partial"}', 'A1234567002');
select pg_temp.send(2, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(2), 'none', 'the name only partly matches');
select pg_temp.send(3, 'government_id', 'a', pg_temp.good_id() || '{"adult":false}', 'A1234567003');
select pg_temp.send(3, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(3), 'none', 'under 18');
select pg_temp.send(4, 'government_id', 'a', pg_temp.good_id() || '{"expired":true}', 'A1234567004');
select pg_temp.send(4, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(4), 'none', 'expired ID');
select pg_temp.send(5, 'government_id', 'a', pg_temp.good_id());
select pg_temp.send(5, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(5), 'none', 'no ID number was read');
select pg_temp.send(6, 'government_id', 'a', pg_temp.good_id(), 'A1234567006');
select pg_temp.send(6, 'selfie', 'a', jsonb_set(pg_temp.good_selfie(), '{live,closer}', 'false'));
select is(pg_temp.level(6), 'none', 'a step of the live selfie was skipped');
select pg_temp.send(7, 'government_id', 'a', pg_temp.good_id(), 'A1234567007', 'kyc-v3');
insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version) values (pg_temp.u(7), 'selfie', pg_temp.u(7) || '/selfie-a.webp', 'kyc-v3');
select is(pg_temp.level(7), 'none', 'a selfie from an old app turns nothing on');

-- 4) An ID that is on another account, also for the first account.
select pg_temp.send(8, 'government_id', 'a', pg_temp.good_id(), 'a-1234567-008');
select pg_temp.send(8, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(8), 'limited', 'a clean ID passes');
select pg_temp.send(9, 'government_id', 'a', pg_temp.good_id(), 'A1234567008');
select pg_temp.send(9, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(9) || ',' || pg_temp.level(8), 'none,none', 'the same ID on two accounts stops both');

-- 5) Bans.
insert into core.bans (scope, user_id, phone_hash, phone_last4, reason)
values ('delivery_rider', pg_temp.u(10), core.ban_key('phone', (select phone from core.profiles where id = pg_temp.u(10))), '0010', 'fraud');
select pg_temp.send(10, 'government_id', 'a', pg_temp.good_id(), 'A1234567010');
select pg_temp.send(10, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(10), 'none', 'a number with any ban waits for staff');
insert into core.banned_keys (key_hash, scope) values (kyc_private.id_hash('A1234567011'), 'account');
select pg_temp.send(11, 'government_id', 'a', pg_temp.good_id(), 'A1234567011');
select pg_temp.send(11, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(11), 'none', 'the ID of a banned person never passes');
select pg_temp.send(12, 'government_id', 'a', pg_temp.good_id(), 'A1234567012');
select pg_temp.send(12, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(12), 'limited', 'passes before the ban');
insert into core.banned_keys (key_hash, scope) values (kyc_private.id_hash('A1234567012'), 'account');
select is(pg_temp.level(12), 'none', 'and stops as soon as the ID is banned');

-- A number that made accounts before waits for staff, unless the setting is off.
insert into core.number_events (phone_hash, kind)
select core.ban_key('phone', p.phone), 'made' from core.profiles p cross join generate_series(1, 2) where p.id in (pg_temp.u(13), pg_temp.u(14));
select pg_temp.send(13, 'government_id', 'a', pg_temp.good_id(), 'A1234567013');
select pg_temp.send(13, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(13), 'none', 'a number with repeated accounts waits for staff');
update core.kyc_auto_settings set hold_repeat_numbers = false where id;
select pg_temp.send(14, 'government_id', 'a', pg_temp.good_id(), 'A1234567014');
select pg_temp.send(14, 'selfie', 'a', pg_temp.good_selfie());
select is(pg_temp.level(14), 'limited', 'the setting can allow it');
update core.kyc_auto_settings set hold_repeat_numbers = true where id;

-- 6) Riders and stores never pass by themselves.
select pg_temp.send(20, 'government_id', 'a', pg_temp.good_id(), 'A1234567020');
select pg_temp.send(20, 'selfie', 'a', pg_temp.good_selfie());
select is((select status::text from core.account_roles where user_id = pg_temp.u(20) and role = 'delivery_rider'), 'pending_review', 'a rider waits for staff');
select is(pg_temp.level(20), 'none', 'and has no pass without the customer role');

-- 7) The limits, checked by the server when the order is placed.
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-00000079c001', pg_temp.u(21), 'live', 'Test store', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
update core.account_roles set status = 'active' where user_id = pg_temp.u(21);
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-00000079c001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-00000079f001', '00000000-0000-0000-0000-00000079c001', 'Lunch', 10000),
  ('00000000-0000-0000-0000-00000079f002', '00000000-0000-0000-0000-00000079c001', 'Tray', 60000);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-00000079ad01', pg_temp.u(1), '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
create function pg_temp.place(k text, item text) returns jsonb language plpgsql as $$
declare q uuid;
begin
  perform core.create_fee_quote(pg_temp.u(1), 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}');
  select id into q from core.fee_quotes f where not exists (select 1 from food.orders o where o.quote_id = f.id) order by created_at desc, id desc limit 1;
  return food.place_order(pg_temp.u(1), ('018f0000-0000-7000-8000-00000079' || k)::uuid, repeat('a', 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-00000079c001', 'quote_id', q, 'address_id', '00000000-0000-0000-0000-00000079ad01',
      'items', jsonb_build_array(jsonb_build_object('menu_item_id', item, 'qty', 1)))) -> 'body';
end $$;
create temp table big as select pg_temp.place('0001', '00000000-0000-0000-0000-00000079f002') as r;
select is((select r ->> 'code' from big), 'cod_limit_value', 'an order over the limit is refused');
select is((select r ->> 'message' from big), 'Your orders can be up to ₱500 in total until our staff check your ID.', 'and says the limit');
select is((select count(*)::int from food.orders where customer_id = pg_temp.u(1)), 0, 'nothing is left of it');
create temp table small as select pg_temp.place('0002', '00000000-0000-0000-0000-00000079f001') as r;
select ok((select r ->> 'order_id' is not null from small), 'a small order goes in');
select is(pg_temp.place('0003', '00000000-0000-0000-0000-00000079f001') ->> 'code', 'cod_limit_open', 'one open order at a time');
-- Changing a missing item may not go over the limit either.
select throws_ok($$select * from food.item_change_lines((select o from food.orders o where o.customer_id = pg_temp.u(1)),
  '[{"menu_item_id":"00000000-0000-0000-0000-00000079f002","qty":1}]')$$, '22023', 'cod_limit_value', 'an expensive replacement is refused');
select lives_ok($$select * from food.item_change_lines((select o from food.orders o where o.customer_id = pg_temp.u(1)),
  '[{"menu_item_id":"00000000-0000-0000-0000-00000079f001","qty":1}]')$$, 'a cheap one is fine');
select is(food.item_change_error('cod_limit_value') -> 'body' ->> 'code', 'cod_limit_value', 'with a clear message');

-- 8) Settings: executives only, inside safe ranges.
select pg_temp.login(1);
select throws_ok('select core.admin_save_kyc_auto(true, 100000, 5, true, 0.5, 0.25, 3, false)', '42501', null, 'a customer cannot change the limits');
select pg_temp.login(90, 'aal2');
select throws_ok('select core.admin_save_kyc_auto(true, 5000000, 5, true, 0.5, 0.25, 3, false)', '22023', 'bad_settings', 'the limit has a maximum');
select lives_ok('select core.admin_save_kyc_auto(true, 100000, 2, true, 0.5, 0.25, 3, false)', 'an executive changes the limits');
select ok(pg_temp.place('0004', '00000000-0000-0000-0000-00000079f002') ->> 'order_id' is not null, 'the new limits work at once');
select lives_ok('select core.admin_save_kyc_auto(false, 50000, 1, true, 0.5, 0.25, 3, false)', 'and can turn it off');
select is(pg_temp.level(1), 'none', 'off also stops passes given before');
select lives_ok('select core.admin_save_kyc_auto(true, 50000, 1, true, 0.5, 0.25, 3, false)', 'on again');

-- 9) Staff look at the papers.
set local role authenticated;
select is(pg_temp.kase(1) -> 'auto_passed', 'true'::jsonb, 'staff see that cash orders are on');
select is(pg_temp.kase(1) -> 'live', '{"rider": false, "doubtful": false}'::jsonb, 'no video call needed after a complete live selfie');
select lives_ok($$select core.review_kyc_person(pg_temp.u(1), pg_temp.docs(1), '{}', true, true, false)$$, 'approved without a video call');
reset role;
select is(pg_temp.level(1), 'full', 'staff approval removes the limits');
select pg_temp.login(90, 'aal2');
set local role authenticated;
select throws_ok($$select core.review_kyc_person(pg_temp.u(5), pg_temp.docs(5), '{}', true, false, false)$$, '23514', 'kyc_checks_required', 'staff must compare the ID and the selfie');
reset role;
-- User 2: staff send the ID back, then a perfect new one still waits for staff.
set local role authenticated;
select core.review_kyc_person(pg_temp.u(2), pg_temp.docs(2), pg_temp.back(2, 'government_id'), true, false, false);
reset role;
select pg_temp.send(2, 'government_id', 'b', pg_temp.good_id(), 'A1234567002');
select is(pg_temp.level(2), 'none', 'after staff sent a paper back, a person looks first');

-- 10) A rider always needs the video call or meeting, one time per selfie.
select pg_temp.send(20, 'drivers_license', 'a', '{}', null);
select pg_temp.send(20, 'vehicle_or_cr', 'a', '{}', null);
select pg_temp.send(20, 'nbi_clearance', 'a', '{}', null);
select pg_temp.login(90, 'aal2');
set local role authenticated;
select is(pg_temp.kase(20) -> 'live' -> 'rider', 'true'::jsonb, 'the review says the rider needs it');
select throws_ok($$select core.review_kyc_person(pg_temp.u(20), pg_temp.docs(20), '{}', true, true, false)$$, '23514', 'kyc_checks_required', 'no approval without it');
select lives_ok($$select core.review_kyc_person(pg_temp.u(20), pg_temp.docs(20), '{}', true, true, true)$$, 'approved with it');
reset role;
select is((select status::text from core.account_roles where user_id = pg_temp.u(20) and role = 'delivery_rider'), 'active', 'the rider is active');

-- 11) A customer approved without a video call who becomes a rider needs it then.
insert into core.account_roles (user_id, role, status) values (pg_temp.u(1), 'delivery_rider', 'pending_review');
select pg_temp.send(1, 'drivers_license', 'a', '{}', null);
select pg_temp.send(1, 'vehicle_or_cr', 'a', '{}', null);
select pg_temp.send(1, 'nbi_clearance', 'a', '{}', null);
select pg_temp.login(90, 'aal2');
set local role authenticated;
select throws_ok($$select core.review_kyc_person(pg_temp.u(1), pg_temp.docs(1), '{}', true, false, false)$$, '23514', 'kyc_checks_required', 'the video call is asked now');
reset role;
select * from finish();
rollback;
