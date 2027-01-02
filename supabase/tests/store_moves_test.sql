-- pgTAP: B365-070 store moves (request, review, open orders, privacy).
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(34);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000070a1', '639173370001', '{}'),                        -- customer
  ('00000000-0000-0000-0000-0000000070a2', '639173370002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000070a3', '639173370003', '{"signup_as":"merchant"}'),  -- not approved yet
  ('00000000-0000-0000-0000-0000000070a4', '639173370004', '{}'),                        -- manager
  ('00000000-0000-0000-0000-0000000070a5', '639173370005', '{}');                        -- csr
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-0000000070a2';
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000070a4';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000070a5';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000070c1', '00000000-0000-0000-0000-0000000070a2', 'live', 'Moving Store',
   '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)'),
  ('00000000-0000-0000-0000-0000000070c2', '00000000-0000-0000-0000-0000000070a3', 'pending_review', 'New Store',
   '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.18 13.41)');
insert into core.fee_quotes (id, user_id, service, pickup, dropoff, distance_m, duration_s, fee_centavos, rider_pay_centavos, fare_version, polyline6)
values ('00000000-0000-0000-0000-0000000070e1', '00000000-0000-0000-0000-0000000070a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, ''),
  ('00000000-0000-0000-0000-0000000070e2', '00000000-0000-0000-0000-0000000070a1', 'food',
  'SRID=4326;POINT(121.18 13.41)', 'SRID=4326;POINT(121.19 13.42)', 2000, 300, 4900, 3920, 1, '');
create function pg_temp.order_with(q text) returns void language sql as $$
  insert into food.orders (service, status, customer_id, store_id, quote_id, items_total_centavos, delivery_fee_centavos,
    rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
  values ('food', 'placed', '00000000-0000-0000-0000-0000000070a1', '00000000-0000-0000-0000-0000000070c1', q::uuid,
    20000, 4900, 3920, 24900, 'Moving Store, Rizal St.', 'SRID=4326;POINT(121.18 13.41)', 'b', 'SRID=4326;POINT(121.19 13.42)')
$$;
select pg_temp.order_with('00000000-0000-0000-0000-0000000070e1');
create function pg_temp.ask(store text, lat float8, lng float8, reason text) returns text language sql as $$
  select food.request_store_move(store::uuid, '1705205030', 'Bonifacio St.', lat, lng, reason)
$$;
create function pg_temp.move_id() returns uuid language sql security definer as $$
  select id from food.store_moves where store_id = '00000000-0000-0000-0000-0000000070c1' order by status = 'pending' desc, created_at desc limit 1
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000070a2","role":"authenticated"}';
select throws_ok($$update food.stores set street = 'Sneaky St.' where id = '00000000-0000-0000-0000-0000000070c1'$$,
  '42501', null, 'the owner cannot change the address directly');
select throws_ok($$select * from food.store_moves$$, '42501', null, 'no direct table access');
select throws_ok($$select pg_temp.ask('00000000-0000-0000-0000-0000000070c1', 13.415, 121.185, ' ')$$, '22023', 'reason_needed', 'a reason is needed');
select throws_ok($$select pg_temp.ask('00000000-0000-0000-0000-0000000070c1', 14.6, 121.0, 'New building')$$, '22023', 'outside_service_area', 'the new pin must be in a service area');
select throws_ok($$select food.request_store_move('00000000-0000-0000-0000-0000000070c1', '1705205051', 'Rizal St.', 13.41, 121.18, 'Nothing')$$,
  '22023', 'nothing_changed', 'the same address is refused');
select throws_ok($$select pg_temp.ask('00000000-0000-0000-0000-0000000070c2', 13.415, 121.185, 'Not mine')$$, '42501', 'not_owner', 'only the own store');
select throws_ok($$select pg_temp.ask('00000000-0000-0000-0000-0000000070c1', 13.42, 121.19, 'New building')$$, '22023', 'pin_address_mismatch', 'the pin must be in the chosen barangay');
select is(pg_temp.ask('00000000-0000-0000-0000-0000000070c1', 13.415, 121.185, 'New building'), 'pending', 'a live store waits for approval');
select throws_ok($$select pg_temp.ask('00000000-0000-0000-0000-0000000070c1', 13.416, 121.186, 'Again')$$, '22023', 'already_pending', 'one open request per store');
select is((select street from food.stores where id = '00000000-0000-0000-0000-0000000070c1'), 'Rizal St.', 'the old address stays');
select is(food.my_store_address('00000000-0000-0000-0000-0000000070c1') #>> '{move,status}', 'pending', 'the owner sees the request');
select throws_ok($$select food.admin_review_store_move(pg_temp.move_id(), true)$$, '42501', 'not_allowed', 'the owner cannot approve');

-- Another merchant whose store was never live: saved at once.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000070a3","role":"authenticated"}';
select is(food.my_store_address('00000000-0000-0000-0000-0000000070c1'), null, 'others cannot read the request');
select throws_ok($$select food.cancel_store_move(pg_temp.move_id())$$, '22023', 'already_decided', 'others cannot cancel it');
select is(pg_temp.ask('00000000-0000-0000-0000-0000000070c2', 13.415, 121.185, null), 'saved', 'a store before review is fixed at once');
select is((select street from food.stores where id = '00000000-0000-0000-0000-0000000070c2'), 'Bonifacio St.', 'with the new street');

-- Staff.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000070a5","role":"authenticated"}';
select throws_ok($$select * from food.admin_store_moves()$$, '42501', 'not_allowed', 'CSR cannot review moves');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000070a4","role":"authenticated"}';
select is((select count(*)::int from food.admin_store_moves()), 1, 'the manager sees one request');
select is((select open_orders || ' ' || in_service_area || ' ' || (moved_m between 700 and 850) from food.admin_store_moves()), '1 true true', 'with open orders, area check and distance');
select is((core.admin_counts() ->> 'store_moves_pending')::int, 1, 'the dashboard counts it');
select throws_ok($$select food.admin_review_store_move(pg_temp.move_id(), false, '')$$, '23514', 'note_needed', 'rejecting needs a reason');
select throws_ok($$select food.admin_review_store_move(pg_temp.move_id(), true)$$, '22023', 'open_orders', 'open orders block the move');
reset role;
update food.orders set status = 'delivered' where store_id = '00000000-0000-0000-0000-0000000070c1';
set local role authenticated;
select lives_ok($$select food.admin_review_store_move(pg_temp.move_id(), true)$$, 'the manager approves');
select is((select street || ' ' || lat || ' ' || lng from food.stores where id = '00000000-0000-0000-0000-0000000070c1'), 'Bonifacio St. 13.415 121.185', 'the store moved, pin included');
select throws_ok($$select food.admin_review_store_move(pg_temp.move_id(), false, 'Too late')$$, '22023', 'already_decided', 'a decision is final');
reset role;
select is((select pickup_text from food.orders where store_id = '00000000-0000-0000-0000-0000000070c1'), 'Moving Store, Rizal St.', 'old orders keep the old address');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000070a2' and data ->> 'type' = 'store_move'), 1, 'the owner is told');
select is((select count(*)::int from core.audit_log where action = 'store_move.approve'), 1, 'and it is in the audit log');
select throws_ok($$select pg_temp.order_with('00000000-0000-0000-0000-0000000070e2')$$, '22023', 'quote_mismatch', 'an order with the old pick-up point is refused');

-- Cancel, reject, erase.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000070a2","role":"authenticated"}';
select food.request_store_move('00000000-0000-0000-0000-0000000070c1', '1705205051', 'Rizal St. 9', 13.41, 121.18, 'Back again');
select lives_ok($$select food.cancel_store_move(pg_temp.move_id())$$, 'the owner takes the request back');
select is(food.request_store_move('00000000-0000-0000-0000-0000000070c1', '1705205051', 'Rizal St. 9', 13.41, 121.18, 'Back again'), 'pending', 'and can ask again');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000070a4","role":"authenticated"}';
select food.admin_review_store_move(pg_temp.move_id(), false, 'Pin is on the road');
select is((select review_note from food.admin_store_moves('rejected')), 'Pin is on the road', 'rejected with the reason');
select is((select street from food.stores where id = '00000000-0000-0000-0000-0000000070c1'), 'Bonifacio St.', 'and nothing moved');
reset role;
update food.stores set erased_at = now() where id = '00000000-0000-0000-0000-0000000070c1';
select is((select count(*)::int from food.store_moves), 0, 'erasing the store erases its addresses');
select * from finish();
rollback;
