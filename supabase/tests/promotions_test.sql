-- pgTAP: B365-050 merchant promotions (auto, voucher claim and rules, no
-- stacking, server prices, deposit on the discounted total).
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(38);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e0001', '639177000001', '{}'),                        -- customer A
  ('00000000-0000-0000-0000-0000000e0002', '639177000002', '{"signup_as":"merchant"}'),  -- owner
  ('00000000-0000-0000-0000-0000000e0003', '639177000003', '{}'),                        -- customer B
  ('00000000-0000-0000-0000-0000000e0004', '639177000004', '{"signup_as":"merchant"}');  -- other merchant
update core.account_roles set status = 'active' where user_id in
  ('00000000-0000-0000-0000-0000000e0002', '00000000-0000-0000-0000-0000000e0004');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location,
  deposit_threshold_centavos, deposit_kind, deposit_value)
values ('00000000-0000-0000-0000-0000000e5001', '00000000-0000-0000-0000-0000000e0002', 'live',
  'Promo Grill', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)', 100000, 'percent', 50),
  ('00000000-0000-0000-0000-0000000e5002', '00000000-0000-0000-0000-0000000e0004', 'live',
  'Other Store', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)', null, null, null);
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000e5001', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000ef001', '00000000-0000-0000-0000-0000000e5001', 'Inasal', 10000),
  ('00000000-0000-0000-0000-0000000ef002', '00000000-0000-0000-0000-0000000e5001', 'Halo-halo', 9999),
  ('00000000-0000-0000-0000-0000000ef003', '00000000-0000-0000-0000-0000000e5001', 'Lechon tray', 200000),
  ('00000000-0000-0000-0000-0000000ef009', '00000000-0000-0000-0000-0000000e5002', 'Not mine', 5000);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000ead01', '00000000-0000-0000-0000-0000000e0001', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000e0001', t, '00000000-0000-0000-0000-0000000e0001/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000e0002', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
create temp table _q as select core.create_fee_quote('00000000-0000-0000-0000-0000000e0001', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') from generate_series(1, 4);
create temp table qs as select id, row_number() over (order by created_at, id) n from core.fee_quotes
  where user_id = '00000000-0000-0000-0000-0000000e0001';
grant select on qs to authenticated;

-- Merchant makes promotions.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000e0002","role":"authenticated"}';
select throws_ok($$select food.save_promotion(jsonb_build_object('kind','auto','title','Big','percent',95,
  'starts_on', food.manila_today(), 'ends_on', food.manila_today(), 'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef001')))$$,
  '22023', 'bad_percent', 'more than 90% is refused');
select throws_ok($$select food.save_promotion(jsonb_build_object('kind','auto','title','Sneaky','percent',10,
  'starts_on', food.manila_today(), 'ends_on', food.manila_today(), 'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef009')))$$,
  '22023', 'bad_items', 'only items of the own store');
select throws_ok($$select food.save_promotion(jsonb_build_object('kind','auto','title','Back','percent',10,
  'starts_on', food.manila_today() - 5, 'ends_on', food.manila_today() - 1, 'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef001')))$$,
  '22023', 'bad_dates', 'a promotion cannot end in the past');
select throws_ok($$select food.save_promotion(jsonb_build_object('kind','voucher','title','V','code','ab','percent',10,
  'starts_on', food.manila_today(), 'ends_on', food.manila_today(), 'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef001')))$$,
  '22023', 'bad_code', 'voucher code needs 4 to 20 letters or numbers');
create temp table auto1 as select food.save_promotion(jsonb_build_object('kind','auto','title','Inasal 10% off','percent',10,
  'starts_on', food.manila_today(), 'ends_on', food.manila_today() + 7,
  'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef001', '00000000-0000-0000-0000-0000000ef002'))) j;
create temp table v1 as select food.save_promotion(jsonb_build_object('kind','voucher','title','Launch 30%','code','launch30',
  'percent',30, 'starts_on', food.manila_today(), 'ends_on', food.manila_today() + 7, 'uses_per_customer', 1,
  'claim_limit', 1, 'min_spend_centavos', 15000,
  'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef001', '00000000-0000-0000-0000-0000000ef003'))) j;
create temp table v2 as select food.save_promotion(jsonb_build_object('kind','voucher','title','Small 5%','code','SMALL5',
  'percent',5, 'starts_on', food.manila_today(), 'ends_on', food.manila_today() + 7, 'is_public', false,
  'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef002'))) j;
