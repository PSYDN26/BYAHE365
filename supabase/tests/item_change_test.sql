-- pgTAP: B365-069 the customer replaces items the store does not have, one time.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(47);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e1001', '639177200001', '{}'),
  ('00000000-0000-0000-0000-0000000e1002', '639177200002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000e1003', '639177200003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000e1004', '639177200004', '{}');
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-0000000e1002', '00000000-0000-0000-0000-0000000e1003');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000e5001', '00000000-0000-0000-0000-0000000e1002', 'live',
  'Swap Grill', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000e5001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos, is_available) values
  ('00000000-0000-0000-0000-0000000ef001', '00000000-0000-0000-0000-0000000e5001', 'Inasal', 15000, true),
  ('00000000-0000-0000-0000-0000000ef002', '00000000-0000-0000-0000-0000000e5001', 'Halo-halo', 9000, true),
  ('00000000-0000-0000-0000-0000000ef003', '00000000-0000-0000-0000-0000000e5001', 'Leche flan', 10000, true),
  ('00000000-0000-0000-0000-0000000ef004', '00000000-0000-0000-0000-0000000e5001', 'Sold out cake', 5000, false);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000ead01', '00000000-0000-0000-0000-0000000e1001', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000e1001', t, '00000000-0000-0000-0000-0000000e1001/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000e1002', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
