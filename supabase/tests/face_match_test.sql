-- pgTAP: B365-082, KYC first with a face match score (D56).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(57);

create function pg_temp.u(k int) returns uuid language sql immutable as
  $$ select ('00000000-0000-0000-0000-0000000082' || lpad(k::text, 2, '0'))::uuid $$;
create function pg_temp.login(k int, aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated', 'aal', aal)::text, true) $$;
create function pg_temp.send(p int, t text, tag text, hints jsonb default '{}', num text default null, notice text default 'kyc-v4') returns uuid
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
create function pg_temp.may(p int) returns text language plpgsql as $$
begin perform pg_temp.login(p); return (select string_agg(t::text, ',' order by t) from unnest(kyc_private.my_kyc_doc_types()) t); end $$;
create function pg_temp.kase(p int) returns jsonb language sql as
  $$ select c from jsonb_array_elements(core.kyc_review_queue()) c where c ->> 'user_id' = pg_temp.u(p)::text $$;
create function pg_temp.types(p int) returns text language sql as
  $$ select string_agg(d ->> 'type', ',') from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d $$;
create function pg_temp.docs(p int) returns uuid[] language sql as
  $$ select array_agg((d ->> 'id')::uuid) from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d $$;

insert into auth.users (id, phone, raw_user_meta_data)
select pg_temp.u(k), '6391782000' || lpad(k::text, 2, '0'), '{}' from generate_series(1, 12) k;
insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(20), '639178200020', '{"signup_as":"delivery_rider"}'),
  (pg_temp.u(21), '639178200021', '{"signup_as":"merchant"}'),
  (pg_temp.u(90), '639178200090', '{}');
update core.profiles set role = 'super_admin' where id = pg_temp.u(90);
delete from core.account_roles where user_id = pg_temp.u(90);

-- 1) A high score passes.
select is(pg_temp.state(1), 'todo', 'nothing sent yet');
select pg_temp.pair(1, 'a');
select is(pg_temp.state(1) || ',' || core.cod_level(pg_temp.u(1)), 'checking,none', 'the phone checks alone pass nobody');
select is(pg_temp.face(1, 0.50), 'pass', 'the pass score is enough');
select is(pg_temp.state(1) || ',' || core.cod_level(pg_temp.u(1)), 'passed,limited', 'cash orders are on, with the limit');
select ok(core.kyc_face_task(pg_temp.u(1)) is null, 'the same two photos are not compared again');

-- 2) The middle goes to staff.
select pg_temp.pair(2, 'a');
select is(pg_temp.face(2, 0.49) || ':' || pg_temp.why(2), 'staff:score', 'just under the pass score');
select is(pg_temp.state(2), 'staff', 'the app says that staff look at it');
select pg_temp.pair(3, 'a');
select is(pg_temp.face(3, 0.25), 'staff', 'the reject score itself is still for staff');

-- 3) A high score with something doubtful goes to staff too.
select pg_temp.pair(4, 'a');
select is(pg_temp.face(4, 0.9, '{"face_follows":false}') || ':' || pg_temp.why(4), 'reject:no_colors', 'the screen color was not on the face');
select is((select string_agg(doc_type || ' ' || status, ',' order by doc_type) from core.kyc_documents where user_id = pg_temp.u(4)), 'government_id submitted,selfie rejected', 'only the selfie goes back');
select ok((select review_note like '%do the color step%' from core.kyc_documents where user_id = pg_temp.u(4) and doc_type = 'selfie'), 'and says what to do');
-- The person can not do the color test: staff, and only after a video call.
select pg_temp.send(4, 'selfie', 'b', '{"v":1,"live":{"oval":true,"closer":true,"turn":true,"staff":true}}');
select is(pg_temp.face(4, 0.9, '{"face_follows":false}') || ':' || pg_temp.why(4), 'staff:asked_staff', 'asked for staff: a perfect score does not pass');
select pg_temp.login(90, 'aal2');
select is(pg_temp.kase(4) -> 'live' -> 'doubtful', 'true'::jsonb, 'staff need a video call');
select throws_ok($$select core.review_kyc_person(pg_temp.u(4), pg_temp.docs(4), '{}', true, true, false)$$, '23514', 'kyc_checks_required', 'no approval without the video call');
select lives_ok($$select core.review_kyc_person(pg_temp.u(4), pg_temp.docs(4), '{}', true, true, true)$$, 'approved after it');
select pg_temp.pair(5, 'a');
select is(pg_temp.face(5, 0.9, '{"same":0.2,"turned":false}') || ':' || pg_temp.why(5), 'staff:same,steps', 'the live pictures show two people, and no turned head');
select pg_temp.pair(6, 'a', '{"name":"no","expired":true}');
select is(pg_temp.face(6, 0.9) || ':' || pg_temp.why(6), 'reject:expired', 'an expired ID goes back at once');
select pg_temp.pair(6, 'b', '{"name":"no"}');
select is(pg_temp.face(6, 0.9) || ':' || pg_temp.why(6), 'staff:name', 'another name is for staff');

