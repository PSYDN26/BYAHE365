-- pgTAP: PSGC, saved addresses, profile edit, KYC rules.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(13);

select is((select count(*)::int from core.psgc where level = 'barangay' and in_service), 426, 'all barangays of Oriental Mindoro are in service');

-- Uses the seeded Oriental Mindoro PSGC rows.
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', '639170000011', '{}'),
  ('00000000-0000-0000-0000-0000000000d2', '639170000012', '{"signup_as":"delivery_rider"}');

-- Synthetic storage metadata; no real ID file or identity data.
insert into storage.objects(bucket_id,name)
values ('kyc','00000000-0000-0000-0000-0000000000d2/government_id-test.webp');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}';

select lives_ok($$insert into core.addresses (barangay_code, street, is_default) values ('1705205051', 'Rizal St. 12', true)$$, 'owner adds address');
select throws_ok($$insert into core.addresses (barangay_code, street) values ('1705205000', 'Rizal St. 13')$$, '23514', null, 'city code is not a barangay');
select lives_ok($$insert into core.addresses (barangay_code, street, is_default) values ('1705205051', 'Del Pilar 3', true)$$, 'second default');
select is((select count(*)::int from core.addresses where is_default), 1, 'only one default address');
select throws_ok($$insert into core.addresses (user_id, barangay_code, street) values ('00000000-0000-0000-0000-0000000000d2', '1705205051', 'Hack St.')$$, '42501', null, 'cannot add address for someone else');
select lives_ok($$select core.update_my_profile('  Maria  ')$$, 'owner edits name');
update core.addresses set location = 'SRID=4326;POINT(121.1803 13.4115)' where street = 'Rizal St. 12';
select is((select round(lat::numeric, 4) || ',' || round(lng::numeric, 4) from core.addresses where street = 'Rizal St. 12'), '13.4115,121.1803', 'pin gives lat/lng columns');
select throws_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version) values ('drivers_license', '00000000-0000-0000-0000-0000000000d1/drivers_license-test.webp','kyc-v1')$$, '42501', null, 'customers cannot upload rider documents');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d2","role":"authenticated"}';
select is((select count(*)::int from core.addresses), 0, 'rider cannot see customer addresses');
select lives_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version) values ('government_id', '00000000-0000-0000-0000-0000000000d2/government_id-test.webp','kyc-v1')$$, 'pending rider uploads KYC');
select throws_ok($$insert into core.kyc_documents (doc_type, storage_path, status) values ('selfie', '00000000-0000-0000-0000-0000000000d2/s.webp', 'approved')$$, '42501', null, 'rider cannot self-approve');
reset role;

select is((select display_name from core.profiles where id = '00000000-0000-0000-0000-0000000000d1'), 'Maria', 'name trimmed and saved');

select * from finish();
rollback;
