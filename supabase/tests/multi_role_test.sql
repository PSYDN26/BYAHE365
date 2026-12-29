-- pgTAP: one number, several roles (Dec 22 2026). Roles per account,
-- add role without a code, staff numbers separate, KYC per role,
-- conflict-of-interest checks.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(41);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000009a01', '639178880001', '{}'),                              -- customer
  ('00000000-0000-0000-0000-000000009a02', '639178880002', '{"signup_as":"merchant"}'),        -- merchant (+ rider, + customer)
  ('00000000-0000-0000-0000-000000009a03', '639178880003', '{"signup_as":"delivery_rider"}'),  -- rider
  ('00000000-0000-0000-0000-000000009a04', '639178880004', '{}'),                              -- staff
  ('00000000-0000-0000-0000-000000009a05', '639178880005', '{}');                              -- super admin
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-000000009a04';
delete from core.account_roles where user_id in ('00000000-0000-0000-0000-000000009a04', '00000000-0000-0000-0000-000000009a05');
update core.profiles set role = 'super_admin' where id = '00000000-0000-0000-0000-000000009a05';

-- 1) Sign-up makes one role row; the account itself is active.
select is((select string_agg(role::text || '/' || status::text, ',') from core.account_roles
  where user_id = '00000000-0000-0000-0000-000000009a02'), 'merchant/pending_review', 'merchant sign-up: one pending role');
select is((select status::text from core.profiles where id = '00000000-0000-0000-0000-000000009a02'), 'active', 'account itself is active');
select ok(not core.has_role('00000000-0000-0000-0000-000000009a02', 'merchant'), 'pending merchant has no active role yet');

-- 2) Add roles without an SMS code.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a02","role":"authenticated"}';
select is(core.add_my_role('customer')::text, 'active', 'customer role is active at once');
select is(core.add_my_role('delivery_rider')::text, 'pending_review', 'rider role waits for review');
select is(core.add_my_role('customer')::text, 'active', 'adding twice is harmless');
select throws_ok($$select core.add_my_role('super_admin')$$, '22023', 'bad_role', 'staff roles cannot be added');
select is(core.my_roles(), '{"customer":"active","merchant":"pending_review","delivery_rider":"pending_review"}'::jsonb, 'my_roles lists every role');
select is((select count(*)::int from core.account_roles), 3, 'user sees only own role rows');
select throws_ok($$insert into core.account_roles (user_id, role, status) values ('00000000-0000-0000-0000-000000009a02', 'merchant', 'active')$$,
  '42501', null, 'apps cannot write roles directly');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a04","role":"authenticated"}';
select throws_ok($$select core.add_my_role('customer')$$, '42501', 'staff_account', 'staff numbers stay separate');
reset role;

-- 3) Access token carries every role.
select is(core.custom_access_token_hook('{"user_id":"00000000-0000-0000-0000-000000009a02","claims":{}}') -> 'claims' -> 'app_roles',
  '{"customer":"active","merchant":"pending_review","delivery_rider":"pending_review"}'::jsonb, 'hook adds app_roles');
select is(core.custom_access_token_hook('{"user_id":"00000000-0000-0000-0000-000000009a04","claims":{}}') -> 'claims' -> 'app_roles',
  '{"admin_manager":"active"}'::jsonb, 'staff token has only the staff role');

-- 4) Staff guard and super admin role changes.
select throws_ok($$insert into core.account_roles (user_id, role, status) values ('00000000-0000-0000-0000-000000009a04', 'customer', 'active')$$,
  '42501', 'staff_account', 'staff cannot hold a customer role');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a05","role":"authenticated"}';
select throws_ok($$select core.admin_set_role('00000000-0000-0000-0000-000000009a02', 'csr')$$,
  '42501', 'partner_roles_in_use', 'a merchant/rider number cannot become staff');
select lives_ok($$select core.admin_set_role('00000000-0000-0000-0000-000000009a01', 'csr')$$, 'customer number can become staff');
reset role;
select is((select count(*)::int from core.account_roles where user_id = '00000000-0000-0000-0000-000000009a01'), 0,
  'new staff loses the customer role');
