-- pgTAP: staff levels, partner approval needs documents, store approval, audit.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(10);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a9', '639175550001', '{}'),                            -- manager
  ('00000000-0000-0000-0000-0000000000b9', '639175550002', '{}'),                            -- csr
  ('00000000-0000-0000-0000-0000000000c9', '639175550003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000000d9', '639175550004', '{"signup_as":"merchant"}');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000000a9';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000000b9';
insert into core.kyc_documents (id, user_id, doc_type, storage_path) values
  ('00000000-0000-0000-0000-00000000aa01', '00000000-0000-0000-0000-0000000000c9', 'government_id', '00000000-0000-0000-0000-0000000000c9/id.webp'),
  ('00000000-0000-0000-0000-00000000aa02', '00000000-0000-0000-0000-0000000000c9', 'selfie', '00000000-0000-0000-0000-0000000000c9/s.webp'),
  ('00000000-0000-0000-0000-00000000aa03', '00000000-0000-0000-0000-0000000000c9', 'drivers_license', '00000000-0000-0000-0000-0000000000c9/dl.webp'),
  ('00000000-0000-0000-0000-00000000aa04', '00000000-0000-0000-0000-0000000000c9', 'vehicle_or_cr', '00000000-0000-0000-0000-0000000000c9/cr.webp'),
  ('00000000-0000-0000-0000-00000000aa05', '00000000-0000-0000-0000-0000000000c9', 'nbi_clearance', '00000000-0000-0000-0000-0000000000c9/nbi.webp');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-00000000c0a9', '00000000-0000-0000-0000-0000000000d9', 'pending_review', 'Store A9',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000b9","role":"authenticated"}';
select is(core.staff_level(), 1, 'csr is level 1');
select throws_ok($$select core.admin_set_account_status('00000000-0000-0000-0000-0000000000c9', 'active')$$,
  '42501', 'not_allowed', 'csr cannot approve partners');
select is((select count(*)::int from food.stores where id = '00000000-0000-0000-0000-00000000c0a9'), 1, 'csr can see pending stores');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000a9","role":"authenticated"}';
select throws_ok($$select core.admin_set_account_status('00000000-0000-0000-0000-0000000000c9', 'active')$$,
  '23514', 'documents_missing', 'rider needs approved documents');
select throws_ok($$select core.admin_review_kyc('00000000-0000-0000-0000-00000000aa01', false, '')$$,
  '23514', 'note_needed', 'rejecting needs a reason');
select lives_ok($$select core.admin_review_kyc(id, true) from core.kyc_documents where user_id = '00000000-0000-0000-0000-0000000000c9'$$,
  'manager approves documents');
select lives_ok($$select core.admin_set_account_status('00000000-0000-0000-0000-0000000000c9', 'active')$$, 'rider approved');
select throws_ok($$select food.admin_set_store_status('00000000-0000-0000-0000-00000000c0a9', 'live')$$,
  '23514', 'owner_not_active', 'store needs an active owner');
select throws_ok($$select core.admin_set_role('00000000-0000-0000-0000-0000000000b9', 'super_admin')$$,
  '42501', 'not_allowed', 'only super admin changes roles');
reset role;
select is((select count(*)::int from core.audit_log where action like 'kyc.%' or action like 'account.%'), 6, 'every admin action is in the audit log');

select * from finish();
rollback;
