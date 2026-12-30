-- pgTAP: B365-083, the staff reason decides who checks the next paper (D57).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(16);

create function pg_temp.u(k int) returns uuid language sql immutable as
  $$ select ('00000000-0000-0000-0000-0000000083' || lpad(k::text, 2, '0'))::uuid $$;
create function pg_temp.login(k int, aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated', 'aal', aal)::text, true) $$;
create function pg_temp.send(p int, t text, tag text, hints jsonb, num text default null) returns void
language plpgsql as $$
declare d uuid;
begin
  perform pg_temp.login(p);
  insert into storage.objects (bucket_id, name) values ('kyc', pg_temp.u(p) || '/' || t || '-' || tag || '.webp');
  insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version, created_at)
  values (pg_temp.u(p), t::core.kyc_doc_type, pg_temp.u(p) || '/' || t || '-' || tag || '.webp', 'kyc-v4', clock_timestamp()) returning id into d;
  perform core.kyc_save_checks(d, hints, num);
end $$;
create function pg_temp.id(p int, tag text) returns void language sql as $$
  select pg_temp.send(p, 'government_id', tag, '{"v":1,"sharp":true,"bright":true,"face":true,"name":"match","adult":true}', 'C12345670' || lpad(p::text, 2, '0')) $$;
create function pg_temp.selfie(p int, tag text) returns void language sql as $$
  select pg_temp.send(p, 'selfie', tag, '{"v":1,"live":{"oval":true,"closer":true,"turn":true}}') $$;
create function pg_temp.face(p int, score numeric) returns text language sql as $$
  select core.kyc_save_face_check(pg_temp.u(p), (t ->> 'id_doc')::uuid, (t ->> 'selfie_doc')::uuid,
    jsonb_build_object('score', score, 'same', 0.8, 'id_face', true, 'selfie_face', true, 'turned', true, 'face_follows', true))
  from core.kyc_face_task(pg_temp.u(p)) t where t is not null $$;
create function pg_temp.why(p int) returns text language sql as $$
  select array_to_string(reasons, ',') from kyc_private.face_checks where user_id = pg_temp.u(p) order by created_at desc limit 1 $$;
-- Staff send back every new paper of type t (all when null) with one code.
create function pg_temp.back(p int, t text, code text) returns void language plpgsql as $$
declare
  docs uuid[]; note jsonb; codes jsonb;
begin
  perform pg_temp.login(90, 'aal2');
  select array_agg((d ->> 'id')::uuid),
    coalesce(jsonb_object_agg(d ->> 'id', 'Please send it again') filter (where t is null or d ->> 'type' = t), '{}'),
    jsonb_object_agg(d ->> 'id', code) filter (where code is not null and (t is null or d ->> 'type' = t))
  into docs, note, codes
  from jsonb_array_elements(core.kyc_review_queue()) c, jsonb_array_elements(c -> 'documents') d
  where c ->> 'user_id' = pg_temp.u(p)::text;
  perform core.review_kyc_person(pg_temp.u(p), docs, note, true, false, false, codes);
end $$;

insert into auth.users (id, phone, raw_user_meta_data)
select pg_temp.u(k), '6391783000' || lpad(k::text, 2, '0'), '{}' from unnest(array[1,2,3,4,5,6,90]) k;
update core.profiles set role = 'super_admin' where id = pg_temp.u(90);
delete from core.account_roles where user_id = pg_temp.u(90);

-- Every person first gets a middle score and staff look.
select pg_temp.id(k, 'a'), pg_temp.selfie(k, 'a') from generate_series(1, 6) k;
select is((select string_agg(pg_temp.face(k, 0.4), ',') from generate_series(1, 6) k), 'staff,staff,staff,staff,staff,staff', 'all wait for staff');

-- 1) Photo problem on the ID: only a new ID, and the system may pass it.
select pg_temp.back(1, 'government_id', 'photo');
select is((select string_agg(doc_type || ' ' || status, ',' order by doc_type) from core.kyc_documents where user_id = pg_temp.u(1)), 'government_id rejected,selfie approved', 'only the ID goes back');
select pg_temp.id(1, 'b');
select is(pg_temp.face(1, 0.8), 'pass', 'a clear new photo passes by itself');
select is(core.cod_level(pg_temp.u(1)), 'limited', 'cash orders are on, with the limit');

-- 2) Wrong paper, both back: the same normal checks still count.
select pg_temp.back(2, null, 'wrong_paper');
select pg_temp.id(2, 'b'), pg_temp.selfie(2, 'b');
select is(pg_temp.face(2, 0.45) || ':' || pg_temp.why(2), 'staff:score', 'a middle score still waits for staff');
select pg_temp.selfie(2, 'c');
select is(pg_temp.face(2, 0.8), 'pass', 'a high one passes');

-- 3) Suspicious: always staff.
select pg_temp.back(3, 'government_id', 'suspicious');
select pg_temp.id(3, 'b');
select is(pg_temp.face(3, 0.95) || ':' || pg_temp.why(3), 'staff:sent_back', 'a suspicious paper is never passed by the system');
select pg_temp.login(3);
set local role authenticated;
select throws_ok('select * from kyc_private.send_backs', '42501', null, 'the person can not read the code');
select ok(not exists (select 1 from core.kyc_documents d where to_jsonb(d.review_note)::text ilike '%suspicious%'), 'and does not see it in the feedback');
reset role;

-- 4) No code (an old review, or a staff page not yet reloaded).
select pg_temp.back(4, 'government_id', null);
select pg_temp.id(4, 'b');
select is(pg_temp.face(4, 0.95), 'staff', 'without a code a person looks');

-- 5) Failed tries count together, and stop the pass too.
select pg_temp.back(5, null, 'photo');
select is(kyc_private.failed_tries(pg_temp.u(5)), 1, 'two photos in one review are one try');
select pg_temp.id(5, 'b'), pg_temp.selfie(5, 'b');
select pg_temp.face(5, 0.1);
select pg_temp.id(5, 'c'), pg_temp.selfie(5, 'c');
select pg_temp.face(5, 0.1);
select is(kyc_private.failed_tries(pg_temp.u(5)), 3, 'staff and system tries together');
select pg_temp.id(5, 'd'), pg_temp.selfie(5, 'd');
select is(pg_temp.face(5, 0.9) || ':' || pg_temp.why(5), 'staff:tries', 'after three, a high score waits for staff');

-- 6) Rights and bad input.
select throws_ok($$select pg_temp.back(6, 'government_id', 'whatever')$$, '22023', 'bad_reason', 'only the codes of the list');
select is((select count(*)::int from core.kyc_documents where user_id = pg_temp.u(6) and status = 'submitted'), 2, 'then nothing was saved');
select pg_temp.login(6);
set local role authenticated;
select throws_ok($$select kyc_private.save_send_backs('00000000-0000-0000-0000-000000008306', '{}')$$, '42501', 'kyc_reviewer_required', 'only reviewers');
reset role;
select * from finish();
rollback;