-- Put the customer back for the order tests.
update core.profiles set role = 'customer' where id = '00000000-0000-0000-0000-000000009a01';
insert into core.account_roles (user_id, role, status) values ('00000000-0000-0000-0000-000000009a01', 'customer', 'active');

-- 5) KYC per role: an ID and selfie approved for the customer role count for the rider role.
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select u, t, u || '/' || t || '-t.webp', 'approved', '00000000-0000-0000-0000-000000009a04', now(), 'kyc-v1'
from unnest(array['00000000-0000-0000-0000-000000009a01', '00000000-0000-0000-0000-000000009a02']::uuid[]) u,
     unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
-- Approved before B365-081 means that staff also met the person (its migration fills this in).
insert into kyc_private.live_checks (doc_id) select id from core.kyc_documents
where doc_type = 'selfie' and user_id = '00000000-0000-0000-0000-000000009a02';
insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version)
select '00000000-0000-0000-0000-000000009a02', t, '00000000-0000-0000-0000-000000009a02/' || t || '-t.webp', 'kyc-v1'
from unnest(array['drivers_license', 'vehicle_or_cr', 'nbi_clearance']::core.kyc_doc_type[]) t;
insert into storage.objects (bucket_id, name)
  select 'kyc', storage_path from core.kyc_documents where user_id = '00000000-0000-0000-0000-000000009a02';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a04","role":"authenticated","aal":"aal2"}';
select is((select jsonb_array_length(c -> 'documents') from jsonb_array_elements(core.kyc_review_queue()) c
  where c ->> 'user_id' = '00000000-0000-0000-0000-000000009a02'), 3, 'rider case shows only the 3 new documents');
select lives_ok($$select core.review_kyc_person('00000000-0000-0000-0000-000000009a02',
  array(select id from core.kyc_documents where user_id = '00000000-0000-0000-0000-000000009a02' and status = 'submitted'),
  '{}', true, false, false)$$, 'no face check needed when ID and selfie were approved before');
reset role;
select ok(core.has_role('00000000-0000-0000-0000-000000009a02', 'delivery_rider'), 'rider role is active after review');
select ok(not core.has_role('00000000-0000-0000-0000-000000009a02', 'merchant'), 'merchant role is still pending');

-- 6) Conflict of interest.
update core.account_roles set status = 'active' where user_id in ('00000000-0000-0000-0000-000000009a02', '00000000-0000-0000-0000-000000009a03');
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-00000000c9a2', '00000000-0000-0000-0000-000000009a02', 'live',
  'Sariling Tindahan', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-00000000c9a2', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-00000000f9a2', '00000000-0000-0000-0000-00000000c9a2', 'Adobo', 12000);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-00000000ad91', '00000000-0000-0000-0000-000000009a01', '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)'),
  ('00000000-0000-0000-0000-00000000ad92', '00000000-0000-0000-0000-000000009a02', '1705205049', 'Mabini St. 7', 'SRID=4326;POINT(121.1966 13.4235)');
