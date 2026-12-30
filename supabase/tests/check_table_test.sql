-- pgTAP: B365-085, the standard table of checks and the exact ID number reason.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(16);

create function pg_temp.u(k int) returns uuid language sql immutable as
  $$ select ('00000000-0000-0000-0000-0000000085' || lpad(k::text, 2, '0'))::uuid $$;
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
create function pg_temp.check(p int, tag text, num text, score numeric, more jsonb default '{}') returns text language plpgsql as $$
begin
  perform pg_temp.send(p, 'government_id', tag, '{"v":1,"sharp":true,"bright":true,"face":true,"name":"match","adult":true}', num);
  perform pg_temp.send(p, 'selfie', tag, '{"v":1,"live":{"oval":true,"closer":true,"turn":true}}');
  return (select core.kyc_save_face_check(pg_temp.u(p), (t ->> 'id_doc')::uuid, (t ->> 'selfie_doc')::uuid,
    jsonb_build_object('score', score, 'same', 0.8, 'id_face', true, 'selfie_face', true, 'turned', true,
      'face_follows', true, 'color_face', 0.2, 'eyes_follow', false) || more) from core.kyc_face_task(pg_temp.u(p)) t);
end $$;
create function pg_temp.why(p int) returns text language sql as $$
  select array_to_string(reasons, ',') from kyc_private.face_checks where user_id = pg_temp.u(p) order by created_at desc, id limit 1 $$;
create function pg_temp.tab(p int) returns jsonb language plpgsql as $$
begin
  perform pg_temp.login(90, 'aal2');
  return (select c -> 'face' -> 'table' from jsonb_array_elements(core.kyc_review_queue()) c where c ->> 'user_id' = pg_temp.u(p)::text);
end $$;
create function pg_temp.line(p int, what text) returns text language sql as $$
  select concat_ws('|', e ->> 'v', e ->> 'need', e ->> 'r') from jsonb_array_elements(pg_temp.tab(p)) e where e ->> 'k' = what $$;

insert into auth.users (id, phone, raw_user_meta_data)
select pg_temp.u(k), '6391785000' || lpad(k::text, 2, '0'), '{}' from unnest(array[1,2,3,4,90]) k;
update core.profiles set role = 'super_admin' where id = pg_temp.u(90);
delete from core.account_roles where user_id = pg_temp.u(90);

-- 1) All good, but the phone did not read the ID number.
select is(pg_temp.check(1, 'a', null, 0.53, '{"id_closer":0.497,"id_color":0.508}') || ':' || pg_temp.why(1), 'staff:id_unread', 'the reason says: not read');
select is(jsonb_array_length(pg_temp.tab(1)), 19, 'one row for each check');
select is(pg_temp.line(1, 'score'), '0.53|0.50|pass', 'score, limit, result');
select is(pg_temp.line(1, 'score_more'), '[0.50, 0.51]|info', 'the other pictures are for information');
select is(pg_temp.line(1, 'id_number'), 'unread|staff', 'the ID number waits for staff');
select is(pg_temp.line(1, 'color_eyes'), '0.05|info', 'eye color not seen is not held against the person');
select is(pg_temp.line(1, 'expired'), 'info', 'no expiry date is fine');
select is((select count(*)::int from jsonb_array_elements(pg_temp.tab(1)) e where e ->> 'r' in ('staff', 'fail')), 1, 'only the real reason stands out');

-- 2) The number of another account.
select is(pg_temp.check(2, 'a', 'D1234567890', 0.3) || ':' || pg_temp.why(2), 'staff:score', 'a number that nobody else has');
select is(pg_temp.check(3, 'a', 'D1234567890', 0.8) || ':' || pg_temp.why(3), 'staff:id_used', 'the reason says: used');
select is(pg_temp.line(3, 'id_number'), 'used|fail', 'and the table too');
select is(pg_temp.line(2, 'score'), '0.30|0.50|staff', 'a middle score is for staff');

-- 3) Three failed tries, then staff.
select is((select string_agg(pg_temp.check(4, k::text, 'D1234567894', 0.1), ',' order by k) from generate_series(1, 4) k), 'reject,reject,reject,staff', 'the fourth goes to staff');
select is(pg_temp.line(4, 'tries') || ' ' || pg_temp.line(4, 'score'), '3|3|staff 0.10|0.50|fail', 'the table says why');

-- 4) Nobody else reads it.
select pg_temp.login(1);
set local role authenticated;
select throws_ok('select core.kyc_review_queue()', '42501', null, 'a customer can not read the table');
select throws_ok($$ select kyc_private.id_number_state(gen_random_uuid()) $$, '42501', null, 'nor ask about ID numbers');
reset role;
select * from finish();
rollback;