grant select on auto1, v1, v2 to authenticated;
select is((select j ->> 'code' from v1), 'LAUNCH30', 'codes are stored in capitals');
select throws_ok($$select food.save_promotion(jsonb_build_object('kind','voucher','title','Dup','code','Launch30','percent',10,
  'starts_on', food.manila_today(), 'ends_on', food.manila_today(), 'item_ids', jsonb_build_array('00000000-0000-0000-0000-0000000ef001')))$$,
  '22023', 'code_taken', 'one code per store, any case');
select is(jsonb_array_length(food.my_promotions()), 3, 'the merchant sees their promotions');
select throws_ok($$select food.claim_voucher('00000000-0000-0000-0000-0000000e5001', 'LAUNCH30')$$, '42501', 'not_allowed',
  'a store cannot claim its own voucher');

-- Other merchant cannot touch it.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000e0004","role":"authenticated"}';
select is(jsonb_array_length(food.my_promotions()), 0, 'other stores see none of it');
select throws_ok(format('select food.set_promotion_status(%L, %L)', (select (j ->> 'id') from auto1), 'paused'),
  '42501', null, 'another merchant cannot pause it');

-- Guest store page: auto + public voucher, not the secret code.
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
select is(jsonb_array_length(food.store_promotions('00000000-0000-0000-0000-0000000e5001')), 2,
  'store page lists the auto promo and the public voucher only');
select is((select count(*)::int from jsonb_array_elements(food.store_promotions('00000000-0000-0000-0000-0000000e5001')) e
  where e ? 'code'), 0, 'codes are never on the store page');

