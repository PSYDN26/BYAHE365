-- pgTAP: B365-030 staff assign/change a rider; late orders.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(14);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f801', '639175600001', '{}'),                            -- customer
  ('00000000-0000-0000-0000-00000000f802', '639175600002', '{"signup_as":"delivery_rider"}'), -- rider A
  ('00000000-0000-0000-0000-00000000f803', '639175600003', '{"signup_as":"delivery_rider"}'), -- rider B
  ('00000000-0000-0000-0000-00000000f804', '639175600004', '{}');                            -- csr
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-00000000f802', '00000000-0000-0000-0000-00000000f803');
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-00000000f804';
delete from core.account_roles where user_id = '00000000-0000-0000-0000-00000000f804';
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos,
  rider_pay_centavos, fare_version, polyline6)
select ('00000000-0000-0000-0000-0000000f8a0' || n)::uuid, '00000000-0000-0000-0000-00000000f801', 'express',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3900,
  (select max(version) from core.fare_configs where service = 'express'), ''
from generate_series(1, 3) n;
set local session_replication_role = replica;
insert into food.orders (id, service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
  cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, parcel_size, payer, recipient_phone, placed_at, rider_id)
values
  ('00000000-0000-0000-0000-0000000f8b01', 'express', 'placed', '00000000-0000-0000-0000-00000000f801',
   '00000000-0000-0000-0000-0000000f8a01', 4900, 3900, 4900, 'Office', 'SRID=4326;POINT(121.18 13.41)',
   'Home', 'SRID=4326;POINT(121.19 13.42)', 'small', 'sender', '+639175600009', now() - interval '20 minutes', null),
  ('00000000-0000-0000-0000-0000000f8b02', 'express', 'picked_up', '00000000-0000-0000-0000-00000000f801',
   '00000000-0000-0000-0000-0000000f8a02', 4900, 3900, 4900, 'Office', 'SRID=4326;POINT(121.18 13.41)',
   'Home', 'SRID=4326;POINT(121.19 13.42)', 'small', 'sender', '+639175600009', now() - interval '90 minutes',
   '00000000-0000-0000-0000-00000000f803');
-- B365-057: the customer is also an active rider; rider A also owns a store.
insert into core.account_roles (user_id, role, status) values
  ('00000000-0000-0000-0000-00000000f801', 'delivery_rider', 'active');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000f8c01', '00000000-0000-0000-0000-00000000f802', 'live',
   'Tindahan ni Rider A', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into food.orders (id, service, status, customer_id, store_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
  cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff) values
  ('00000000-0000-0000-0000-0000000f8b03', 'food', 'preparing', '00000000-0000-0000-0000-00000000f803',
   '00000000-0000-0000-0000-0000000f8c01', '00000000-0000-0000-0000-0000000f8a03', 4900, 3900, 4900,
   'Tindahan', 'SRID=4326;POINT(121.18 13.41)', 'Home', 'SRID=4326;POINT(121.19 13.42)');
insert into food.order_events (order_id, from_status, to_status, actor, at) values
  ('00000000-0000-0000-0000-0000000f8b01', null, 'placed', 'customer', now() - interval '20 minutes'),
  ('00000000-0000-0000-0000-0000000f8b02', 'accepted', 'picked_up', 'rider', now() - interval '60 minutes');
set local session_replication_role = origin;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f801","role":"authenticated"}';
select throws_ok($$select * from food.admin_late_orders()$$, '42501', 'not_allowed', 'customers cannot see the late list');
select throws_ok($$select food.admin_assign_rider('00000000-0000-0000-0000-0000000f8b01', '00000000-0000-0000-0000-00000000f802', 'help')$$,
  '42501', 'not_allowed', 'customers cannot assign riders');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f804","role":"authenticated"}';
select is((select reason from food.admin_late_orders() where order_id = '00000000-0000-0000-0000-0000000f8b01'),
  'No rider yet', 'a 20-minute parcel with no rider is late');
select is((select reason from food.admin_late_orders() where order_id = '00000000-0000-0000-0000-0000000f8b02'),
  'Delivery taking long', 'an hour on the way is late');
select is((core.admin_counts() ->> 'orders_late')::int, 2, 'dashboard counts late orders');
select is((select count(*)::int from food.admin_rider_choices('00000000-0000-0000-0000-0000000f8b01')), 1,
  'only the free rider is offered, not the customer who is also a rider');
select throws_ok($$select food.admin_assign_rider('00000000-0000-0000-0000-0000000f8b01', '00000000-0000-0000-0000-00000000f801', 'Own order')$$,
  '22023', 'own_order', 'a rider cannot be given their own order');
select is((select count(*)::int from food.admin_rider_choices('00000000-0000-0000-0000-0000000f8b03')), 1,
  'the store owner who is also a rider is not offered');
select throws_ok($$select food.admin_assign_rider('00000000-0000-0000-0000-0000000f8b01', '00000000-0000-0000-0000-00000000f802', '')$$,
  '22023', 'reason_required', 'a reason is required');
select throws_ok($$select food.admin_assign_rider('00000000-0000-0000-0000-0000000f8b01', '00000000-0000-0000-0000-00000000f803', 'Busy rider')$$,
  '22023', 'rider_busy', 'a busy rider cannot be given a second job');
select throws_ok($$select food.admin_assign_rider('00000000-0000-0000-0000-0000000f8b02', '00000000-0000-0000-0000-00000000f802', 'Swap after pickup')$$,
  '22023', 'cannot_assign_now', 'no change after pick-up');
select is(food.admin_assign_rider('00000000-0000-0000-0000-0000000f8b01', '00000000-0000-0000-0000-00000000f802', 'No rider for 20 min') ->> 'status',
  'accepted', 'CSR assigns a rider; the parcel is accepted');
reset role;
select is((select rider_id from food.orders where id = '00000000-0000-0000-0000-0000000f8b01'),
  '00000000-0000-0000-0000-00000000f802'::uuid, 'rider is set');
select ok(exists (select 1 from core.notification_outbox where user_id = '00000000-0000-0000-0000-00000000f802' and channel = 'alert')
  and exists (select 1 from core.audit_log where action = 'order.assign_rider'), 'rider alerted and audited');

select * from finish();
rollback;
