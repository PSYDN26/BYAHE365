-- Synthetic applicant and reviewer; transaction is rolled back.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(16);
select is(core.kyc_required_documents('customer')::text,'{government_id,selfie}','customer ID and selfie');
select is(core.kyc_required_documents('merchant')::text,'{government_id,business_permit,dti_or_sec,bir_2303}','merchant document only');
select is(cardinality(core.kyc_required_documents('delivery_rider')),5,'rider evidence unchanged');

insert into auth.users(id,phone,raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000e1','639170000021','{}'),
 ('00000000-0000-0000-0000-0000000000e2','639170000022','{}'),
 ('00000000-0000-0000-0000-0000000000e3','639170000023','{}');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000000e2';
insert into storage.objects(bucket_id,name) values
 ('kyc','00000000-0000-0000-0000-0000000000e1/government_id-test.webp'),
 ('kyc','00000000-0000-0000-0000-0000000000e1/selfie-test.webp');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated","aal":"aal1"}';
select is(core.my_cod_eligible(),false,'unverified user cannot COD');
select lives_ok($$insert into core.kyc_documents(doc_type,storage_path,notice_version)
 values ('government_id','00000000-0000-0000-0000-0000000000e1/government_id-test.webp','kyc-v1'),
 ('selfie','00000000-0000-0000-0000-0000000000e1/selfie-test.webp','kyc-v1')$$,'customer submits ID and selfie');
select is(core.my_cod_eligible(),false,'submission alone does not enable COD');
select throws_ok($$select core.kyc_review_queue()$$,'42501','kyc_reviewer_required','applicant denied review queue');
select throws_ok($$update core.kyc_documents set status='approved'$$,'42501',null,'cannot self-approve');
reset role;
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e3","role":"authenticated","aal":"aal2"}';
select throws_ok($$select core.kyc_review_queue()$$,'42501','kyc_reviewer_required','other customer denied review queue even with MFA');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated","aal":"aal1"}';
select throws_ok($$select core.kyc_review_queue()$$,'42501','kyc_reviewer_required','reviewer requires MFA');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated","aal":"aal2"}';
select is(jsonb_array_length(core.kyc_review_queue()),1,'MFA reviewer sees complete synthetic case');
select throws_ok($$select core.review_kyc_case(
 '00000000-0000-0000-0000-0000000000e1','customer',array[]::uuid[],true,true,true,true,'')$$,
 '40001','kyc_case_changed','review must bind exact evidence IDs');
select throws_ok($$select core.review_kyc_case(
 '00000000-0000-0000-0000-0000000000e1','customer',
 array(select (x->>'id')::uuid from jsonb_array_elements(core.kyc_review_queue()->0->'documents') x),
 true,true,false,true,'')$$,'23514','kyc_checks_required','face comparison required');
select throws_ok($$select core.review_kyc_case(
 '00000000-0000-0000-0000-0000000000e1','customer',
 array(select (x->>'id')::uuid from jsonb_array_elements(core.kyc_review_queue()->0->'documents') x),
 true,true,true,false,'')$$,'23514','kyc_checks_required','live check required');
-- Testing the human attestations with a synthetic case: no actual person is approved.
select lives_ok($$select core.review_kyc_case(
 '00000000-0000-0000-0000-0000000000e1','customer',
 array(select (x->>'id')::uuid from jsonb_array_elements(core.kyc_review_queue()->0->'documents') x),
 true,true,true,true,'')$$,'authorized synthetic review with required attestations');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated","aal":"aal1"}';
select is(core.my_cod_eligible(),true,'completed review enables COD');
reset role;
select * from finish();
rollback;