create temp table _q as select core.create_fee_quote('00000000-0000-0000-0000-0000000e1001', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') from generate_series(1, 6);
create temp table qs as select id, row_number() over (order by created_at, id) n from core.fee_quotes
  where user_id = '00000000-0000-0000-0000-0000000e1001';

-- Every order: 1 Inasal (150) + 1 Halo-halo (90).
create function pg_temp.place(n int, pay text default 'rider') returns uuid language sql as $$
  select (food.place_order('00000000-0000-0000-0000-0000000e1001', gen_random_uuid(), repeat(n::text, 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000e5001', 'quote_id', (select id from qs where qs.n = place.n),
      'address_id', '00000000-0000-0000-0000-0000000ead01', 'pay_store', pay,
      'items', '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":1},
                 {"menu_item_id":"00000000-0000-0000-0000-0000000ef002","qty":1}]'::jsonb)) -> 'body' ->> 'order_id')::uuid
$$;
create function pg_temp.act(who text) returns void language sql as $$
  select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000e100' || who || '","role":"authenticated"}', true)
$$;
create function pg_temp.line(o uuid, item text) returns uuid language sql as $$
  select id from food.order_items where order_id = o and name = item order by added_later desc limit 1
$$;
create function pg_temp.mark(o uuid, variadic items text[]) returns jsonb language sql as $$
  select food.mark_items_unavailable('00000000-0000-0000-0000-0000000e1002', o,
    (select array_agg(pg_temp.line(o, i)) from unnest(items) i))
$$;
create function pg_temp.accept(o uuid) returns text language sql as $$
  select coalesce(r -> 'body' ->> 'code', r -> 'body' ->> 'status') from
    food.order_move('00000000-0000-0000-0000-0000000e1002', gen_random_uuid(), o, 'placed', 'accepted', p_prep_minutes => 10) r
$$;
create function pg_temp.flan(qty int) returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000ef003', 'qty', qty))
$$;
create function pg_temp.told(who text, words text) returns int language sql as $$
  select count(*)::int from core.notification_outbox
  where user_id = ('00000000-0000-0000-0000-0000000e100' || who)::uuid and body like '%' || words || '%'
$$;

-- 1. Replace: customer turn, then store turn, then accepted.
create temp table o1 as select pg_temp.place(1) id;
select is(pg_temp.mark((select id from o1), 'Halo-halo') -> 'body' ->> 'change_turn', 'customer', 'marking an item gives the customer the turn');
select is(pg_temp.told('1', 'Not available: Halo-halo'), 1, 'the customer is alerted');
select is((select data ->> 'to_app' from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000e1001'
  and body like 'Not available%'), 'customer', 'the alert goes to the Customer app');
select pg_temp.mark((select id from o1), 'Halo-halo');
select is(pg_temp.told('1', 'Not available: Halo-halo'), 1, 'the same tap twice alerts once');
select is(pg_temp.accept((select id from o1)), 'waiting_customer', 'the store cannot accept while the customer chooses');
select pg_temp.act('4');
select is(food.customer_change_items((select id from o1), gen_random_uuid(), pg_temp.flan(1)) -> 'body' ->> 'code', 'not_found', 'another person cannot change it');
select pg_temp.act('1');
select is((food.preview_item_change((select id from o1), pg_temp.flan(2)) -> 'body' ->> 'items_total_centavos')::int, 35000, 'preview: 150 + 2 x 100');
select is((select items_total_centavos from food.orders where id = (select id from o1)), 15000, 'preview saves nothing');
select is(food.preview_item_change((select id from o1), '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef002","qty":1}]') -> 'body' ->> 'code',
  'item_unavailable', 'the missing item cannot be chosen again');
select is(food.customer_change_items((select id from o1), gen_random_uuid(), '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef004","qty":1}]') -> 'body' ->> 'code',
  'item_unavailable', 'a sold-out menu item is refused');
select is(food.customer_change_items((select id from o1), gen_random_uuid(), pg_temp.flan(51)) -> 'body' ->> 'code',
  'item_unavailable', 'too large a quantity is refused');
select is(food.customer_change_items((select id from o1), gen_random_uuid(), pg_temp.flan(2), 34000) -> 'body' ->> 'code',
  'price_changed', 'a total the customer did not see is refused');
select is((select change_turn from food.orders where id = (select id from o1)), 'customer', 'a refused change does not use the one chance');
select is((select count(*)::int from food.order_items where order_id = (select id from o1)), 2, 'and adds no lines');
select is(food.customer_change_items((select id from o1), '018f0000-0000-7000-8000-0000000e0a01', pg_temp.flan(2), 35000) -> 'body' ->> 'change_turn',
  'store', 'sent: now the store checks');
select is(food.customer_change_items((select id from o1), '018f0000-0000-7000-8000-0000000e0a01', pg_temp.flan(2), 35000) -> 'body' ->> 'change_turn',
  'store', 'a retry with the same key gives the same answer');
select is((select count(*)::int from food.order_items where order_id = (select id from o1)), 3, 'the retry adds nothing');
select is(food.customer_change_items((select id from o1), gen_random_uuid(), pg_temp.flan(1)) -> 'body' ->> 'code', 'change_used', 'only one change');
select is(pg_temp.told('2', 'New items to check: 2× Leche flan'), 1, 'the store is alerted with the new items');
select is(pg_temp.accept((select id from o1)), 'check_new_items', 'plain Accept waits for the check');
select is(pg_temp.mark((select id from o1), 'Inasal') -> 'body' ->> 'code', 'check_new_items', 'marking waits for the check too');
select is(food.store_confirm_items((select id from o1), gen_random_uuid()) -> 'body' ->> 'code', 'not_allowed', 'the customer cannot confirm');
select is(pg_temp.told('3', 'Pick up at'), 0, 'riders hear nothing before Accept');
select pg_temp.act('2');
select is(food.store_confirm_items((select id from o1), gen_random_uuid(), p_prep_minutes => 10) -> 'body' ->> 'status', 'accepted', 'the store confirms and accepts in one step');
select is((select cash_due_centavos - delivery_fee_centavos from food.orders where id = (select id from o1)), 36000, 'the rider collects the new total and the fixed fees');
select is(pg_temp.told('3', 'Pick up at'), 1, 'then riders get the job');
select is(pg_temp.told('1', 'The store confirmed your order'), 1, 'the customer hears it is accepted');

-- 2. Continue without; more missing later is only removed.
create temp table o2 as select pg_temp.place(2) id;
select pg_temp.mark((select id from o2), 'Halo-halo');
select pg_temp.act('1');
select is(food.customer_change_items((select id from o2), gen_random_uuid(), '[]') -> 'body' ->> 'change_turn', 'done', 'continue without it');
select is(pg_temp.told('2', 'continues without'), 1, 'the store is told');
select is(pg_temp.mark((select id from o2), 'Inasal') -> 'body' ->> 'change_turn', 'done', 'no second change after that');
select is((select items_total_centavos from food.orders where id = (select id from o2)), 0, 'items marked before stay marked');
select is(pg_temp.accept((select id from o2)), 'all_items_missing', 'nothing left: the store must decline');

-- 3. Paid the store directly: 240 paid.
create temp table o3 as select pg_temp.place(3, 'customer') id;
select food.order_move('00000000-0000-0000-0000-0000000e1002', gen_random_uuid(), (select id from o3), 'awaiting_deposit', 'placed');
select pg_temp.mark((select id from o3), 'Halo-halo');
select is((select cash_due_centavos - delivery_fee_centavos from food.orders where id = (select id from o3)), 1000, 'the rider still collects the delivery fee and the fixed fees');
select is((food.preview_item_change((select id from o3), '[]') -> 'body' ->> 'store_refund_centavos')::int, 9000, 'the store gives 90 back');
select food.customer_change_items((select id from o3), gen_random_uuid(), pg_temp.flan(2));
select is((select cash_due_centavos - delivery_fee_centavos from food.orders where id = (select id from o3)), 12000, 'costs more: the rider collects the difference');
select is((select food.store_cash(o) from food.orders o where id = (select id from o3)), 11000, 'and pays it to the store at pick-up');
select pg_temp.act('2');
select is(food.store_confirm_items((select id from o3), gen_random_uuid(), array[pg_temp.line((select id from o3), 'Leche flan')], 10) -> 'body' ->> 'status',
  'accepted', 'the store accepts without the new item it does not have');
select is(pg_temp.told('1', 'Accepted without: Leche flan'), 1, 'the customer is told what was left out');
select is((select items_total_centavos from food.orders where id = (select id from o3)), 15000, 'and it is not in the total');

-- 4. No answer in time.
create temp table o4 as select pg_temp.place(4) id;
create temp table o5 as select pg_temp.place(5) id;
select pg_temp.mark((select id from o4), 'Halo-halo');
select pg_temp.mark((select id from o5), 'Halo-halo', 'Inasal');
select pg_temp.act('1');
select is(food.customer_change_items((select id from o5), gen_random_uuid(), '[]') -> 'body' ->> 'code', 'nothing_left', 'cannot continue with nothing left');
select is(food.expire_item_changes(), 0, 'nothing ends before its time');
update food.orders set change_until = now() - interval '1 second' where id in ((select id from o4), (select id from o5));
select is(food.customer_change_items((select id from o4), gen_random_uuid(), pg_temp.flan(1)) -> 'body' ->> 'code', 'change_late', 'too late to choose');
select is(food.expire_item_changes(), 2, 'both waits end');
select is((select status::text from food.orders where id = (select id from o4)), 'placed', 'the rest of the order goes on');
select is(pg_temp.accept((select id from o4)), 'accepted', 'the store can accept it');
select is((select status::text from food.orders where id = (select id from o5)), 'cancelled', 'an order with nothing left is cancelled');

-- 5. Privileges.
select ok(not has_function_privilege('authenticated', 'food.expire_item_changes()', 'execute')
  and not has_function_privilege('authenticated', 'food.recount_order(uuid)', 'execute')
  and not has_function_privilege('anon', 'food.customer_change_items(uuid, uuid, jsonb, int)', 'execute'),
  'helpers are private and guests cannot change orders');

select * from finish();
rollback;
