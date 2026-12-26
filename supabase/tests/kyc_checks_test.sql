-- pgTAP: free KYC checks (Dec 22 2026). Hints only; keyed hash of the ID
-- number; duplicates only across different accounts; kyc-v2 consent.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(16);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000c101', '639175551101', '{}'),
  ('00000000-0000-0000-0000-00000000c102', '639175551102', '{}'),
  ('00000000-0000-0000-0000-00000000c103', '639175551103', '{}');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-00000000c103';
delete from core.account_roles where user_id = '00000000-0000-0000-0000-00000000c103';

insert into storage.objects (bucket_id, name) values
  ('kyc', '00000000-0000-0000-0000-00000000c101/government_id-a.webp'),
  ('kyc', '00000000-0000-0000-0000-00000000c101/selfie-a.webp'),
  ('kyc', '00000000-0000-0000-0000-00000000c102/government_id-b.webp'),
  ('kyc', '00000000-0000-0000-0000-00000000c102/selfie-b.webp');

-- 1) Owners insert with the new consent version.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000c101","role":"authenticated"}';
select lives_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version) values
  ('government_id', '00000000-0000-0000-0000-00000000c101/government_id-a.webp', 'kyc-v2'),
  ('selfie', '00000000-0000-0000-0000-00000000c101/selfie-a.webp', 'kyc-v2')$$, 'kyc-v2 consent is accepted');
select throws_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version) values
  ('selfie', '00000000-0000-0000-0000-00000000c101/selfie-a.webp', 'kyc-v9')$$, '42501', null, 'unknown consent version is refused');

-- 2) Save the phone's hints and the ID number.
select lives_ok($$select core.kyc_save_checks(
  (select id from core.kyc_documents where storage_path like '%government_id-a.webp'),
  '{"sharp":true,"bright":true,"face":true,"name":"match","adult":true,"expired":false}', 'N01-23-456789')$$,
  'owner saves hints');
select throws_ok($$select core.kyc_save_checks(
  (select id from core.kyc_documents where storage_path like '%government_id-a.webp'), '[1,2]', null)$$,
  '22023', 'bad_hints', 'hints must be an object');
select throws_ok($$select kyc_private.doc_hints(gen_random_uuid())$$, '42501', null, 'apps cannot read hints directly');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000c102","role":"authenticated"}';
select throws_ok($$select core.kyc_save_checks(
  (select id from core.kyc_documents d where d.storage_path like '%government_id-a.webp'), '{}', null)$$,
  'P0002', 'not_found', 'cannot save hints on another user''s document');
insert into core.kyc_documents (doc_type, storage_path, notice_version) values
  ('government_id', '00000000-0000-0000-0000-00000000c102/government_id-b.webp', 'kyc-v2'),
  ('selfie', '00000000-0000-0000-0000-00000000c102/selfie-b.webp', 'kyc-v2');
-- Same number, other spacing: still the same ID.
select lives_ok($$select core.kyc_save_checks(
  (select id from core.kyc_documents where storage_path like '%government_id-b.webp'), '{"sharp":false}', 'n01 23 456789')$$,
  'second account saves the same number');
reset role;

-- 3) Stored safely: no plain number, only a hash and the last 4.
select is((select count(*)::int from kyc_private.doc_checks where id_hash is not null), 2, 'both numbers hashed');
select is((select count(distinct id_hash)::int from kyc_private.doc_checks), 1, 'same number, same hash');
select ok(not exists (select 1 from kyc_private.doc_checks where hints::text like '%456789%'), 'number not in hints');
select is((select id_last4 from kyc_private.doc_checks limit 1), '6789', 'last 4 kept for staff');
select ok(not has_table_privilege('authenticated', 'kyc_private.id_hash_key', 'select'), 'hash key is not readable');

-- 4) Reviewer sees hints and the duplicate.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000c103","role":"authenticated","aal":"aal2"}';
select is((select d -> 'checks' -> 'duplicates' from jsonb_array_elements(core.kyc_review_queue()) c,
    jsonb_array_elements(c -> 'documents') d
  where c ->> 'user_id' = '00000000-0000-0000-0000-00000000c101' and d ->> 'type' = 'government_id'),
  jsonb_build_array((select public_id from core.profiles where id = '00000000-0000-0000-0000-00000000c102')),
  'review queue names the other account with the same ID');
select is((select d -> 'checks' ->> 'name' from jsonb_array_elements(core.kyc_review_queue()) c,
    jsonb_array_elements(c -> 'documents') d
  where c ->> 'user_id' = '00000000-0000-0000-0000-00000000c101' and d ->> 'type' = 'government_id'),
  'match', 'review queue shows the phone hints');

-- 5) Staff type the number from the photo: it replaces the phone reading.
select is(core.kyc_check_id_number(
  (select id from core.kyc_documents where storage_path like '%government_id-b.webp'), 'P1234567A') -> 'duplicates',
  '[]'::jsonb, 'a different number has no duplicate');
reset role;
select is((select id_source from kyc_private.doc_checks c join core.kyc_documents d on d.id = c.doc_id
  where d.storage_path like '%government_id-b.webp'), 'staff', 'staff number is kept');

select * from finish();
rollback;
