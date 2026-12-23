-- pgTAP: waiting page ads/infomercials and application status.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(21);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000ab01', '639177770001', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-00000000ab02', '639177770002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-00000000ab03', '639177770003', '{}'),
  ('00000000-0000-0000-0000-00000000ab04', '639177770004', '{}'),
  ('00000000-0000-0000-0000-00000000ab05', '639177770005', '{}');
delete from core.account_roles where user_id in ('00000000-0000-0000-0000-00000000ab04', '00000000-0000-0000-0000-00000000ab05');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-00000000ab04';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-00000000ab05';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-00000000cab2', '00000000-0000-0000-0000-00000000ab02', 'pending_review',
  'Bagong Tindahan', '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version, status, review_note) values
  ('00000000-0000-0000-0000-00000000ab01', 'government_id', '00000000-0000-0000-0000-00000000ab01/government_id-t.webp', 'kyc-v1', 'rejected', 'Blurry photo');

set local role authenticated;
-- Staff 2+ manage promos; CSR cannot.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab05","role":"authenticated"}';
select throws_ok($$insert into core.promos (kind, title, photo_path) values ('ad', 'Promo', 'promo/00000000-0000-0000-0000-000000000001.webp')$$,
  '42501', null, 'CSR cannot add ads');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab04","role":"authenticated"}';
select lives_ok($$insert into core.promos (id, kind, title, body, photo_path, sort) values
  ('00000000-0000-0000-0000-00000000aa01', 'ad', 'Helmet sale', 'Riders get 10% off', 'promo/00000000-0000-0000-0000-000000000001.webp', 1)$$,
  'manager adds an ad for every area');
select lives_ok($$insert into core.promos (id, kind, title, video_url, area_id, audience) values
  ('00000000-0000-0000-0000-00000000aa02', 'infomercial', 'How Byahe365 works', 'https://www.youtube.com/watch?v=abc123XYZ',
   (select id from core.service_areas where is_active order by id limit 1), array['merchant']::core.app_role[])$$,
  'manager adds a local infomercial for merchants');
select throws_ok($$insert into core.promos (kind, title, video_url) values ('infomercial', 'Bad link', 'https://evil.example.com/v.mp4')$$,
  '23514', null, 'only YouTube/Facebook/Vimeo/TikTok links');
select throws_ok($$insert into core.promos (kind, title) values ('ad', 'No picture')$$,
  '23514', null, 'an ad needs a picture');
select throws_ok($$insert into core.promos (kind, title, video_url, audience) values ('infomercial', 'Customers', 'https://youtu.be/abc', array['customer']::core.app_role[])$$,
  '23514', null, 'audience is riders and merchants only');
insert into core.promos (kind, title, photo_path, is_active) values ('ad', 'Old', 'promo/00000000-0000-0000-0000-000000000002.webp', false);
insert into core.promos (kind, title, photo_path, ends_at, starts_at) values ('ad', 'Ended', 'promo/00000000-0000-0000-0000-000000000003.webp', now() - interval '1 day', now() - interval '2 days');

-- Pending merchant: local infomercial (store area) first, then the ad.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab02","role":"authenticated"}';
select is((select array_agg(title order by local desc) from core.waiting_promos('merchant')),
  array['How Byahe365 works', 'Helmet sale'], 'merchant sees the local infomercial first, no inactive or ended items');
select is((select count(*)::int from core.promos), 0, 'partners cannot read the table directly');
select is(core.my_application('merchant') -> 'store' ->> 'name', 'Bagong Tindahan', 'merchant application shows the store');
select is(core.my_application('merchant') ->> 'status', 'pending_review', 'merchant application is pending');

-- Pending rider: no point -> only items for every area; merchant-only item hidden.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab01","role":"authenticated"}';
select is((select array_agg(title) from core.waiting_promos('delivery_rider')), array['Helmet sale'], 'rider sees the all-areas ad');
select is((select count(*)::int from core.waiting_promos('delivery_rider', 13.4115, 121.1803)), 1, 'merchant-only infomercial stays hidden from riders');
select is(jsonb_array_length(core.my_application('delivery_rider') -> 'required'), 5, 'rider sees 5 required documents');
select is(core.my_application('delivery_rider') -> 'documents' -> 0 ->> 'note', 'Blurry photo', 'rider sees the reject reason');

-- Not waiting: customers and approved partners get nothing.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab03","role":"authenticated"}';
select throws_ok($$select * from core.waiting_promos('delivery_rider')$$, '42501', 'not_waiting', 'customers without an application see no promos');
reset role;
select is((select count(*)::int from core.audit_log where action like 'promo.%'), 4, 'every promo change is audited');

-- Partners page (Dec 23): staff see document status without MFA, not the rows.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab05","role":"authenticated"}';
select is((select count(*)::int from core.kyc_documents), 0, 'CSR still cannot read KYC rows directly');
select is(core.admin_application('00000000-0000-0000-0000-00000000ab01', 'delivery_rider') #>> '{documents,0,status}',
  'rejected', 'CSR sees the rider''s document status');
select ok(not (core.admin_application('00000000-0000-0000-0000-00000000ab01', 'delivery_rider')::text like '%storage_path%'
  or core.admin_application('00000000-0000-0000-0000-00000000ab01', 'delivery_rider')::text like '%.webp%'),
  'no file paths in the staff view');
select throws_ok($$select core.admin_application('00000000-0000-0000-0000-00000000ab03', 'merchant')$$,
  'P0002', 'no_application', 'no application = clear error');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000ab03","role":"authenticated"}';
select throws_ok($$select core.admin_application('00000000-0000-0000-0000-00000000ab01', 'delivery_rider')$$,
  '42501', 'staff_only', 'customers cannot read others'' applications');
reset role;

select * from finish();
rollback;
