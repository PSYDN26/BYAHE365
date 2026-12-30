-- pgTAP: B365-078, verify the person once for all roles.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(29);

create function pg_temp.u(k int) returns uuid language sql immutable as
  $$ select ('00000000-0000-0000-0000-0000000078' || lpad(k::text, 2, '0'))::uuid $$;
-- Sends papers as the owner would (rows and files).
create function pg_temp.send(p int, tag text, variadic types text[]) returns void language sql as $$
  insert into storage.objects (bucket_id, name) select 'kyc', pg_temp.u(p) || '/' || t || '-' || tag || '.webp' from unnest(types) t;
  insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version, created_at)
  select pg_temp.u(p), t::core.kyc_doc_type, pg_temp.u(p) || '/' || t || '-' || tag || '.webp', 'kyc-v4', clock_timestamp()
  from unnest(types) t;
$$;
create function pg_temp.kase(p int) returns jsonb language sql as
  $$ select c from jsonb_array_elements(core.kyc_review_queue()) c where c ->> 'user_id' = pg_temp.u(p)::text $$;
create function pg_temp.types(p int) returns text language sql as
  $$ select string_agg(d ->> 'type', ',') from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d $$;
create function pg_temp.docs(p int) returns uuid[] language sql as
  $$ select array_agg((d ->> 'id')::uuid) from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d $$;
create function pg_temp.back(p int, t text, why text) returns jsonb language sql as
  $$ select jsonb_build_object(d ->> 'id', why) from jsonb_array_elements(pg_temp.kase(p) -> 'documents') d where d ->> 'type' = t $$;
create function pg_temp.st(p int, r text) returns text language sql security definer as
  $$ select status::text from core.account_roles where user_id = pg_temp.u(p) and role::text = r $$;
create function pg_temp.paper(p int, t text) returns text language sql security definer as
  $$ select status || coalesce(':' || review_note, '') from core.kyc_documents
     where user_id = pg_temp.u(p) and doc_type::text = t order by created_at desc limit 1 $$;

insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(1), '639177800001', '{"signup_as":"delivery_rider"}'),
  (pg_temp.u(2), '639177800002', '{"signup_as":"merchant"}'),
  (pg_temp.u(3), '639177800003', '{"signup_as":"merchant"}'),
  (pg_temp.u(9), '639177800009', '{}');
update core.profiles set role = 'admin_manager' where id = pg_temp.u(9);
delete from core.account_roles where user_id = pg_temp.u(9);
insert into core.account_roles (user_id, role, status) values
  (pg_temp.u(1), 'customer', 'active'), (pg_temp.u(1), 'merchant', 'pending_review');

-- 1) One number with three roles: one review, shared papers one time.
select pg_temp.send(1, 'a', 'government_id', 'selfie', 'drivers_license', 'vehicle_or_cr', 'nbi_clearance');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000007809","role":"authenticated","aal":"aal2"}';
select is((select count(*)::int from jsonb_array_elements(core.kyc_review_queue()) c where c ->> 'user_id' = pg_temp.u(1)::text), 1, 'one review per person');
select is(jsonb_array_length(pg_temp.kase(1) -> 'documents'), 5, 'each paper is listed one time');
select is(pg_temp.kase(1) -> 'roles', '["customer", "delivery_rider"]'::jsonb, 'names the complete roles, not the store role');
select is(pg_temp.kase(1) -> 'compare', 'null'::jsonb, 'nothing old to compare');

-- 2) Only the bad paper goes back.
select throws_ok($$select core.review_kyc_person(pg_temp.u(1), pg_temp.docs(1), '{"00000000-0000-0000-0000-000000000000":"x"}', true, true, true)$$,
  '40001', 'kyc_case_changed', 'cannot send back a paper that is not in the review');
select throws_ok($$select core.review_kyc_person(pg_temp.u(1), pg_temp.docs(1), pg_temp.back(1, 'nbi_clearance', 'Blurry'), true, false, false)$$,
  '23514', 'kyc_checks_required', 'ID and selfie still need the face check');
select lives_ok($$select core.review_kyc_person(pg_temp.u(1), pg_temp.docs(1), pg_temp.back(1, 'nbi_clearance', 'Blurry'), true, true, true)$$,
  'sends back the NBI clearance only');
