-- pgTAP: B365-031 rider cash-on-hand limit and remittance.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(13);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f901', '639175700001', '{}'),                            -- customer
  ('00000000-0000-0000-0000-00000000f902', '639175700002', '{"signup_as":"delivery_rider"}'), -- rider
  ('00000000-0000-0000-0000-00000000f904', '639175700004', '{}');                            -- csr
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-00000000f902';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-00000000f904';
delete from core.account_roles where user_id = '00000000-0000-0000-0000-00000000f904';
update core.dispatch_settings set rider_cash_limit_centavos = 100000 where id;
insert into food.rider_presence (rider_id, online, position, seen_at)
values ('00000000-0000-0000-0000-00000000f902', true, 'SRID=4326;POINT(121.18 13.41)', now())
on conflict (rider_id) do update set online = true, position = excluded.position, seen_at = now();
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
select ('00000000-0000-0000-0000-0000000f9a0' || n)::uuid, '00000000-0000-0000-0000-00000000f901', 'express',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'express'), ''
from generate_series(1, 4) n;
set local session_replication_role = replica;
-- Two delivered cash orders: owed = (80000-3900) + (40000-3900) = 112200.
insert into food.orders (id, service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
  cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, parcel_size, payer, recipient_phone, rider_id)
select ('00000000-0000-0000-0000-0000000f9b0' || n)::uuid, 'express', s::food.order_status,
  '00000000-0000-0000-0000-00000000f901', ('00000000-0000-0000-0000-0000000f9a0' || n)::uuid, 4900, 3900, cash,
  'Office', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)', 'small', 'sender',
  '+639175700009', rider::uuid
from (values (1, 'delivered', 80000, '00000000-0000-0000-0000-00000000f902'),
             (2, 'delivered', 40000, '00000000-0000-0000-0000-00000000f902'),
             (3, 'placed', 4900, null),   -- cash job in the pool
             (4, 'placed', 0, null))      -- prepaid job in the pool
  as v(n, s, cash, rider);
set local session_replication_role = origin;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f902","role":"authenticated"}';
select is((food.my_cash() ->> 'owed_centavos')::int, 112200, 'owed = cash collected minus rider pay');
select is((food.my_cash() ->> 'limit_centavos')::int, 100000, 'limit comes from dispatch settings');
select is((select array_agg(cash_due_centavos order by cash_due_centavos) from food.rider_pool()), array[0],
  'over the limit: only the job with no cash shows');
select throws_ok($$select food.admin_record_remittance('00000000-0000-0000-0000-00000000f902', 1000, 'x')$$,
  '42501', 'not_allowed', 'a rider cannot record their own remittance');
select throws_ok($$select core.admin_set_rider_cash_limit(200000)$$, '42501', 'not_allowed', 'riders cannot change the limit');
reset role;
select is(food.rider_grab('00000000-0000-0000-0000-00000000f902', gen_random_uuid(),
  '00000000-0000-0000-0000-0000000f9b03') -> 'body' ->> 'code', 'cash_limit', 'grabbing a cash job is refused');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f904","role":"authenticated"}';
select is((select owed_centavos from food.admin_rider_cash() where rider_id = '00000000-0000-0000-0000-00000000f902'),
  112200, 'staff see what the rider owes');
select throws_ok($$select food.admin_assign_rider('00000000-0000-0000-0000-0000000f9b03', '00000000-0000-0000-0000-00000000f902', 'Need rider')$$,
  '22023', 'rider_cash_limit', 'staff cannot give a cash job to a rider over the limit');
select throws_ok($$select food.admin_record_remittance('00000000-0000-0000-0000-00000000f902', 200000, null)$$,
  '22023', 'more_than_owed', 'cannot record more than owed');
select throws_ok($$select food.admin_record_remittance('00000000-0000-0000-0000-00000000f902', 0, null)$$,
  '22023', 'bad_amount', 'amount must be positive');
select is(food.admin_record_remittance('00000000-0000-0000-0000-00000000f902', 100000, 'Office counter'), 12200,
  'CSR records PHP 1,000; PHP 122 left');
reset role;
select ok(exists (select 1 from core.audit_log where action = 'rider.remittance'), 'remittance is audited');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f902","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 2, 'under the limit again: cash jobs show');

select * from finish();
rollback;