create temp table mq as select
  core.create_fee_quote('00000000-0000-0000-0000-000000009a01', 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') as c,
  core.create_fee_quote('00000000-0000-0000-0000-000000009a02', 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}') as m;
create temp table mq_ids as select
  (select id from core.fee_quotes where user_id = '00000000-0000-0000-0000-000000009a01') as c,
  (select id from core.fee_quotes where user_id = '00000000-0000-0000-0000-000000009a02') as m;

create temp table mo as select ((food.place_order('00000000-0000-0000-0000-000000009a01', '018f0000-0000-7000-8000-0000000099a1', repeat('d', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-00000000c9a2', 'quote_id', (select c from mq_ids),
    'address_id', '00000000-0000-0000-0000-00000000ad91',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f9a2', 'qty', 1)))) -> 'body') ->> 'order_id')::uuid as id;
select isnt((select id from mo), null, 'a customer orders from the store');
update food.orders set status = 'accepted' where id = (select id from mo);
grant select on mo to authenticated;
insert into food.rider_presence (rider_id, position) values
  ('00000000-0000-0000-0000-000000009a02', 'SRID=4326;POINT(121.1803 13.4115)'),
  ('00000000-0000-0000-0000-000000009a03', 'SRID=4326;POINT(121.1803 13.4115)');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a02","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 0, 'the store owner does not see their own store''s job');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a03","role":"authenticated"}';
select is((select count(*)::int from food.rider_pool()), 1, 'another rider sees the job');
reset role;
select is(food.rider_grab('00000000-0000-0000-0000-000000009a02', '018f0000-0000-7000-8000-0000000099b1', (select id from mo)) -> 'body' ->> 'code',
  'own_order', 'the store owner cannot take their own store''s job');

-- 7) B365-056: the owner orders from their own store with the same number.
create temp table oo as select ((food.place_order('00000000-0000-0000-0000-000000009a02', '018f0000-0000-7000-8000-0000000099a2', repeat('e', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-00000000c9a2', 'quote_id', (select m from mq_ids),
    'address_id', '00000000-0000-0000-0000-00000000ad92',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-00000000f9a2', 'qty', 1)))) -> 'body') ->> 'order_id')::uuid as id;
grant select on oo to authenticated;
select isnt((select id from oo), null, 'the owner orders from their own store');
select is((select data ->> 'to_app' from core.notification_outbox where title like 'New order%'
  and data ->> 'order_id' = (select id::text from oo)), 'web', 'the store alert goes to the store page');

create function pg_temp.mv(k int, u text, f text, t text) returns text language sql as $$
  select coalesce(r -> 'body' ->> 'code', r -> 'body' ->> 'status') from food.order_move(
    ('00000000-0000-0000-0000-000000009a' || u)::uuid, ('018f0000-0000-7000-8000-0000000098' || lpad(k::text, 2, '0'))::uuid,
    (select id from oo), f::food.order_status, t::food.order_status,
    p_prep_minutes => case when t = 'accepted' then 10 end) r
$$;
select is(pg_temp.mv(1, '01', 'placed', 'accepted'), 'not_allowed', 'another customer cannot accept it');
select is(food.mark_items_unavailable('00000000-0000-0000-0000-000000009a02', (select id from oo), '{}') ->> 'http_status',
  '200', 'the owner can still mark items as the store');
select is(pg_temp.mv(2, '02', 'placed', 'accepted'), 'accepted', 'the owner accepts as the store');
select is((select actor::text from food.order_events where order_id = (select id from oo) and to_status = 'accepted'),
  'merchant', 'the step is saved under the store role');
select is((select data ->> 'to_app' from core.notification_outbox where body like '%The store confirmed your order.%'
  and data ->> 'order_id' = (select id::text from oo)), 'customer', 'the customer alert goes to the Customer app');

-- Chat: each side is told apart.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a02","role":"authenticated"}';
select lives_ok($$select food.send_message((select id from oo), 'as customer')$$, 'she writes as the customer');
select lives_ok($$select food.send_message((select id from oo), 'as store', p_as => 'merchant')$$, 'she writes as the store');
reset role;
select is((select string_agg(sender::text, ',' order by id) from food.order_messages
  where order_id = (select id from oo) and kind = 'text'), 'customer,merchant', 'the chat shows who wrote');
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a01","role":"authenticated"}';
select throws_ok($$select food.send_message((select id from mo), 'fake store', p_as => 'merchant')$$, '42501', 'chat_closed',
  'a customer cannot write as a store they do not own');
reset role;

select is(pg_temp.mv(3, '02', 'accepted', 'preparing'), 'preparing', 'the store prepares it');
select is(pg_temp.mv(4, '02', 'preparing', 'ready'), 'ready', 'the store marks it ready');
select is(food.rider_grab('00000000-0000-0000-0000-000000009a02', '018f0000-0000-7000-8000-0000000099b2', (select id from oo)) -> 'body' ->> 'code',
  'own_order', 'the owner still cannot deliver it');
select is(food.rider_grab('00000000-0000-0000-0000-000000009a03', '018f0000-0000-7000-8000-0000000099b3', (select id from oo)) -> 'body' ->> 'status',
  'ready', 'another rider takes the job');
update food.orders set status = 'delivered' where id = (select id from oo);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000009a02","role":"authenticated"}';
select throws_ok($$select food.rate_order((select id from oo), 5)$$, '42501', 'own_store', 'no rating for your own store');
reset role;

select * from finish();
rollback;
