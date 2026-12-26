-- pgTAP: B365-051 who pays the store (rider at pick-up, or the customer directly).
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(12);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000d1001', '639177100001', '{}'),                              -- customer
  ('00000000-0000-0000-0000-0000000d1002', '639177100002', '{"signup_as":"merchant"}'),        -- owner
  ('00000000-0000-0000-0000-0000000d1003', '639177100003', '{"signup_as":"delivery_rider"}');  -- rider
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-0000000d1002', '00000000-0000-0000-0000-0000000d1003');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000d5001', '00000000-0000-0000-0000-0000000d1002', 'live',
  'Pay Grill', '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000d5001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000df001', '00000000-0000-0000-0000-0000000d5001', 'Inasal', 15000);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000dad01', '00000000-0000-0000-0000-0000000d1001', '1705205001', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000d1001', t, '00000000-0000-0000-0000-0000000d1001/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000d1002', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
create temp table _q as select core.create_fee_quote('00000000-0000-0000-0000-0000000d1001', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') from generate_series(1, 3);
create temp table qs as select id, row_number() over (order by created_at, id) n from core.fee_quotes
  where user_id = '00000000-0000-0000-0000-0000000d1001';

create function pg_temp.place(n int, pay text) returns jsonb language sql as $$
  select food.place_order('00000000-0000-0000-0000-0000000d1001', ('018f0000-0000-7000-8000-0000000d0a0' || n)::uuid,
    repeat(n::text, 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000d5001', 'quote_id', (select id from qs where qs.n = place.n),
      'address_id', '00000000-0000-0000-0000-0000000dad01', 'pay_store', pay,
      'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000df001', 'qty', 2))))
$$;

-- 1. Default: the rider pays the store at pick-up.
create temp table r1 as select pg_temp.place(1, null) r;
create temp table o1 as select * from food.orders where id = (select (r -> 'body' ->> 'order_id')::uuid from r1);
select is((select store_paid_by from o1), 'rider', 'no choice = the rider pays the store');
select is((select status::text from o1), 'placed', 'no deposit wait');
select is((select food.store_cash(o) from food.orders o where id = (select id from o1)), 30000, 'the rider hands the items total to the store');
select is((select cash_due_centavos from o1), 30000 + (select delivery_fee_centavos from o1), 'the rider collects everything');

-- 2. The customer pays the store directly: works like a full deposit.
create temp table r2 as select pg_temp.place(2, 'customer') r;
create temp table o2 as select * from food.orders where id = (select (r -> 'body' ->> 'order_id')::uuid from r2);
select is((select store_paid_by from o2), 'customer', 'customer pays the store');
select is((select status::text from o2), 'awaiting_deposit', 'the store confirms the payment first');
select is((select deposit_centavos from o2), 30000, 'the whole items total is paid to the store');
select is((select food.store_cash(o) from food.orders o where id = (select id from o2)), 0, 'the rider pays the store nothing');
select is((select cash_due_centavos from o2), (select delivery_fee_centavos from o2), 'the rider collects only the delivery fee');

-- 3. Bad value.
select is(pg_temp.place(3, 'bank') -> 'body' ->> 'code', 'bad_pay_store', 'only rider or customer');

-- 4. Rider cash owed leaves out the money paid to the store.
update food.orders set status = 'delivered', rider_id = '00000000-0000-0000-0000-0000000d1003'
where id in ((select id from o1), (select id from o2));
select is(food.rider_cash_owed('00000000-0000-0000-0000-0000000d1003'),
  2 * ((select delivery_fee_centavos from o1) - (select rider_pay_centavos from o1)),
  'owed = delivery fee minus rider pay on each order');
select is((select food.store_cash(o) from food.orders o where id = (select id from o2)), 0,
  'still nothing for the store after delivery when the customer paid');

select * from finish();
rollback;
