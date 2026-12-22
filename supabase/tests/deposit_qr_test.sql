-- pgTAP: D27 deposit QR (upload, review, who can see it).
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(16);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000008a1', '639173360001', '{}'),                        -- customer
  ('00000000-0000-0000-0000-0000000008a2', '639173360002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000008a3', '639173360003', '{"signup_as":"merchant"}'),  -- other merchant
  ('00000000-0000-0000-0000-0000000008a4', '639173360004', '{}'),                        -- manager
  ('00000000-0000-0000-0000-0000000008a5', '639173360005', '{}');                        -- other customer
update core.account_roles set status = 'active' where user_id in ('00000000-0000-0000-0000-0000000008a2', '00000000-0000-0000-0000-0000000008a3');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000008a4';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-0000000008a2', 'live', 'QR Store',
   '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)'),
  ('00000000-0000-0000-0000-0000000008c2', '00000000-0000-0000-0000-0000000008a3', 'live', 'Other Store',
   '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000008e1', '00000000-0000-0000-0000-0000000008a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '');
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos, delivery_fee_centavos,
  rider_pay_centavos, deposit_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000008f1', 'food', 'awaiting_deposit', '00000000-0000-0000-0000-0000000008a1',
  '00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-0000000008e1', 200000, 4900, 3920, 100000, 104900,
  'a', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)');

set local role authenticated;
-- Merchant uploads into own folder only.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a2","role":"authenticated"}';
select lives_ok($$insert into storage.objects (bucket_id, name, owner) values
  ('deposit-qr', '00000000-0000-0000-0000-0000000008c1/qr-1.webp', '00000000-0000-0000-0000-0000000008a2')$$,
  'owner uploads the QR picture');
select throws_ok($$insert into storage.objects (bucket_id, name) values
  ('deposit-qr', '00000000-0000-0000-0000-0000000008c2/qr-1.webp')$$,
  '42501', null, 'cannot upload into another store');
select throws_ok($$select food.submit_deposit_qr('00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-0000000008c1/qr-9.webp', 'Juan Dela Cruz')$$,
  '22023', 'bad_photo', 'picture must exist');
select lives_ok($$select food.submit_deposit_qr('00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-0000000008c1/qr-1.webp', 'Juan Dela Cruz')$$,
  'owner submits the QR');
select is((select status::text from food.deposit_qrs where store_id = '00000000-0000-0000-0000-0000000008c1'), 'pending', 'new QR waits for review');

-- Customer cannot see a pending QR.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a1","role":"authenticated"}';
select is((select count(*)::int from food.deposit_qr_for_order('00000000-0000-0000-0000-0000000008f1')), 0, 'pending QR is hidden from customers');
select is((select count(*)::int from storage.objects where bucket_id = 'deposit-qr'), 0, 'customer cannot read the pending picture');
select throws_ok($$select food.admin_review_deposit_qr('00000000-0000-0000-0000-0000000008c1', true)$$,
  '42501', 'not_allowed', 'customers cannot review');

-- Manager reviews.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a4","role":"authenticated"}';
select throws_ok($$select food.admin_review_deposit_qr('00000000-0000-0000-0000-0000000008c1', false, '')$$,
  '23514', 'note_needed', 'rejecting needs a reason');
select lives_ok($$select food.admin_review_deposit_qr('00000000-0000-0000-0000-0000000008c1', true)$$, 'manager approves');

-- Now the customer of the waiting order sees it; another customer does not.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a1","role":"authenticated"}';
select is((select account_name from food.deposit_qr_for_order('00000000-0000-0000-0000-0000000008f1')), 'Juan Dela Cruz', 'customer sees the approved QR');
select is((select count(*)::int from storage.objects where bucket_id = 'deposit-qr'), 1, 'customer can read the approved picture');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a5","role":"authenticated"}';
select is((select count(*)::int from food.deposit_qr_for_order('00000000-0000-0000-0000-0000000008f1')), 0, 'other customers see nothing');
select is((select count(*)::int from storage.objects where bucket_id = 'deposit-qr'), 0, 'other customers cannot read the picture');

-- A new account name goes back to pending.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008a2","role":"authenticated"}';
select lives_ok($$select food.submit_deposit_qr('00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-0000000008c1/qr-1.webp', 'Maria Dela Cruz')$$,
  'owner changes the account name');
reset role;
select is((select status::text from food.deposit_qrs where store_id = '00000000-0000-0000-0000-0000000008c1'), 'pending', 'a change needs review again');

select * from finish();
rollback;
