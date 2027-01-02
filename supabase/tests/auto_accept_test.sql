-- pgTAP: B365-118 new orders accept themselves while the store's order page is open.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(23);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000f1001', '639177300001', '{}'),
  ('00000000-0000-0000-0000-0000000f1002', '639177300002', '{"signup_as":"merchant"}'),
  ('00000000-0000-0000-0000-0000000f1003', '639177300003', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000f1004', '639177300004', '{}');
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-0000000f1002', '00000000-0000-0000-0000-0000000f1003');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000f5001', '00000000-0000-0000-0000-0000000f1002', 'live',
  'Swap Grill', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000f5001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos, is_available) values
  ('00000000-0000-0000-0000-0000000ff001', '00000000-0000-0000-0000-0000000f5001', 'Inasal', 15000, true),
  ('00000000-0000-0000-0000-0000000ff002', '00000000-0000-0000-0000-0000000f5001', 'Halo-halo', 9000, true),
  ('00000000-0000-0000-0000-0000000ff003', '00000000-0000-0000-0000-0000000f5001', 'Leche flan', 10000, true),
  ('00000000-0000-0000-0000-0000000ff004', '00000000-0000-0000-0000-0000000f5001', 'Sold out cake', 5000, false);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000fad01', '00000000-0000-0000-0000-0000000f1001', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000f1001', t, '00000000-0000-0000-0000-0000000f1001/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000f1002', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
