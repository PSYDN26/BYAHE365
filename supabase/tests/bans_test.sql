-- pgTAP: banning a number from one role or everything (B365-077).
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(70);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-0000000ba1' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.sign_in(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
create function pg_temp.roles(n int) returns jsonb language sql as $$ select core.roles_json(pg_temp.u(n)) $$;

-- 1 customer, 2 store owner, 3 rider, 4 super admin, 5 csr, 6 rider + customer
insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(1), '639171130001', '{"display_name":"Ana Customer"}'),
  (pg_temp.u(2), '639171130002', '{"signup_as":"merchant","display_name":"Ben Merchant"}'),
  (pg_temp.u(3), '639171130003', '{"signup_as":"delivery_rider","display_name":"Cy Rider"}'),
  (pg_temp.u(4), '639171130004', '{"display_name":"Dee Staff"}'),
  (pg_temp.u(5), '639171130005', '{"display_name":"Eve Csr"}'),
  (pg_temp.u(6), '639171130006', '{"signup_as":"delivery_rider","display_name":"Flo Rider"}');
update core.account_roles set status = 'active' where user_id in (pg_temp.u(2), pg_temp.u(3), pg_temp.u(6));
insert into core.account_roles (user_id, role, status) values
  (pg_temp.u(3), 'customer', 'active'), (pg_temp.u(6), 'customer', 'active');
update core.profiles set role = 'super_admin' where id = pg_temp.u(4);
update core.profiles set role = 'csr' where id = pg_temp.u(5);
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000ba1c1', pg_temp.u(2), 'live',
  'Ban Test Store', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000ba1c1', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000ba1f1', '00000000-0000-0000-0000-0000000ba1c1', 'Adobo', 12900);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000ba1ad', pg_temp.u(1), '1705205049', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select u, t, u || '/' || t || '-t.webp', 'approved', pg_temp.u(4), now(), 'kyc-v1'
from unnest(array[pg_temp.u(1), pg_temp.u(3), pg_temp.u(6)]) u,
  unnest(core.kyc_required_documents('delivery_rider')) t;
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select pg_temp.u(2), t, pg_temp.u(2) || '/' || t || '-t.webp', 'approved', pg_temp.u(4), now(), 'kyc-v1'
from unnest(core.kyc_required_documents('merchant')) t;

create function pg_temp.order_food(n int) returns uuid language sql as $$
  select ((food.place_order(pg_temp.u(1), ('018f0000-0000-7000-8000-0000000ba1' || lpad(n::text, 2, '0'))::uuid, repeat('b', 64),
    jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000ba1c1', 'address_id', '00000000-0000-0000-0000-0000000ba1ad',
      'quote_id', (core.create_fee_quote(pg_temp.u(1), 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}')).id,
      'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000ba1f1', 'qty', 1)))) -> 'body')
    ->> 'order_id')::uuid $$;
