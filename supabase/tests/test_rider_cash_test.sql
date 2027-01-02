-- pgTAP: the QA rider near the cash limit, then the whole M-48 path (B365-094).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-00000000dc0' || n)::uuid $$;
create function pg_temp.act(n int) returns void language sql as $$
  select set_config('request.jwt.claims', case when n = 0 then '' else jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text end, true) $$;
insert into auth.users (id, phone, phone_confirmed_at, raw_user_meta_data) values
  (pg_temp.u(1), '639176890001', now(), '{}'),   -- super admin
  (pg_temp.u(2), '639176890002', now(), '{"signup_as":"merchant"}'),
  (pg_temp.u(3), '639176890003', now(), '{"signup_as":"delivery_rider"}'),
  (pg_temp.u(4), '639176890004', now(), '{}'),   -- customer
  (pg_temp.u(5), '639176890005', now(), '{}');   -- CSR
delete from core.account_roles where user_id in (pg_temp.u(1), pg_temp.u(5));
update core.profiles set role = 'super_admin' where id = pg_temp.u(1);
update core.profiles set role = 'csr' where id = pg_temp.u(5);

delete from vault.secrets where name in ('project_url', 'qa_accounts');
select throws_ok($$ select core.add_test_rider_orders(pg_temp.u(1)) $$, '42501', 'not_staging', 'refused outside staging');
select vault.create_secret('https://jpvzoqzzxdulxlvomofe.supabase.co', 'project_url');
select throws_ok($$ select core.add_test_rider_orders(pg_temp.u(5)) $$, '42501', 'not_allowed', 'a CSR cannot');
select throws_ok($$ select core.add_test_rider_orders(pg_temp.u(1)) $$, 'P0002', 'no_test_rider', 'needs the test accounts first');
select ok(not has_function_privilege('authenticated', 'core.add_test_rider_orders(uuid)', 'execute')
  and not has_function_privilege('service_role', 'core.add_test_rider_orders(uuid)', 'execute'), 'no app role can call it');

select core.setup_test_accounts(pg_temp.u(1), pg_temp.u(2), pg_temp.u(3));
select core.qa_accounts_save('{"merchant":"+639176890002","rider":"+639176890003"}');
update core.dispatch_settings set rider_cash_limit_centavos = 50000;
create temp table r1 as select core.add_test_rider_orders(pg_temp.u(1)) as j;
select ok((select (j ->> 'owed_centavos')::int from r1) between 49000 and 49999, 'just under the PHP 500 limit');
select ok((select (j ->> 'orders')::int from r1) between 40 and 51, 'with 49 orders');
select is((select count(*)::int from food.orders where rider_id = pg_temp.u(3) and status = 'delivered'
  and cash_due_centavos = items_total_centavos + delivery_fee_centavos + 1000 and rider_pay_centavos = delivery_fee_centavos and items_total_centavos > 0),
  (select (j ->> 'orders')::int from r1), 'each is a delivered cash order with items');
select is((select count(*) from food.orders o where not exists (select 1 from food.order_events e where e.order_id = o.id and e.to_status = 'delivered')), 0::bigint, 'with its steps');
select is((select count(*) from core.notification_outbox where data ->> 'type' = 'order'), 0::bigint, 'and nobody gets alerts');
select is(core.add_test_rider_orders(pg_temp.u(1)) ->> 'orders', '0', 'a second press adds nothing');
select is_empty($$ select 1 from pg_trigger where tgrelid in ('food.orders'::regclass, 'food.order_events'::regclass) and tgenabled <> 'O' $$, 'triggers are on again');
create temp table base as select food.rider_cash_owed(pg_temp.u(3)) as owed;

-- A store order made straight in the table: fee 49 for the rider, 5 + 5 fixed fees, food 120.
create function pg_temp.new_order(p_items int, p_due int) returns uuid language sql as $$
  with q as (insert into core.fee_quotes (user_id, service, parcel_size, pickup, dropoff, distance_m, duration_s, fee_centavos,
      rider_pay_centavos, fare_version, polyline6, h3_r9_cells, expires_at)
    select pg_temp.u(4), 'food', 'small', s.location, s.location, 1000, 200, 4900, 4900, 1, '', '{}', now() + interval '10 minutes'
    from food.stores s where s.owner_id = pg_temp.u(2) returning id)
  insert into food.orders (service, status, customer_id, store_id, quote_id, items_total_centavos, delivery_fee_centavos,
    rider_pay_centavos, cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff)
  select 'food', 'ready', pg_temp.u(4), s.id, q.id, p_items, 4900, 4900, p_due, 'Store', s.location, 'Home', s.location
  from food.stores s, q where s.owner_id = pg_temp.u(2) returning id $$;
create function pg_temp.grab(o uuid) returns text language sql as $$
  select r #>> '{body,code}' from food.rider_grab(pg_temp.u(3), gen_random_uuid(), o) r $$;
select pg_temp.act(3);
select food.rider_heartbeat(13.4115, 121.1803);

create temp table o as select pg_temp.new_order(12000, 18900) as first;
select is((select count(*)::int from food.rider_pool()), 1, 'just under the limit: the cash job shows');
select is(pg_temp.grab((select first from o)), null, 'and the rider takes it');
update food.orders set status = 'delivered' where id = (select first from o);
select is((food.my_cash() ->> 'owed_centavos')::int - (select owed from base), 2000, 'one delivery adds only the fees above the food and the rider pay');

alter table o add column cash uuid, add column paid uuid;
update o set cash = pg_temp.new_order(12000, 17900);
select is_empty($$ select 1 from food.rider_pool() $$, 'at the limit: cash jobs are hidden');
select is(pg_temp.grab((select cash from o)), 'cash_limit', 'and cannot be taken');
update o set paid = pg_temp.new_order(0, 0);
select results_eq($$ select order_id from food.rider_pool() $$, $$ select paid from o $$, 'a job with no cash still shows');
select is(pg_temp.grab((select paid from o)), null, 'and can be taken');
update food.orders set status = 'delivered' where id = (select paid from o);

select pg_temp.act(5);
select throws_ok($$ select core.add_test_rider_orders(pg_temp.u(1)) $$, '22023', 'at_limit', 'no more orders at the limit');
select is(food.admin_record_remittance(pg_temp.u(3), food.rider_cash_owed(pg_temp.u(3)) - 50000, null), 50000, 'staff record a part');
select is(pg_temp.grab((select cash from o)), 'cash_limit', 'exactly at the limit is still blocked');
select is(food.admin_record_remittance(pg_temp.u(3), 100, null), 49900, 'staff record PHP 1 more');
select is((select count(*)::int from core.notification_outbox where user_id = pg_temp.u(3) and title = 'Cash received'), 2, 'the rider is told');
select pg_temp.act(3);
select is(pg_temp.grab((select cash from o)), null, 'under the limit again: the cash job can be taken');

update food.orders set status = 'delivered' where id = (select cash from o);
select food.admin_record_remittance(pg_temp.u(3), food.rider_cash_owed(pg_temp.u(3)), null)
from (select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(5), 'role', 'authenticated')::text, true)) x;
delete from vault.secrets where name = 'qa_accounts';
select ok((core.add_test_rider_orders(null) ->> 'orders')::int > 40, 'again from zero after a remittance, for the only rider, without saved numbers');
select lives_ok($$ select core.wipe_test_data(pg_temp.u(1), 'WIPE STAGING') $$, 'the wipe removes it');
select * from finish();
rollback;
