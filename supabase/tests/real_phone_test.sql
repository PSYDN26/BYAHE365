-- pgTAP: B365-089 real phone check, B365-090 what goes back without staff (D59).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(28);

create function pg_temp.u(k int) returns uuid language sql immutable as
  $$ select ('00000000-0000-0000-0000-0000000089' || lpad(k::text, 2, '0'))::uuid $$;
create function pg_temp.login(k int, aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated', 'aal', aal)::text, true) $$;
create function pg_temp.send(p int, t text, tag text, hints jsonb default '{}', num text default null, notice text default 'kyc-v5') returns uuid
language plpgsql as $$
declare d uuid;
begin
  perform pg_temp.login(p);
  insert into storage.objects (bucket_id, name) values ('kyc', pg_temp.u(p) || '/' || t || '-' || tag || '.webp');
  insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version, created_at)
  values (pg_temp.u(p), t::core.kyc_doc_type, pg_temp.u(p) || '/' || t || '-' || tag || '.webp', notice, clock_timestamp()) returning id into d;
  perform core.kyc_save_checks(d, hints, num);
  return d;
end $$;
-- ID and selfie with good phone checks.
create function pg_temp.pair(p int, tag text, id_more jsonb default '{}') returns void language sql as $$
  select pg_temp.send(p, 'government_id', tag, '{"v":1,"sharp":true,"bright":true,"face":true,"name":"match","adult":true}'::jsonb || id_more, 'B12345670' || lpad(p::text, 2, '0'));
  select pg_temp.send(p, 'selfie', tag, '{"v":1,"live":{"oval":true,"closer":true,"turn":true}}');
$$;
-- What the Edge Function does.
create function pg_temp.face(p int, score numeric, more jsonb default '{}') returns text language sql as $$
  select core.kyc_save_face_check(pg_temp.u(p), (t ->> 'id_doc')::uuid, (t ->> 'selfie_doc')::uuid,
    jsonb_build_object('score', score, 'same', 0.8, 'id_face', true, 'selfie_face', true, 'turned', true,
      'face_follows', true, 'eyes_follow', false) || more) from core.kyc_face_task(pg_temp.u(p)) t where t is not null $$;
create function pg_temp.why(p int) returns text language sql as $$
  select array_to_string(reasons, ',') from kyc_private.face_checks where user_id = pg_temp.u(p) order by created_at desc limit 1 $$;
create function pg_temp.state(p int) returns text language plpgsql as $$
begin perform pg_temp.login(p); return core.my_identity() ->> 'state'; end $$;
create function pg_temp.back(p int) returns text language sql as $$
  select string_agg(doc_type::text, ',' order by doc_type) from core.kyc_documents where user_id = pg_temp.u(p) and status = 'rejected' $$;
create function pg_temp.dev(os text, was text, app text) returns jsonb language sql as $$
  select jsonb_build_object('device', jsonb_build_object('os', os, 'real', was::boolean, 'app', app)) $$;
create function pg_temp.line(p int) returns text language plpgsql as $$
begin
  perform pg_temp.login(90, 'aal2');
  return (select concat_ws('|', e ->> 'v', e ->> 'os', e ->> 'app', e ->> 'r') from jsonb_array_elements(core.kyc_review_queue()) c,
    jsonb_array_elements(c -> 'face' -> 'table') e where c ->> 'user_id' = pg_temp.u(p)::text and e ->> 'k' = 'phone');
end $$;

insert into auth.users (id, phone, raw_user_meta_data)
select pg_temp.u(k), '6391789000' || lpad(k::text, 2, '0'), '{}' from unnest(array[1,2,3,4,5,6,7,8,9,10,11,12,90]) k;
update core.profiles set role = 'super_admin' where id = pg_temp.u(90);
delete from core.account_roles where user_id = pg_temp.u(90);

-- 1) What the answer means.
select is((select string_agg(kyc_private.phone_state(d), ' ' order by o) from unnest(array[
  pg_temp.dev('android', 'true', 'store'), pg_temp.dev('android', 'true', 'test'), pg_temp.dev('ios', 'true', 'ours'),
  pg_temp.dev('android', 'false', null), pg_temp.dev('android', 'true', 'other'), pg_temp.dev('ios', 'true', null),
  pg_temp.dev('android', null, null), pg_temp.dev('web', null, null), '{}']) with ordinality x(d, o)),
  'ok ok ok not_real other_app app_unknown no_answer web old_app', 'one word for each answer');

-- 2) Only watching: nothing changes for anybody.
select pg_temp.pair(1, 'a');
select is(pg_temp.face(1, 0.9, pg_temp.dev('android', 'false', null)), 'pass', 'watching: not a real phone still passes');
select is(pg_temp.line(1), 'not_real|android|info', 'but staff see it');
select pg_temp.pair(2, 'a');
select is(pg_temp.face(2, 0.9), 'pass', 'an app that does not ask passes too');

