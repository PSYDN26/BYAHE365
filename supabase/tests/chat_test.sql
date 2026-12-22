-- pgTAP: order chat windows (D23/D28), deposit proof, reports, system messages.
begin;
-- Smart service areas: these tests are about other rules, so orders do not wait for an online rider.
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(11);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', '639173330001', '{}'),
  ('00000000-0000-0000-0000-0000000000d2', '639173330002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000000d3', '639173330003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000000d4', '639173330004', '{}');
update core.account_roles set status = 'active' where user_id in (
  '00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000d3');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-00000000c0d1', '00000000-0000-0000-0000-0000000000d2', 'live', 'Store D',
  '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-00000000e0d1', '00000000-0000-0000-0000-0000000000d1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '');
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos, delivery_fee_centavos,
  rider_pay_centavos, deposit_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
values ('00000000-0000-0000-0000-0000000000f1', 'food', 'awaiting_deposit', '00000000-0000-0000-0000-0000000000d1',
  '00000000-0000-0000-0000-00000000c0d1', '00000000-0000-0000-0000-00000000e0d1', 200000, 4900, 3920, 100000, 104900,
  'a', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)');
insert into food.order_events (order_id, to_status, actor_id, actor)
values ('00000000-0000-0000-0000-0000000000f1', 'awaiting_deposit', '00000000-0000-0000-0000-0000000000d1', 'customer');
select is((select count(*)::int from food.order_messages where kind = 'system'), 1, 'status change posts a system message');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}';
select lives_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', 'Hello po')$$, 'customer can write');
select lives_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', null,
  '00000000-0000-0000-0000-0000000000f1/receipt.webp', 'deposit_proof')$$, 'customer sends deposit proof');
select throws_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', null, 'other/receipt.webp')$$,
  '22023', 'bad_photo', 'photo must be in the order folder');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d2","role":"authenticated"}';
select lives_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', 'Salamat, received')$$, 'merchant (FOH) can write before pick-up');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d4","role":"authenticated"}';
select throws_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', 'hi')$$, '42501', 'chat_closed', 'stranger cannot write');
select is((select count(*)::int from food.order_messages), 0, 'stranger cannot read');

-- After pick-up: merchant hands off to the rider.
reset role;
update food.orders set status = 'picked_up', rider_id = '00000000-0000-0000-0000-0000000000d3' where id = '00000000-0000-0000-0000-0000000000f1';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d2","role":"authenticated"}';
select throws_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', 'late')$$, '42501', 'chat_closed', 'merchant read-only after pick-up');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d3","role":"authenticated"}';
select lives_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', 'Malapit na po')$$, 'rider can write after pick-up');

-- After delivery: read-only, but reports still work.
reset role;
update food.orders set status = 'delivered' where id = '00000000-0000-0000-0000-0000000000f1';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}';
select throws_ok($$select food.send_message('00000000-0000-0000-0000-0000000000f1', 'thanks')$$, '42501', 'chat_closed', 'read-only after delivery');
select lives_ok($$select food.report_order_chat('00000000-0000-0000-0000-0000000000f1', 'Rude words')$$, 'report after delivery works');

select * from finish();
rollback;
