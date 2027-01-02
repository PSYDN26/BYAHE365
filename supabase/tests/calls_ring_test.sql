-- pgTAP: B365-066 calls ring at once and end as a missed call.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(14);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000fe01', '639176200001', '{}'),
  ('00000000-0000-0000-0000-00000000fe02', '639176200002', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-00000000fe03', '639176200003', '{"signup_as":"merchant"}');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000fea01', '00000000-0000-0000-0000-00000000fe03', 'live', 'Ring Grill',
  '1705205051', 'Rizal St', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000feb01', '00000000-0000-0000-0000-00000000fe01', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'food'), '');
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, store_id, quote_id, items_total_centavos,
  delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, rider_id)
values ('00000000-0000-0000-0000-0000000fec01', 'food', 'picked_up', '00000000-0000-0000-0000-00000000fe01',
  '00000000-0000-0000-0000-0000000fea01', '00000000-0000-0000-0000-0000000feb01', 20000, 4900, 3900, 24900,
  'Ring Grill', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)',
  '00000000-0000-0000-0000-00000000fe02');
set local session_replication_role = origin;

create temp view alerts as select data, title, channel from core.notification_outbox
  where user_id = '00000000-0000-0000-0000-00000000fe01' and data ->> 'type' in ('call', 'call_missed');

select has_trigger('core', 'notification_outbox', 'notification_outbox_send_now', 'alerts are sent at once');

-- The rider calls the customer.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fe02","role":"authenticated"}';
create temp table c1 as select food.start_call('00000000-0000-0000-0000-0000000fec01', 'customer') as id;
reset role;
select is((select data ->> 'caller' from alerts), 'rider', 'the alert says the rider calls');
select is((select data ->> 'to_app' from alerts), 'customer', 'it rings in the Customer app');
select ok((select (data ->> 'expires_at')::bigint / 1000.0 - extract(epoch from now()) from alerts) between 44 and 46,
  'ringing ends after 45 s');

-- The rider hangs up before the customer answers.
set local role authenticated;
select is(food.end_call((select id from c1)), 'missed', 'hanging up while it rings = missed');
reset role;
select results_eq('select title, channel from alerts', $$values ('Missed call', 'default')$$,
  'one missed call alert replaces the incoming one');
select ok((select not data ? 'decline_token' from alerts), 'the missed call has no token');

-- Decline from the lock screen, without a sign-in.
set local role authenticated;
create temp table c2 as select food.start_call('00000000-0000-0000-0000-0000000fec01', 'customer') as id;
reset role;
create temp table t2 as select decline_token as token from food.calls where id = (select id from c2);
grant select on c2, t2 to anon;
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
select lives_ok($$select food.decline_call((select id from c2), gen_random_uuid())$$, 'a wrong token does nothing');
reset role;
select is((select status from food.calls where id = (select id from c2)), 'ringing', 'the call still rings');
set local role anon;
select lives_ok($$select food.decline_call((select id from c2), (select token from t2))$$, 'the right token declines');
select throws_ok($$select count(*) from food.calls$$, '42501', null, 'guests cannot read calls');
reset role;
select is((select status from food.calls where id = (select id from c2)), 'declined', 'the call is declined');

-- The caller lost the connection: the timer ends it.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000fe02","role":"authenticated"}';
create temp table c3 as select food.start_call('00000000-0000-0000-0000-0000000fec01', 'customer') as id;
reset role;
update food.calls set created_at = now() - interval '50 seconds' where id = (select id from c3);
select food.expire_calls();
select is((select status from food.calls where id = (select id from c3)), 'missed', 'no answer in 45 s = missed');
select is((select count(*)::int from alerts where data ->> 'type' = 'call_missed'), 2, 'the customer is told');

select * from finish();
rollback;