-- 4) A low score goes back, with a reason, and the person tries again.
select pg_temp.pair(7, 'a');
select is(pg_temp.face(7, 0.24), 'reject', 'under the reject score');
select is((select count(*)::int from core.kyc_documents where user_id = pg_temp.u(7) and status = 'rejected' and reviewer_id is null and review_note is not null), 2, 'both photos go back with a reason');
select is(pg_temp.state(7), 'todo', 'the person can send them again');
select ok(pg_temp.may(7) like '%government_id%selfie%', 'and may upload them');
select pg_temp.pair(7, 'b');
select is(pg_temp.face(7, 0.8), 'pass', 'the second try can pass');
select is(core.cod_level(pg_temp.u(7)), 'limited', 'an automatic no is not held against the person');

-- No face on a photo: only that photo goes back.
select pg_temp.pair(8, 'a');
select is(pg_temp.face(8, null, '{"id_face":false}') || ':' || pg_temp.why(8), 'reject:no_face_id', 'no face on the ID');
select is((select string_agg(doc_type || ' ' || status, ',' order by doc_type) from core.kyc_documents where user_id = pg_temp.u(8)), 'government_id rejected,selfie submitted', 'the selfie stays');
select pg_temp.send(8, 'government_id', 'b', '{}');
select is(pg_temp.face(8, 0.1), 'reject', 'second time');
select pg_temp.pair(8, 'c');
select is(pg_temp.face(8, 0.1), 'reject', 'third time');
select pg_temp.pair(8, 'd');
select is(pg_temp.face(8, 0.1) || ':' || pg_temp.why(8), 'staff:mismatch,tries', 'then a person decides: nobody is locked out');
select is(pg_temp.state(8), 'staff', 'and the app says so');

-- 5) Switched off: nothing passes and nothing goes back by itself.
update core.kyc_auto_settings set enabled = false where id;
select pg_temp.pair(9, 'a');
select is(pg_temp.face(9, 0.1), 'staff', 'a low score waits for staff');
select pg_temp.pair(10, 'a');
select is(pg_temp.face(10, 0.9) || ':' || pg_temp.why(10), 'staff:off', 'a high score too');
update core.kyc_auto_settings set enabled = true, need_eyes = true where id;
select pg_temp.pair(11, 'a');
select is(pg_temp.face(11, 0.9), 'staff', 'the setting can also ask for the color in the eyes');
update core.kyc_auto_settings set need_eyes = false where id;

-- 6) Consent and rights.
select pg_temp.send(12, 'government_id', 'a', '{}', null, 'kyc-v3');
-- A selfie from an old app goes back at once (B365-084), also an old store's missing one.
select pg_temp.login(12);
insert into storage.objects (bucket_id, name) values ('kyc', pg_temp.u(12) || '/selfie-a.webp');
set local role authenticated;
select lives_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version)
  values ('selfie', '00000000-0000-0000-0000-000000008212/selfie-a.webp', 'kyc-v2')$$, 'the old app gets no upload error');
reset role;
select is((select status || ',' || (review_note like '%Update the Byahe365 app%') || ',' || (reviewer_id is null) from core.kyc_documents
  where user_id = pg_temp.u(12) and doc_type = 'selfie'), 'rejected,true,true', 'the system sends it back with what to do');