select is(pg_temp.paper(1, 'nbi_clearance'), 'rejected:Blurry', 'the bad paper has its reason');
select is(pg_temp.paper(1, 'drivers_license'), 'approved', 'a good paper stays approved');
select is(pg_temp.st(1, 'delivery_rider'), 'pending_review', 'the rider role waits for the last paper');
select ok(pg_temp.kase(1) is null, 'nothing to review until it is sent again');
reset role;
select ok(core.kyc_approved_for(pg_temp.u(1), 'customer'), 'already verified as a customer');
select pg_temp.send(1, 'b', 'nbi_clearance');
set local role authenticated;
select is(pg_temp.types(1), 'nbi_clearance', 'the next review has only the new paper');
select lives_ok($$select core.review_kyc_person(pg_temp.u(1), pg_temp.docs(1), '{}', true, false, false)$$, 'no second face check');
select is(pg_temp.st(1, 'delivery_rider') || ',' || pg_temp.st(1, 'merchant'), 'active,pending_review', 'rider is active, the store role is not');
reset role;

-- 3) A store with an ID approved under the old rule sends its selfie.
select pg_temp.send(2, 'a', 'government_id', 'business_permit', 'dti_or_sec', 'bir_2303');
update core.kyc_documents set status = 'approved', reviewer_id = pg_temp.u(9), reviewed_at = now() where user_id = pg_temp.u(2);
set local role authenticated;
select is((select count(*)::int from storage.objects where bucket_id = 'kyc' and name like pg_temp.u(2) || '/%'), 0, 'approved files stay closed to staff');
reset role;
select pg_temp.send(2, 'a', 'selfie');
set local role authenticated;
select is(pg_temp.types(2), 'selfie', 'only the selfie is new');
select is(pg_temp.kase(2) -> 'compare' ->> 'type', 'government_id', 'staff also get the approved ID');
select is((select string_agg(split_part(name, '/', 2), ',' order by name) from storage.objects
  where bucket_id = 'kyc' and name like pg_temp.u(2) || '/%'), 'government_id-a.webp,selfie-a.webp', 'they can open the ID and the selfie, not the business papers');
select throws_ok($$select core.review_kyc_person(pg_temp.u(2), pg_temp.docs(2), '{}', true, false, false)$$,
  '23514', 'kyc_checks_required', 'the selfie must be compared for a store too');
select lives_ok($$select core.review_kyc_person(pg_temp.u(2), pg_temp.docs(2), '{}', true, true, true)$$, 'approved after the comparison');
select is(pg_temp.st(2, 'merchant'), 'active', 'the store role is active');
reset role;

-- 4) A bad selfie: the ID is kept, and the face check waits for the new selfie.
select pg_temp.send(3, 'a', 'government_id', 'selfie', 'business_permit', 'dti_or_sec', 'bir_2303');
set local role authenticated;
select lives_ok($$select core.review_kyc_person(pg_temp.u(3), pg_temp.docs(3), pg_temp.back(3, 'selfie', 'Too dark'), true, false, false)$$,
  'no face check while the selfie goes back');
reset role;
select pg_temp.send(3, 'b', 'selfie');
set local role authenticated;
select throws_ok($$select core.review_kyc_person(pg_temp.u(3), pg_temp.docs(3), '{}', true, false, true)$$,
  '23514', 'kyc_checks_required', 'the new selfie needs the face check');
select is((select count(*)::int from core.kyc_review_queue() q, jsonb_array_elements(q) c where c ->> 'user_id' = pg_temp.u(3)::text and c -> 'compare' ->> 'type' = 'government_id'),
  1, 'with the approved ID beside it');
reset role;

-- 5) A store approved before this rule stays active and can send its selfie.
insert into auth.users (id, phone, raw_user_meta_data) values (pg_temp.u(4), '639177800004', '{"signup_as":"merchant"}');
select pg_temp.send(4, 'a', 'government_id', 'business_permit', 'dti_or_sec', 'bir_2303');
update core.kyc_documents set status = 'approved', reviewer_id = pg_temp.u(9), reviewed_at = now() where user_id = pg_temp.u(4);
update core.account_roles set status = 'active' where user_id = pg_temp.u(4);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000007804","role":"authenticated"}';
select lives_ok($$insert into storage.objects (bucket_id, name) values ('kyc', '00000000-0000-0000-0000-000000007804/selfie-a.webp')$$, 'an active store uploads the missing selfie');
select lives_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version) values ('selfie', '00000000-0000-0000-0000-000000007804/selfie-a.webp', 'kyc-v4')$$, 'and sends it');
select throws_ok($$insert into storage.objects (bucket_id, name) values ('kyc', '00000000-0000-0000-0000-000000007804/business_permit-b.webp')$$, '42501', null, 'an approved paper cannot be replaced');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000007809","role":"authenticated","aal":"aal2"}';
select is(pg_temp.types(4) || ',' || pg_temp.st(4, 'merchant'), 'selfie,active', 'staff see it and the store stays active');
reset role;
select * from finish();
rollback;
