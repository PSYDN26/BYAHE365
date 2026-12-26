-- pgTAP: B365-032 merchant modes, one device per mode.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(10);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000fa01', '639175800001', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-00000000fa02', '639175800002', '{}');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000fab01', '00000000-0000-0000-0000-00000000fa01', 'live', 'Mode Test Grill',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fa02","role":"authenticated"}';
select throws_ok($$select food.claim_store_mode('pos', gen_random_uuid(), 'x')$$, '22023', 'no_store',
  'someone without a store cannot claim a mode');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fa01","role":"authenticated"}';
select is(food.claim_store_mode('pos', '00000000-0000-0000-0000-0000000fd001', 'Counter tablet') ->> 'ok', 'true',
  'the tablet takes POS');
select is(food.claim_store_mode('pos', '00000000-0000-0000-0000-0000000fd002', 'Phone') ->> 'code', 'mode_taken',
  'a second device cannot take POS');
select is(food.claim_store_mode('pos', '00000000-0000-0000-0000-0000000fd002', 'Phone') ->> 'label', 'Counter tablet',
  'it is told which device holds it');
select is(food.claim_store_mode('foh', '00000000-0000-0000-0000-0000000fd002', 'Phone') ->> 'ok', 'true',
  'the phone takes FOH');
select is(food.claim_store_mode('one_phone', '00000000-0000-0000-0000-0000000fd002', 'Phone') ->> 'ok', 'true',
  'switching mode frees the old one');
select is((select count(*)::int from food.store_devices where device_id = '00000000-0000-0000-0000-0000000fd002'), 1,
  'one device holds one mode');
select is(food.claim_store_mode('pos', '00000000-0000-0000-0000-0000000fd002', 'Phone', true) ->> 'ok', 'true',
  'the merchant can move POS to this device');
select is(food.store_mode_heartbeat('00000000-0000-0000-0000-0000000fd001'), null,
  'the old POS device learns it lost the mode');
select throws_ok($$select food.claim_store_mode('boss', gen_random_uuid(), 'x')$$, '22023', 'bad_mode',
  'unknown modes are refused');

select * from finish();
rollback;