-- Customer A.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000e0001","role":"authenticated"}';
select is((food.price_cart('00000000-0000-0000-0000-0000000e5001',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":2},{"menu_item_id":"00000000-0000-0000-0000-0000000ef002","qty":1}]') ->> 'items_total_centavos')::int,
  9000 * 2 + 9000, 'auto 10% off: 100.00 -> 90.00 and 99.99 -> 90.00 (discount rounded down)');
select is((food.price_cart('00000000-0000-0000-0000-0000000e5001',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":2}]', (select (j ->> 'id')::uuid from v1)) ->> 'voucher_refused'),
  'voucher_not_claimed', 'a voucher must be claimed first');
select is((food.claim_voucher('00000000-0000-0000-0000-0000000e5001', ' launch30 ') ->> 'already')::boolean, false, 'claim by code');
select is((food.claim_voucher('00000000-0000-0000-0000-0000000e5001', 'LAUNCH30') ->> 'already')::boolean, true, 'claiming twice is harmless');
select is((food.price_cart('00000000-0000-0000-0000-0000000e5001',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":1}]', (select (j ->> 'id')::uuid from v1)) ->> 'voucher_refused'),
  'voucher_min_spend', 'below the minimum spend the voucher is refused');
select is((food.price_cart('00000000-0000-0000-0000-0000000e5001',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef002","qty":2}]', (select (j ->> 'id')::uuid from v1)) ->> 'voucher_refused'),
  'voucher_no_items', 'a voucher that covers none of the items is refused');
-- No stacking: inasal gets the voucher 30% (not 30+10); halo-halo keeps the auto 10%.
create temp table pc as select food.price_cart('00000000-0000-0000-0000-0000000e5001',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":2},{"menu_item_id":"00000000-0000-0000-0000-0000000ef002","qty":1}]',
  (select (j ->> 'id')::uuid from v1)) j;
select is((select (j ->> 'items_total_centavos')::int from pc), 7000 * 2 + 9000, 'biggest discount per item, no stacking');

-- Place the order with the voucher: server prices, deposit and cash due on the discounted total.
reset role;
create temp table r1 as select food.place_order('00000000-0000-0000-0000-0000000e0001', '018f0000-0000-7000-8000-0000000e0a01', repeat('a', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000e5001', 'quote_id', (select id from qs where n = 1),
    'address_id', '00000000-0000-0000-0000-0000000ead01', 'voucher_id', (select j ->> 'id' from v1),
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000ef003', 'qty', 1)))) as r;
create temp table o1 as select * from food.orders where id = (select (r -> 'body' ->> 'order_id')::uuid from r1);
select is((select items_total_centavos from o1), 140000, 'lechon tray 2,000 -> 1,400 with the voucher');
select is((select discount_centavos from o1), 60000, 'the discount is recorded');
select is((select deposit_centavos from o1), 70000, 'deposit is 50% of the discounted total');
select is((select cash_due_centavos from o1), 140000 + (select delivery_fee_centavos from o1) + 1000 - 70000, 'cash due uses the discounted total');
select is((select list_price_centavos || '/' || unit_price_centavos || '/' || discount_percent from food.order_items
  where order_id = (select id from o1)), '200000/140000/30', 'order line keeps the base price and the percent');
select is((food.place_order('00000000-0000-0000-0000-0000000e0001', '018f0000-0000-7000-8000-0000000e0a02', repeat('b', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000e5001', 'quote_id', (select id from qs where n = 2),
    'address_id', '00000000-0000-0000-0000-0000000ead01', 'voucher_id', (select j ->> 'id' from v1),
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000ef003', 'qty', 1)))) -> 'body') ->> 'code',
  'voucher_used_up', 'once per customer');
-- A cancelled order gives the use back.
update food.orders set status = 'cancelled' where id = (select id from o1);
select is(food.voucher_refusal('00000000-0000-0000-0000-0000000e0001', (select (j ->> 'id')::uuid from v1),
  '00000000-0000-0000-0000-0000000e5001'), null, 'a cancelled order gives the use back');

-- Claim limit 1: customer B cannot claim; secret code works only by typing it.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000e0003","role":"authenticated"}';
select throws_ok($$select food.claim_voucher('00000000-0000-0000-0000-0000000e5001', 'LAUNCH30')$$, '22023', 'voucher_sold_out',
  'claim limit reached');
select throws_ok(format('select food.claim_voucher(%L, null, %L)', '00000000-0000-0000-0000-0000000e5001',
  (select j ->> 'id' from v2)), '22023', 'voucher_not_found', 'a secret voucher cannot be claimed from the list');
select is((food.claim_voucher('00000000-0000-0000-0000-0000000e5001', 'small5') ->> 'percent')::int, 5, 'the secret code works');

-- Paused promotions stop at once.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000e0002","role":"authenticated"}';
select is((food.set_promotion_status((select (j ->> 'id')::uuid from auto1), 'paused') ->> 'live')::boolean, false, 'merchant pauses it');
select is((food.price_cart('00000000-0000-0000-0000-0000000e5001',
  '[{"menu_item_id":"00000000-0000-0000-0000-0000000ef001","qty":1}]') ->> 'discount_centavos')::int, 0, 'paused = full price');

-- The owner deletes the account: promotions end, order history stays (B365-060).
reset role;
insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e0009', '639177000009', '{}');  -- staff
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-0000000e0009';
insert into food.promotions (id, store_id, kind, title, percent, starts_on, ends_on) values
  ('00000000-0000-0000-0000-0000000e9002', '00000000-0000-0000-0000-0000000e5002', 'auto', 'Other promo', 10,
   food.manila_today(), food.manila_today() + 7);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000e0009","role":"authenticated"}';
select is(jsonb_array_length(food.admin_promotions()), 4, 'staff see the promotions of both stores');
reset role;
select is(core.request_deletion('00000000-0000-0000-0000-0000000e0002', 'account') ->> 'ok', 'true', 'the owner deletes the account');
select is((select count(*)::int from food.promotions where store_id = '00000000-0000-0000-0000-0000000e5001'
  and status = 'ended'), 3, 'all their promotions end, active or paused');
select is((select status from food.promotions where id = '00000000-0000-0000-0000-0000000e9002'), 'active',
  'promotions of other stores keep running');
select is((select promotion_id from food.order_items where order_id = (select id from o1)), (select (j ->> 'id')::uuid from v1),
  'the past order keeps its discount record');
select is(food.voucher_refusal('00000000-0000-0000-0000-0000000e0003', (select (j ->> 'id')::uuid from v2),
  '00000000-0000-0000-0000-0000000e5001'), 'voucher_not_live', 'a claimed voucher stops working');
set local role authenticated;
select is((select string_agg(e ->> 'title', ',') from jsonb_array_elements(food.admin_promotions()) e), 'Other promo',
  'staff no longer see the deleted store''s promotions');

select * from finish();
rollback;