create temp table _q as select core.create_fee_quote('00000000-0000-0000-0000-0000000f1001', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') from generate_series(1, 7);
create temp table qs as select id, row_number() over (order by created_at, id) n from core.fee_quotes
  where user_id = '00000000-0000-0000-0000-0000000f1001';

-- Every order: 1 Inasal (150) + 1 Halo-halo (90).
create function pg_temp.act(who text) returns void language sql as $$
  select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f100' || who || '","role":"authenticated"}', true)
$$;
-- Every order: 1 Inasal (150) + 1 Halo-halo (90).
create function pg_temp.place(n int, pay text default 'rider') returns uuid language sql as $$
  select (food.place_order('00000000-0000-0000-0000-0000000f1001', gen_random_uuid(), repeat(n::text, 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000f5001', 'quote_id', (select id from qs where qs.n = place.n),
      'address_id', '00000000-0000-0000-0000-0000000fad01', 'pay_store', pay,
      'items', '[{"menu_item_id":"00000000-0000-0000-0000-0000000ff001","qty":1},
                 {"menu_item_id":"00000000-0000-0000-0000-0000000ff002","qty":1}]'::jsonb)) -> 'body' ->> 'order_id')::uuid
$$;
create function pg_temp.st(o uuid) returns text language sql as $$
  select status::text || case when auto_accepted then ' auto' else '' end from food.orders where id = o
$$;
create function pg_temp.device(m text, seen interval) returns void language sql as $$
  delete from food.store_devices;
  insert into food.store_devices (store_id, mode, device_id, label, seen_at)
  values ('00000000-0000-0000-0000-0000000f5001', m, gen_random_uuid(), 'Counter', now() - seen)
$$;
create function pg_temp.told(who text, o uuid, words text) returns int language sql as $$
  select count(*)::int from core.notification_outbox
  where user_id = ('00000000-0000-0000-0000-0000000f100' || who)::uuid and data ->> 'order_id' = o::text and body like '%' || words || '%'
$$;

-- Off at first.
select is((select auto_accept from food.stores where id = '00000000-0000-0000-0000-0000000f5001'), false, 'the switch is off at first');
select pg_temp.device('pos', '0');
create temp table o1 as select pg_temp.place(1) id;
select is(pg_temp.st(id), 'placed', 'switch off: the order waits for the store') from o1;

-- Who may switch it.
set local role authenticated;
select pg_temp.act('4');
update food.stores set auto_accept = true where id = '00000000-0000-0000-0000-0000000f5001';
select is((select auto_accept from food.stores where id = '00000000-0000-0000-0000-0000000f5001'), false, 'another person cannot switch it');
select pg_temp.act('2');
update food.stores set auto_accept = true, prep_minutes = 25 where id = '00000000-0000-0000-0000-0000000f5001';
select is((select auto_accept from food.stores where id = '00000000-0000-0000-0000-0000000f5001'), true, 'the owner switches it on');
reset role;
select is(pg_temp.st(id), 'placed', 'an order from before the switch still waits') from o1;

-- On, with the page open.
create temp table o2 as select pg_temp.place(2) id;
select is(pg_temp.st(id), 'accepted auto', 'a new order is accepted at once') from o2;
select is((select array[prep_minutes, round(extract(epoch from ready_due_at - now()) / 60), round(extract(epoch from rider_open_at - now()) / 60)]::int[]
  from food.orders where id = (select id from o2)), array[25, 25, 15], 'with the usual preparing time; riders are called near the end');
select is((select string_agg(actor || ':' || to_status, ' ' order by id) from food.order_events where order_id = (select id from o2)),
  'customer:placed system:accepted', 'the history says that the system accepted it');
select is((select string_agg(body, ' / ' order by id) from food.order_messages where order_id = (select id from o2)),
  'Order sent to the store. / Order accepted. Preparation: about 25 minutes.', 'the chat has both steps in order');
select is(pg_temp.told('1', (select id from o2), 'Preparation: about 25 minutes'), 1, 'the customer gets the confirmation');
select is(pg_temp.told('2', (select id from o2), 'Accepted automatically'), 1, 'the store hears about it once');
select is(pg_temp.told('2', (select id from o2), 'to accept'), 0, 'and is not asked to accept');
select is(food.order_move('00000000-0000-0000-0000-0000000f1002', gen_random_uuid(), (select id from o2), 'accepted', 'preparing') -> 'body' ->> 'status',
  'preparing', 'the store continues as normal');

-- No order page open: as before the switch.
select pg_temp.device('pos', '6 minutes');
create temp table o3 as select pg_temp.place(3) id;
select is(pg_temp.st(id), 'placed', 'a page closed 6 minutes ago does not count') from o3;
select is(pg_temp.told('2', (select id from o3), 'to accept'), 1, 'the store is asked to accept');
select pg_temp.device('foh', '0');
create temp table o4 as select pg_temp.place(4) id;
select is(pg_temp.st(id), 'placed', 'front of house does not take orders') from o4;
select pg_temp.device('one_phone', '1 minute');

-- The customer pays the store directly: the money first.
create temp table o5 as select pg_temp.place(5, 'customer') id;
select is(pg_temp.st(id), 'awaiting_deposit', 'the store checks the money first') from o5;
select is(food.order_move('00000000-0000-0000-0000-0000000f1002', gen_random_uuid(), (select id from o5), 'awaiting_deposit', 'placed') -> 'body' ->> 'status',
  'placed', 'the store confirms the money');
select is(pg_temp.st(id), 'accepted auto', 'then it is accepted at once') from o5;

-- Pasalubong has no preparing time.
update food.stores set kind = 'pasalubong' where id = '00000000-0000-0000-0000-0000000f5001';
create temp table q6 as select core.create_fee_quote('00000000-0000-0000-0000-0000000f1001', 'pasalubong', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') q;
update qs set id = (select (q).id from q6) where n = 6;
create temp table o6 as select pg_temp.place(6) id;
select is(pg_temp.st(id), 'accepted auto', 'pasalubong too') from o6;
select is((select prep_minutes from food.orders where id = (select id from o6)), null, 'with no preparing time');

-- Off again.
update food.stores set auto_accept = false, kind = 'restaurant' where id = '00000000-0000-0000-0000-0000000f5001';
create temp table o7 as select pg_temp.place(7) id;
select is(pg_temp.st(id), 'placed', 'switched off: orders wait again') from o7;
select is((select count(*)::int from food.orders where auto_accepted), 3, 'three orders accepted themselves');
select * from finish();
rollback;
