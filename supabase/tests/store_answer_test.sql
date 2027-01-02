-- pgTAP: B365-115 an order the store never answers is declined by itself.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(22);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e1001', '639177200001', '{}'),
  ('00000000-0000-0000-0000-0000000e1002', '639177200002', '{"signup_as":"merchant"}');
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-0000000e1002';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000e5001', '00000000-0000-0000-0000-0000000e1002', 'live',
  'Quiet Grill', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');

-- Orders made by hand: only the age, the deposit and the turn matter here.
create function pg_temp.old_order(mins int, deposit int default 0, turn text default null, turn_mins int default null)
returns uuid language plpgsql as $$
declare
  id uuid := gen_random_uuid();
begin
  insert into food.orders (id, code, customer_id, store_id, quote_id, service, status, items_total_centavos, deposit_centavos,
    delivery_fee_centavos, cash_due_centavos, rider_pay_centavos, pickup_text, dropoff_text, pickup, dropoff, placed_at,
    change_turn, change_turn_at, change_until)
  values (id, 'T-' || left(id::text, 8), '00000000-0000-0000-0000-0000000e1001', '00000000-0000-0000-0000-0000000e5001',
    (core.create_fee_quote('00000000-0000-0000-0000-0000000e1001', 'food', 'small',
      13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}')).id, 'food', 'placed', 12000, deposit, 5000, 17000 - deposit, 5000, 'Quiet Grill', 'Home',
    'SRID=4326;POINT(121.1803 13.4115)', 'SRID=4326;POINT(121.1966 13.4235)', now() - make_interval(mins => mins),
    turn, now() - make_interval(mins => turn_mins), case when turn = 'customer' then now() + interval '5 minutes' end);
  insert into food.order_events (order_id, to_status, actor, at)
  values (id, 'placed', 'customer', now() - make_interval(mins => mins));
  return id;
end;
$$;
create function pg_temp.st(o uuid) returns text language sql as $$ select status::text from food.orders where id = o $$;

set local session_replication_role = replica;
create temp table t as select
  pg_temp.old_order(4113) forgotten,
  pg_temp.old_order(10) due,
  pg_temp.old_order(9) fresh,
  pg_temp.old_order(6) half,
  pg_temp.old_order(4) new,
  pg_temp.old_order(60, 6000) deposit,
  pg_temp.old_order(60, 0, 'customer', 5) choosing,
  pg_temp.old_order(60, 0, 'store', 5) checking,
  pg_temp.old_order(60, 0, 'store', 11) ignored_check;
set local session_replication_role = origin;

select is((select store_answer_minutes::int from core.dispatch_settings), 10, 'a store has 10 minutes');
select is(food.decline_unanswered(), 3, 'three orders waited too long');
select is(pg_temp.st(forgotten), 'declined', 'the order of 4113 minutes is declined') from t;
select is(pg_temp.st(due), 'declined', 'an order of 10 minutes is declined') from t;
select is(pg_temp.st(fresh), 'placed', 'an order of 9 minutes stays') from t;
select is(pg_temp.st(deposit), 'placed', 'an order with a confirmed deposit stays for staff') from t;
select is(pg_temp.st(choosing), 'placed', 'the store is not late while the customer chooses') from t;
select is(pg_temp.st(checking), 'placed', 'the clock starts again with new items to check') from t;
select is(pg_temp.st(ignored_check), 'declined', 'new items that nobody checks are declined') from t;
select is((select actor || ': ' || note from food.order_events, t where order_id = forgotten and to_status = 'declined'),
  'system: No answer from the store in 10 minutes.', 'the history says why');
select is((select count(*)::int from core.notification_outbox, t where user_id = '00000000-0000-0000-0000-0000000e1001'
  and data ->> 'order_id' = forgotten::text and body like 'The store did not answer in time%'
  and data ->> 'final' = 'true'), 1, 'the customer is told once');
select is((select count(*)::int from core.notification_outbox, t where user_id = '00000000-0000-0000-0000-0000000e1002'
  and data ->> 'order_id' = forgotten::text and body like 'Declined automatically%'), 1, 'the store is told once');
select is((select count(*)::int from food.order_messages, t where order_id = forgotten
  and body like 'The store did not answer in time%'), 1, 'the chat says it');
select is(food.decline_unanswered(), 0, 'a second run does nothing');
select is(food.order_move('00000000-0000-0000-0000-0000000e1002', gen_random_uuid(), (select due from t), 'placed', 'accepted',
  p_prep_minutes => 10) -> 'body' ->> 'code', 'already_moved', 'the store can no longer accept it');
select is((select count(*)::int from cron.job where jobname = 'decline-unanswered'), 1, 'it runs every minute');

-- Staff.
insert into auth.users (id, phone, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000e1009', '639177200009', '{}');
update core.profiles set role = 'super_admin', status = 'active' where id = '00000000-0000-0000-0000-0000000e1009';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000e1009","role":"authenticated","aal":"aal2"}', true);
select is((select count(*)::int from food.admin_late_orders(), t where order_id = half), 1, 'staff are warned at half of the time');
select is((select count(*)::int from food.admin_late_orders(), t where order_id = new), 0, 'not before');
select lives_ok($$select core.admin_save_dispatch_settings(false, 5000, 5)$$, 'staff change the time');
select throws_ok($$select core.admin_save_dispatch_settings(false, 5000, 1)$$, '22023', 'bad_settings', 'one minute is too short');
select lives_ok($$select core.admin_save_dispatch_settings(false, 5000)$$, 'an old page still saves');
select is(food.decline_unanswered(), 3, 'the new time counts at once: 9, 6 and the checked order');
select * from finish();
rollback;