create function pg_temp.order_parcel(n int) returns uuid language sql as $$
  select ((food.place_order(pg_temp.u(1), ('018f0000-0000-7000-8000-0000000ba1' || lpad(n::text, 2, '0'))::uuid, repeat('b', 64),
    jsonb_build_object('quote_id', (core.create_fee_quote(pg_temp.u(1), 'express', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}')).id,
      'recipient_phone', '+639171130099', 'payer', 'sender', 'pickup_text', 'Rizal St', 'dropoff_text', 'Mabini St')) -> 'body')
    ->> 'order_id')::uuid $$;
create temp table o (k text primary key, id uuid);
insert into o values ('ready', pg_temp.order_food(1)), ('way', pg_temp.order_food(2)), ('new', pg_temp.order_food(3)),
  ('parcel', pg_temp.order_parcel(4));
select is((select count(id)::int from o), 4, 'four orders placed');

-- ------------------------------------------------------------ who may ban
select pg_temp.sign_in(5);
select throws_ok($$ select core.admin_ban('delivery_rider', 'fraud', pg_temp.u(3)) $$, '42501', 'not_allowed', 'support staff cannot ban');
select throws_ok($$ select * from core.admin_bans() $$, '42501', 'not_allowed', 'nor see the list');
select pg_temp.sign_in(1);
select throws_ok($$ select core.admin_ban('delivery_rider', 'fraud', pg_temp.u(3)) $$, '42501', 'not_allowed', 'a customer cannot ban');
set local role authenticated;
select throws_ok($$ select * from core.bans $$, '42501', null, 'the table is private');
reset role;
select pg_temp.sign_in(4);
select throws_ok($$ select core.admin_ban('account', 'fraud', pg_temp.u(5)) $$, '42501', 'staff_account', 'staff are not banned here');
select throws_ok($$ select core.admin_ban('customer', 'fraud', pg_temp.u(1)) $$, '22023', 'bad_scope', 'only rider, store owner or everything');
select throws_ok($$ select core.admin_ban('account', 'fraud', null, '09171130001') $$, '22023', 'bad_phone', 'number format checked');

-- ------------------------------------------------------------ rider role
insert into food.rider_presence (rider_id, position, online) values (pg_temp.u(3), 'SRID=4326;POINT(121.18 13.41)', true);
-- A job that is not picked up yet goes back to the other riders.
update food.orders set rider_id = pg_temp.u(3), status = 'ready' where id = (select id from o where k = 'ready');
select is(core.admin_ban_lookup(pg_temp.u(3)) #>> '{work,delivery_rider,to_release}', '1', 'staff see that a job moves');
delete from core.notification_outbox where title = 'New job';
create temp table b as select core.admin_ban('delivery_rider', 'other', pg_temp.u(3)) as r;
select is((select jsonb_array_length(r -> 'released') || '/' || (r ->> 'finishing') from b), '1/false', 'the job was freed');
select is((select status || '/' || coalesce(rider_id::text, 'none') from food.orders where id = (select id from o where k = 'ready')), 'ready/none', 'a ready order is free for other riders');
select ok(exists (select 1 from core.notification_outbox where user_id = pg_temp.u(6) and title = 'New job'), 'other riders hear about the job');
select is((select count(*)::int from core.notification_outbox where user_id = pg_temp.u(3) and title = 'New job'), 0, 'the banned rider does not');
select is(pg_temp.roles(3) ->> 'delivery_rider', 'suspended', 'the Rider app closes at once');
select core.admin_lift_ban((select id from core.bans where user_id = pg_temp.u(3) and ended_at is null), 'Next case');
update food.orders set rider_id = pg_temp.u(3), status = 'accepted' where id = (select id from o where k = 'parcel');
select core.admin_ban('delivery_rider', 'other', pg_temp.u(3));
select is((select status || '/' || coalesce(rider_id::text, 'none') from food.orders where id = (select id from o where k = 'parcel')), 'placed/none', 'a parcel looks for a rider again');
select is((select count(*)::int from core.notification_outbox where user_id = pg_temp.u(1) and body like '%another rider%'), 2, 'the customer is told');
select is((select count(*)::int from core.notification_outbox where user_id = pg_temp.u(1) and body like '%deposit%'), 0, 'and gets no wrong message');
select core.admin_lift_ban((select id from core.bans where user_id = pg_temp.u(3) and ended_at is null), 'Next case');
-- A picked-up order is delivered first.
update food.orders set rider_id = pg_temp.u(3), status = 'picked_up' where id = (select id from o where k = 'way');
select is(core.admin_ban_lookup(null, '+639171130003') #>> '{work,delivery_rider,to_finish}', '1', 'staff see the delivery that is finished first (by number)');
truncate b; insert into b select core.admin_ban('delivery_rider', 'cash_not_returned', pg_temp.u(3), null, null, 'Kept 900 pesos');
select is((select status::text from core.account_roles where user_id = pg_temp.u(3) and role = 'delivery_rider'), 'suspended', 'the role is banned');
select is((select r ->> 'finishing' from b), 'true', 'staff hear that one delivery goes on');
select is((select rider_id from food.orders where id = (select id from o where k = 'way')), pg_temp.u(3), 'the picked-up order stays with the rider');
select is((select online from food.rider_presence where rider_id = pg_temp.u(3)), false, 'off duty');
select is(core.has_role(pg_temp.u(3), 'delivery_rider'), false, 'no new jobs');
select is(food.rider_grab(pg_temp.u(3), '018f0000-0000-7000-8000-0000000ba150', (select id from o where k = 'ready')) #>> '{body,code}', 'not_rider', 'taking a job is refused');
select is(pg_temp.roles(3) ->> 'delivery_rider', 'active', 'the app stays open for the last delivery');
select is(food.order_move(pg_temp.u(3), '018f0000-0000-7000-8000-0000000ba151', (select id from o where k = 'way'), 'picked_up', 'delivered') #>> '{body,status}', 'delivered', 'the last delivery can be finished');
select is(pg_temp.roles(3) ->> 'delivery_rider', 'suspended', 'then the Rider app closes');
select is(pg_temp.roles(3) ->> 'customer', 'active', 'the customer role goes on');
select ok(exists (select 1 from core.notification_outbox where user_id = pg_temp.u(3) and body like 'Your last delivery is done%'), 'the rider is told');
select ok(food.rider_cash_owed(pg_temp.u(3)) > 0, 'cash is still owed');
select throws_ok($$ select core.admin_ban('delivery_rider', 'fraud', pg_temp.u(3)) $$, '23505', 'already_banned', 'one running ban per role');

-- The person: reason yes, staff note no, one request for a review.
select pg_temp.sign_in(3);
set local role authenticated;
select is(core.my_bans() -> 0 ->> 'reason', 'cash_not_returned', 'the person sees the reason');
select ok(core.my_bans()::text not like '%900 pesos%', 'not the staff note');
select ok((core.my_bans() -> 0 ->> 'cash_owed_centavos')::int > 0, 'and the cash still owed');
select is(core.add_my_role('delivery_rider')::text, 'suspended', 'applying again changes nothing');
select lives_ok($$ select core.appeal_ban((core.my_bans() -> 0 ->> 'id')::bigint, 'I gave the cash to the office.') $$, 'asks for a review');
select throws_ok($$ select core.appeal_ban((core.my_bans() -> 0 ->> 'id')::bigint, 'Again please') $$, 'P0002', 'cannot_appeal', 'only once');
reset role;
select pg_temp.sign_in(1);
select throws_ok($$ select core.appeal_ban((select id from core.bans where user_id = pg_temp.u(3) and ended_at is null), 'Not my ban') $$, 'P0002', 'cannot_appeal', 'only the banned person');

select pg_temp.sign_in(4);
select is((select appeal from core.admin_bans('0917 113 0003')), 'I gave the cash to the office.', 'staff find it by number');
select throws_ok($$ select core.admin_lift_ban((select id from core.bans where user_id = pg_temp.u(3) and ended_at is null), '') $$, '22023', 'reason_required', 'lifting needs a note');
select lives_ok($$ select core.admin_lift_ban((select id from core.bans where user_id = pg_temp.u(3) and ended_at is null), 'Cash received') $$, 'lift the ban');
select is(pg_temp.roles(3) ->> 'delivery_rider', 'active', 'approved documents: rider again, no new review');
select is((select count(*)::int from core.admin_bans(null, true)), 3, 'the ended ban stays in the history');

-- ------------------------------------------------- a role the person never had
select core.admin_ban('merchant', 'fraud', null, '+639171130001', 7);
select is(pg_temp.roles(1), '{"customer":"active","merchant":"suspended"}'::jsonb, 'banned from a role the person never had');
select pg_temp.sign_in(1);
select is(core.add_my_role('merchant')::text, 'suspended', 'cannot apply for it');
select is((select count(*)::int from food.orders where customer_id = pg_temp.u(1) and status = 'cancelled'), 0, 'own orders are not touched');
update core.bans set ends_at = now() where user_id = pg_temp.u(1);
select is(core.end_due_bans(), 1, 'a ban with an end date ends by itself');
select is(pg_temp.roles(1) ->> 'merchant', 'pending_review', 'no approved documents: the application goes on');

-- ------------------------------------------------------------ store owner
select pg_temp.sign_in(4);
update food.orders set rider_id = null, deposit_centavos = 5000 where id = (select id from o where k = 'ready');
truncate b; insert into b select core.admin_ban('merchant', 'food_safety', pg_temp.u(2));
select is((select status || '/' || accepting_orders from food.stores where owner_id = pg_temp.u(2)), 'paused/false', 'the store is hidden');
select is((select count(*)::int from food.orders where id in (select id from o where k in ('ready', 'new')) and status = 'cancelled'), 2, 'its open orders are cancelled');
select is((select jsonb_array_length(r -> 'deposits') from b), 1, 'staff see which customer paid a deposit');
select throws_ok($$ select food.admin_set_store_status('00000000-0000-0000-0000-0000000ba1c1', 'live') $$, '23514', 'owner_not_active', 'cannot go live while banned');
-- Approved under older document rules: one paper is missing today.
delete from core.kyc_documents where user_id = pg_temp.u(2) and doc_type = 'bir_2303';
select core.admin_ban('account', 'repeated_violations', pg_temp.u(2));
select core.admin_lift_ban((select id from core.bans where user_id = pg_temp.u(2) and scope = 'merchant' and ended_at is null), 'Checked');
select is((select status::text from core.account_roles where user_id = pg_temp.u(2) and role = 'merchant'), 'active', 'an approved store owner needs no new review');
select is((select status::text from food.stores where owner_id = pg_temp.u(2)), 'paused', 'the total ban still hides the store');
select core.admin_lift_ban((select id from core.bans where user_id = pg_temp.u(2) and scope = 'account' and ended_at is null), 'Checked');
select is((select status || '/' || accepting_orders from food.stores where owner_id = pg_temp.u(2)), 'live/false', 'then it is back, the owner switches it on');

-- ------------------------------------------------------------ everything
insert into o values ('mine', pg_temp.order_parcel(5));
insert into auth.sessions (id, user_id) values (gen_random_uuid(), pg_temp.u(1)), (gen_random_uuid(), pg_temp.u(6));
select core.admin_ban('account', 'fake_orders', pg_temp.u(1));
select is((select status::text from food.orders where id = (select id from o where k = 'mine')), 'cancelled', 'orders nobody started are cancelled');
select is(pg_temp.roles(1) ->> 'customer', 'suspended', 'every role is closed');
select is((select count(*)::int from auth.sessions where user_id = pg_temp.u(1)), 0, 'signed out everywhere');
select core.admin_set_account_status(pg_temp.u(6), 'suspended', 'Old button');
select is((select scope || '/' || note from core.bans where user_id = pg_temp.u(6)), 'account/Old button', 'the older hold is a ban too');
select core.admin_set_account_status(pg_temp.u(6), 'active');
select is((select status::text from core.profiles where id = pg_temp.u(6)), 'active', 'and ends the same way');

-- ------------------------------------------------- deleting does not end a ban
select is(core.request_deletion(pg_temp.u(1), 'account') ->> 'ok', 'true', 'a banned person can delete the account');
update core.account_deletions set erase_after = now() where user_id = pg_temp.u(1);
select core.run_retention();
select is((select concat(user_id, phone_last4, note) from core.bans where scope = 'account' and reason = 'fake_orders'), '', 'only the reason, dates and hash stay');
select ok((select purge_after between now() + interval '4 years 11 months' and now() + interval '5 years' from core.bans where reason = 'fake_orders'), 'for 5 years');
update auth.users set phone = null where id = pg_temp.u(1);
insert into auth.users (id, phone, raw_user_meta_data) values (pg_temp.u(7), '639171130001', '{"display_name":"Ana Again"}');
select is((select status::text from core.profiles where id = pg_temp.u(7)), 'suspended', 'the same number is banned again at sign-up');
select is((select user_id from core.bans where reason = 'fake_orders'), pg_temp.u(7), 'the ban belongs to the new account');
select core.admin_lift_ban((select id from core.bans where reason = 'fake_orders'), 'Appeal accepted');
select is((select count(*)::int from core.banned_keys where scope = 'account'), 0, 'lifting removes the hashes too');
select is(pg_temp.roles(7) ->> 'customer', 'active', 'and opens the new account');

-- ------------------------------------------------- a number with no account
select core.admin_ban('delivery_rider', 'fraud', null, '+639171130088');
select is((select concat_ws('|', public_id, phone, phone_last4) from core.admin_bans('09171130088')), '0088', 'only the last digits are kept');
insert into auth.users (id, phone, raw_user_meta_data) values (pg_temp.u(8), '639171130088', '{"signup_as":"delivery_rider","display_name":"Gil"}');
select is(pg_temp.roles(8), '{"delivery_rider":"suspended"}'::jsonb, 'signing up in the Rider app shows the ban');
select pg_temp.sign_in(8);
select is(core.add_my_role('customer')::text, 'active', 'the same person may still be a customer');

select * from finish();
rollback;
