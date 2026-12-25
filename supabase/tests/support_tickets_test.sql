-- pgTAP: B365-027 support tickets (D29).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(14);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f501', '639175570001', '{}'),  -- customer
  ('00000000-0000-0000-0000-00000000f502', '639175570002', '{}'),  -- another customer
  ('00000000-0000-0000-0000-00000000f503', '639175570003', '{}');  -- csr
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-00000000f503';
delete from core.account_roles where user_id = '00000000-0000-0000-0000-00000000f503';
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-00000000f5a1', '00000000-0000-0000-0000-00000000f501', 'express',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs), '');
-- A finished order made directly (skips the place-order triggers).
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, quote_id, delivery_fee_centavos,
  rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff,
  parcel_size, payer, recipient_phone)
values ('00000000-0000-0000-0000-00000000f5b1', 'express', 'cancelled',
  '00000000-0000-0000-0000-00000000f501', '00000000-0000-0000-0000-00000000f5a1', 4900, 3900, 4900,
  'Office', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)',
  'small', 'sender', '+639175570009');
set local session_replication_role = origin;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f502","role":"authenticated"}';
select throws_ok($$select food.open_support_ticket('00000000-0000-0000-0000-00000000f5b1', 'deposit_refund', 'Refund please')$$,
  '42501', 'not_your_order', 'cannot file a ticket on someone else''s order');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f501","role":"authenticated"}';
select throws_ok($$select food.open_support_ticket(null, 'other', '   ')$$, '22023', 'bad_message', 'empty message refused');
create temp table t1 as select food.open_support_ticket('00000000-0000-0000-0000-00000000f5b1', 'deposit_refund', 'The store cancelled after my deposit.') as id;
select is((select status from food.support_tickets where id = (select id from t1)), 'open', 'customer files a ticket from an order');
select is(food.open_support_ticket('00000000-0000-0000-0000-00000000f5b1', 'deposit_refund', 'Any update?'), (select id from t1),
  'a second message on the same order goes into the same ticket');
select is((select count(*)::int from food.support_messages where ticket_id = (select id from t1)), 2, 'both messages kept');
select is(food.support_open_count(), 0, 'customers do not see the queue count');
select throws_ok($$select food.close_support_ticket((select id from t1), 'done')$$, '42501', 'not_allowed', 'a customer cannot close a ticket');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f502","role":"authenticated"}';
select is((select count(*)::int from food.support_tickets), 0, 'others cannot read the ticket');
select throws_ok($$select food.reply_support_ticket((select id from t1), 'hi')$$, 'P0002', 'not_found', 'others cannot reply');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f503","role":"authenticated"}';
select is(food.support_open_count(), 1, 'CSR sees one open ticket');
select lives_ok($$select food.reply_support_ticket((select id from t1), 'We are checking with the store.')$$, 'CSR answers');
select is((select status from food.support_tickets where id = (select id from t1)), 'answered', 'ticket is answered');
select lives_ok($$select food.close_support_ticket((select id from t1), 'Deposit returned by the store.')$$, 'CSR closes it');
reset role;
select ok(
  (select status from food.support_tickets where id = (select id from t1)) = 'closed'
  and (select count(*) from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000f501'
       and data ->> 'type' = 'support') = 2
  and (select count(*) from core.audit_log where target_id = (select id::text from t1)) = 2,
  'closed, customer told twice, both staff actions audited');

select * from finish();
rollback;