select is(pg_temp.state(12), 'todo', 'the person must take the live selfie');
select ok(core.kyc_face_task(pg_temp.u(12)) is null and not exists (select 1 from kyc_private.case_documents(pg_temp.u(12))), 'staff do not get it');
select pg_temp.send(12, 'selfie', 'b', '{"v":1,"live":{"oval":true,"closer":true,"turn":true}}');
select is(pg_temp.state(12), 'checking', 'the selfie of the new app goes to the face check, with the ID sent before');
select ok(not has_function_privilege('authenticated', 'core.kyc_save_face_check(uuid, uuid, uuid, jsonb)', 'execute')
  and not has_function_privilege('authenticated', 'core.kyc_face_task(uuid)', 'execute')
  and not has_function_privilege('anon', 'core.my_identity()', 'execute'), 'a user cannot send a score');
select ok(not has_table_privilege('authenticated', 'kyc_private.face_checks', 'select'), 'or read one');
select pg_temp.login(1);
set local role authenticated;
select is((select count(*)::int from storage.buckets where id = 'kyc-engine') + (select count(*)::int from storage.objects where bucket_id = 'kyc-engine'), 0, 'the model files are closed');
reset role;

-- 7) A rider: gate 1 first, then the other papers.
select is(pg_temp.may(20), 'government_id,selfie', 'a new rider can only send the ID and the selfie');
set local role authenticated;
select throws_ok($$insert into storage.objects (bucket_id, name) values ('kyc', '00000000-0000-0000-0000-000000008220/nbi_clearance-a.webp')$$, '42501', null, 'the server refuses other papers before that');
reset role;
select pg_temp.pair(20, 'a');
select is(pg_temp.face(20, 0.4), 'staff', 'not sure: staff');
select is(pg_temp.may(20), 'government_id,selfie', 'the papers stay closed while staff look');
select pg_temp.login(90, 'aal2');
set local role authenticated;
select is(pg_temp.types(20), 'government_id,selfie', 'staff get the ID and selfie alone');
select is(pg_temp.kase(20) -> 'live', '{"rider": false, "doubtful": false}'::jsonb, 'no video call yet');
select is(pg_temp.kase(20) -> 'face' ->> 'score', '0.40', 'with the score');
select lives_ok($$select core.review_kyc_person(pg_temp.u(20), pg_temp.docs(20), '{}', true, true, false)$$, 'staff approve the person');
reset role;
select is((select status::text from core.account_roles where user_id = pg_temp.u(20)), 'pending_review', 'the rider role still waits for the papers');
select is(pg_temp.state(20) || ':' || pg_temp.may(20), 'approved:government_id,selfie,drivers_license,vehicle_or_cr,nbi_clearance', 'which can be sent now');

-- 8) A store that passes by itself goes straight to its papers; a person checks all of it.
select pg_temp.pair(21, 'a');
select is(pg_temp.face(21, 0.7), 'pass', 'the store owner passes');
select ok(pg_temp.may(21) like '%business_permit%', 'and can send the store papers at once');
select pg_temp.login(90, 'aal2');
set local role authenticated;
select ok(pg_temp.kase(21) is null, 'nothing for staff yet');
reset role;
select pg_temp.send(21, t, 'a') from unnest(array['business_permit', 'dti_or_sec', 'bir_2303']) t;
select pg_temp.login(90, 'aal2');
set local role authenticated;
select is(jsonb_array_length(pg_temp.kase(21) -> 'documents'), 5, 'then staff see the papers with the ID and selfie');
select is((select status::text from core.account_roles where user_id = pg_temp.u(21)), 'pending_review', 'the store is not active by itself');
-- People who wait for staff come before those who already passed.
select ok((select min(o) from jsonb_array_elements(core.kyc_review_queue()) with ordinality q(c, o) where c ->> 'user_id' = pg_temp.u(1)::text)
  > (select max(o) from jsonb_array_elements(core.kyc_review_queue()) with ordinality q(c, o) where c ->> 'user_id' = pg_temp.u(11)::text), 'the ones who wait come first');
reset role;
select * from finish();
rollback;