-- 3) A must: only a real phone with our app passes.
select pg_temp.login(90, 'aal2');
select lives_ok('select core.admin_save_kyc_auto(true, 50000, 1, true, 0.5, 0.25, 3, false, true)', 'the switch is on');
select lives_ok('select core.admin_save_kyc_auto(true, 50000, 1, true, 0.5, 0.25, 3, false)', 'an older web page does not turn it off');
select is((select need_phone from core.kyc_auto_settings), true, 'still on');
select is(core.cod_level(pg_temp.u(1)), 'limited', 'who passed before keeps it');
select pg_temp.pair(3, 'a');
select is(pg_temp.face(3, 0.9, pg_temp.dev('android', 'true', 'test')), 'pass', 'a real phone passes');
select pg_temp.pair(4, 'a');
select is(pg_temp.face(4, 0.9, pg_temp.dev('android', 'false', null)) || ':' || pg_temp.why(4), 'staff:phone', 'an emulator waits for staff');
select is(pg_temp.line(4), 'not_real|android|staff', 'the table says why');
select pg_temp.pair(5, 'a');
select is(pg_temp.face(5, 0.9, pg_temp.dev('web', null, null)) || ':' || pg_temp.why(5), 'staff:phone', 'a browser too');
-- No Apple team id yet: an iPhone is not held back.
select pg_temp.pair(11, 'a');
select is(pg_temp.face(11, 0.9, '{"device":{"os":"ios","real":null,"app":null,"why":"not_supported","setup":false}}'), 'pass', 'an iPhone passes while Apple is not set up');
select pg_temp.pair(12, 'a');
select is(pg_temp.face(12, 0.9, '{"device":{"os":"ios","real":null,"app":null,"why":"not_supported"}}') || ':' || pg_temp.why(12), 'staff:phone', 'after the set-up it counts');
update core.kyc_auto_settings set need_phone = false where id;

-- 4) The person mends it alone.
select pg_temp.pair(6, 'a', '{"sharp":false}');
select is(pg_temp.face(6, 0.45) || ':' || pg_temp.why(6) || ':' || pg_temp.back(6), 'reject:photo:government_id', 'a blurry ID photo goes back, the selfie stays');
select ok((select review_note like '%blurry%' from core.kyc_documents where user_id = pg_temp.u(6) and status = 'rejected'), 'with what to do');
select is(pg_temp.state(6), 'todo', 'and the app asks for a new one');
select pg_temp.send(6, 'government_id', 'b', '{"v":1,"sharp":true,"bright":true,"face":true,"name":"match","adult":true}', 'B1234567006');
select is(pg_temp.face(6, 0.9), 'pass', 'the new photo passes with the same selfie');
select pg_temp.pair(7, 'a');
select is(pg_temp.face(7, 0.9, '{"turned":false}') || ':' || pg_temp.why(7) || ':' || pg_temp.back(7), 'reject:steps:selfie', 'no turned head: only the selfie goes back');
select pg_temp.pair(8, 'a', '{"expired":true,"bright":false}');
select is(pg_temp.face(8, 0.9) || ':' || pg_temp.why(8), 'reject:expired,photo', 'both reasons are kept');
select ok((select review_note like '%expired%' from core.kyc_documents where user_id = pg_temp.u(8) and status = 'rejected'), 'and the person reads the one that matters');

-- 5) But staff get what is critical, also together with a bad photo.
select pg_temp.send(9, 'government_id', 'a', '{"v":1,"sharp":false,"bright":true,"name":"match","adult":true}', 'B1234567006');
select pg_temp.send(9, 'selfie', 'a', '{"v":1,"live":{"oval":true,"closer":true,"turn":true}}');
select ok(pg_temp.face(9, 0.9) = 'staff' and pg_temp.why(9) like '%id_used%', 'the ID number of another account');
select pg_temp.send(10, 'government_id', 'a', '{}');
select pg_temp.send(10, 'selfie', 'a', '{"v":1,"live":{"oval":true,"closer":true,"turn":true}}');
select is(pg_temp.face(10, 0.9) || ':' || pg_temp.why(10), 'staff:photo,name,age,id_unread', 'a photo that nobody checked is not called blurry');
-- After three tries a person decides.
select pg_temp.pair(8, 'b', '{"sharp":false}');
select is(pg_temp.face(8, 0.9), 'reject', 'second');
select pg_temp.pair(8, 'c', '{"sharp":false}');
select is(pg_temp.face(8, 0.9), 'reject', 'third');
select pg_temp.pair(8, 'd', '{"sharp":false}');
select is(pg_temp.face(8, 0.9) || ':' || pg_temp.why(8), 'staff:photo,tries', 'then staff');

-- 6) The new notice, and rights.
select is((select count(*)::int from core.kyc_documents where user_id = pg_temp.u(1) and notice_version = 'kyc-v5' and status = 'submitted'), 2, 'kyc-v5 is accepted and not called old');
select ok(not has_function_privilege('authenticated', 'kyc_private.phone_state(jsonb)', 'execute')
  and not has_function_privilege('anon', 'core.admin_save_kyc_auto(boolean, int, int, boolean, numeric, numeric, int, boolean, boolean)', 'execute'), 'nobody else may call these');
select * from finish();
rollback;
