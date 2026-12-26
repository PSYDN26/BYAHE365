-- pgTAP: uploads as real signed-in users (BUG-001/002 regression).
-- Inserts into storage.objects run every INSERT policy, so one policy that
-- users cannot evaluate breaks all buckets.
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(8);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000005a1', '639174440001', '{}'),
  ('00000000-0000-0000-0000-0000000005a2', '639174440002', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000005a3', '639174440003', '{}'),
  ('00000000-0000-0000-0000-0000000005a4', '639174440004', '{"signup_as":"merchant"}');
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-0000000005a4';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000005c1', '00000000-0000-0000-0000-0000000005a4', 'live', 'Store S',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000005e1', '00000000-0000-0000-0000-0000000005a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '');
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos, delivery_fee_centavos,
  rider_pay_centavos, deposit_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000005f1', 'food', 'placed', '00000000-0000-0000-0000-0000000005a1',
  '00000000-0000-0000-0000-0000000005c1', '00000000-0000-0000-0000-0000000005e1', 20000, 4900, 3920, 0, 24900,
  'a', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)');

set local role authenticated;

-- Rider (pending review) sends KYC files.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005a2","role":"authenticated"}';
select lives_ok($$insert into storage.objects (bucket_id, name, owner_id)
  values ('kyc', '00000000-0000-0000-0000-0000000005a2/drivers_license-1.webp', '00000000-0000-0000-0000-0000000005a2')$$,
  'rider uploads a KYC file');
select lives_ok($$insert into core.kyc_documents (doc_type, storage_path, notice_version)
  values ('drivers_license', '00000000-0000-0000-0000-0000000005a2/drivers_license-1.webp', 'kyc-v1')$$,
  'rider records the KYC document');
select throws_ok($$insert into storage.objects (bucket_id, name, owner_id)
  values ('kyc', '00000000-0000-0000-0000-0000000005a1/selfie-1.webp', '00000000-0000-0000-0000-0000000005a2')$$,
  '42501', null, 'rider cannot upload into another user''s folder');
select throws_ok($$insert into storage.objects (bucket_id, name, owner_id)
  values ('kyc', '00000000-0000-0000-0000-0000000005a2/business_permit-1.webp', '00000000-0000-0000-0000-0000000005a2')$$,
  '42501', null, 'rider cannot upload a merchant-only document');

-- Customer sends KYC and a chat photo on their own order.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005a1","role":"authenticated"}';
select lives_ok($$insert into storage.objects (bucket_id, name, owner_id)
  values ('kyc', '00000000-0000-0000-0000-0000000005a1/government_id-1.jpg', '00000000-0000-0000-0000-0000000005a1')$$,
  'customer uploads a KYC file');
select lives_ok($$insert into storage.objects (bucket_id, name, owner_id)
  values ('chat', '00000000-0000-0000-0000-0000000005f1/proof-1.webp', '00000000-0000-0000-0000-0000000005a1')$$,
  'customer uploads a chat photo on their own order');

-- Someone else cannot post into that order's chat folder.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000005a3","role":"authenticated"}';
select throws_ok($$insert into storage.objects (bucket_id, name, owner_id)
  values ('chat', '00000000-0000-0000-0000-0000000005f1/proof-2.webp', '00000000-0000-0000-0000-0000000005a3')$$,
  '42501', null, 'stranger cannot upload into an order chat');
select throws_ok($$select food.chat_actor('00000000-0000-0000-0000-0000000005a3', o) from food.orders o limit 1$$,
  '42501', null, 'chat_actor stays private');

select * from finish();
rollback;
