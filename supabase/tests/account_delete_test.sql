-- pgTAP: closing an account or one role, the 30-day wait, and what is erased
-- when (B365-063, D44 "Balanced").
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(65);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-0000000de1' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.sign_in(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
create function pg_temp.due(n int) returns void language sql as $$
  update core.account_deletions set erase_after = now() where user_id = pg_temp.u(n) $$;

insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(1), '639171120001', '{"display_name":"Ana Customer"}'),
  (pg_temp.u(2), '639171120002', '{"signup_as":"merchant","display_name":"Ben Merchant"}'),
  (pg_temp.u(3), '639171120003', '{"signup_as":"delivery_rider","display_name":"Cy Rider"}'),
  (pg_temp.u(4), '639171120004', '{"display_name":"Dee Staff"}');
update core.account_roles set status = 'active' where user_id in (pg_temp.u(2), pg_temp.u(3));
insert into core.account_roles (user_id, role, status) values
  (pg_temp.u(2), 'customer', 'active'), (pg_temp.u(3), 'customer', 'active');
update core.profiles set role = 'super_admin' where id = pg_temp.u(4);
insert into food.stores (id, owner_id, status, name, barangay_code, street, location, phone, description)
values ('00000000-0000-0000-0000-0000000de1c1', pg_temp.u(2), 'live',
  'Delete Test Store', '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)', '+639171120002', 'Lutong bahay');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000de1c1', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000de1f1', '00000000-0000-0000-0000-0000000de1c1', 'Adobo', 12900);
insert into food.promotions (store_id, kind, title, percent, starts_on, ends_on) values
  ('00000000-0000-0000-0000-0000000de1c1', 'auto', 'Ten off', 10, current_date, current_date + 5);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000de1ad', pg_temp.u(1), '1705205001', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select pg_temp.u(1), t, pg_temp.u(1) || '/' || t || '-t.webp', 'approved', pg_temp.u(4), now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version)
select pg_temp.u(2), t, pg_temp.u(2) || '/' || t || '-t.webp', 'kyc-v1'
from unnest(array['government_id', 'business_permit']::core.kyc_doc_type[]) t;
insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version)
select pg_temp.u(3), t, pg_temp.u(3) || '/' || t || '-t.webp', 'kyc-v1'
from unnest(array['government_id', 'selfie', 'drivers_license']::core.kyc_doc_type[]) t;
insert into storage.objects (bucket_id, name) values
  ('kyc', pg_temp.u(1) || '/government_id-t.webp'), ('kyc', pg_temp.u(1) || '/selfie-t.webp'),
  ('kyc', pg_temp.u(3) || '/drivers_license-t.webp'),
  ('media', '00000000-0000-0000-0000-0000000de1c1/logo.webp');

create temp table q as select (core.create_fee_quote(pg_temp.u(1), 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}')).id;
create temp table o as select ((food.place_order(pg_temp.u(1), '018f0000-0000-7000-8000-0000000de101', repeat('d', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000de1c1', 'quote_id', (select id from q),
    'address_id', '00000000-0000-0000-0000-0000000de1ad',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000de1f1', 'qty', 1)))) -> 'body') ->> 'order_id')::uuid as id;
update food.orders set rider_id = pg_temp.u(3) where id = (select id from o);

-- ------------------------------------------------------------- refusals
select is(core.request_deletion(pg_temp.u(1), 'account') ->> 'code', 'open_orders', 'customer with an open order cannot delete');
select is(core.request_deletion(pg_temp.u(2), 'account') ->> 'code', 'open_orders', 'store owner with an open order cannot delete');
select is(core.request_deletion(pg_temp.u(2), 'merchant') ->> 'code', 'open_orders', 'store with an open order cannot close');
select is(core.request_deletion(pg_temp.u(3), 'delivery_rider') ->> 'code', 'open_orders', 'rider on a job cannot stop');
select is(core.request_deletion(pg_temp.u(4), 'account') ->> 'code', 'staff_account', 'staff cannot delete themselves');
select is(core.request_deletion(pg_temp.u(1), 'merchant') ->> 'code', 'no_role', 'cannot close a role the account does not have');
select is(core.request_deletion(pg_temp.u(1), 'x') ->> 'code', 'bad_scope', 'unknown choice refused');

update food.orders set status = 'delivered', note = 'Ring twice' where id = (select id from o);

-- ------------------------------------------- whole account: lock, then keep
select is(core.request_deletion(pg_temp.u(1), 'account') ->> 'ok', 'true', 'customer can delete after the order is done');
select is((select status::text from core.profiles where id = pg_temp.u(1)), 'deleted', 'account is locked');
select is((select phone from core.profiles where id = pg_temp.u(1)), '+639171120001', 'nothing is erased yet');
select is(core.request_deletion(pg_temp.u(1), 'account') ->> 'erase_on',
  (select to_jsonb(erase_after) #>> '{}' from core.account_deletions where user_id = pg_temp.u(1)), 'asking twice keeps the first date');
select is(core.erase_closed(), 0, 'not erased before 30 days');
select ok((select erase_after = now() + interval '30 days' from core.account_deletions where user_id = pg_temp.u(1)), 'erase date is 30 days away');

select pg_temp.sign_in(1);
set local role authenticated;
select is(jsonb_array_length(core.my_closings()), 1, 'the person sees the closing');
select throws_ok($$ select * from core.account_deletions $$, '42501', null, 'the table itself is private');
select lives_ok($$ select core.keep_account('account') $$, 'keep my account');
select throws_ok($$ select core.keep_account('account') $$, 'P0002', 'nothing_to_keep', 'only once');
reset role;
select is((select status::text from core.profiles where id = pg_temp.u(1)), 'active', 'account works again');

-- Staff suspends a closing account: it stays closed and comes back suspended.
select core.request_deletion(pg_temp.u(1), 'account');
update core.profiles set status = 'suspended' where id = pg_temp.u(1);
select is((select status::text from core.profiles where id = pg_temp.u(1)), 'deleted', 'suspending does not reopen a closing account');
select is((select before ->> 'status' from core.account_deletions where user_id = pg_temp.u(1) and cancelled_at is null), 'suspended', 'the hold is remembered');
update core.profiles set status = 'active' where id = pg_temp.u(1);

-- --------------------------------------------------- whole account: day 30
select pg_temp.due(1);
insert into food.message_reports (order_id, reporter_id, reason) values ((select id from o), pg_temp.u(1), 'Test report');
insert into food.store_ratings (order_id, store_id, customer_id, stars, note)
values ((select id from o), '00000000-0000-0000-0000-0000000de1c1', pg_temp.u(1), 5, 'From Ana');
select is((core.run_retention() ->> 'accounts')::int, 1, 'erased on day 30');
select is((select concat(display_name, phone) from core.profiles where id = pg_temp.u(1)), '', 'name and number erased');
select is((select raw_user_meta_data from auth.users where id = pg_temp.u(1)), '{}'::jsonb, 'name in the sign-in erased');
select is((select count(*)::int from core.addresses where user_id = pg_temp.u(1)), 0, 'saved addresses erased');
select is((select count(*)::int from core.kyc_documents where user_id = pg_temp.u(1)), 0, 'customer ID documents erased');
select is((select count(*)::int from core.erase_files where bucket = 'kyc' and path like pg_temp.u(1) || '/%'), 2, 'customer ID photos queued');
select is((select stars::text || coalesce(note, '-') from food.store_ratings where order_id = (select id from o)), '5-', 'stars stay, the note goes');
select ok((select personal_erased_at is null from food.orders where id = (select id from o)), 'an open report holds the order details');
update food.message_reports set status = 'closed' where order_id = (select id from o);
select core.run_retention();
select is((select concat_ws('|', dropoff_text, note, dropoff_landmark) from food.orders where id = (select id from o)),
  core.barangay_only((select 'x, ' || name from core.psgc where code = '1705205001')), 'only the barangay stays on the order');
select ok((select dropoff_text not like '%Mabini%' from food.orders where id = (select id from o)), 'street is gone');
select ok((select extensions.st_distance(dropoff, 'SRID=4326;POINT(121.1966 13.4235)'::extensions.geography) > 100
  from food.orders where id = (select id from o)), 'pin is no longer exact');
select is((select polyline6 from core.fee_quotes where id = (select id from q)), '', 'route line erased');
select is((select items_total_centavos > 0 and distance_m = 3100 from food.orders x join core.fee_quotes f on f.id = x.quote_id
  where x.id = (select id from o)), true, 'money and distance stay');
select pg_temp.sign_in(1);
select throws_ok($$ select core.keep_account('account') $$, 'P0002', 'nothing_to_keep', 'too late to keep after erasing');
select throws_ok($$ update core.profiles set status = 'active' where id = pg_temp.u(1) $$, '42501', 'account_closed', 'an erased account cannot be reopened');
select is(core.barangay_only('12 Secret St, House of Ana'), 'Address erased', 'unknown address text is erased');

-- -------------------------------------------------- one role: stop riding
update food.orders set cash_due_centavos = 20000 + rider_pay_centavos + food.store_cash(orders) where id = (select id from o);
select is(food.rider_cash_owed(pg_temp.u(3)), 20000, 'rider holds company cash');
select is(core.request_deletion(pg_temp.u(3), 'delivery_rider') ->> 'ok', 'true', 'rider can still ask');
select is(core.roles_json(pg_temp.u(3)), '{"customer": "active", "delivery_rider": "deleted"}'::jsonb, 'only the rider role is locked');
select is(core.has_role(pg_temp.u(3), 'delivery_rider'), false, 'no more jobs');
select is(core.request_deletion(pg_temp.u(3), 'account') ->> 'ok', 'true', 'then the whole account too');
select pg_temp.sign_in(3);
select lives_ok($$ select core.keep_account('account') $$, 'keeps the account');
select pg_temp.due(3);
select is(core.erase_closed(), 0, 'erasing waits for the cash');
select pg_temp.sign_in(4);
select is((select count(*)::int from food.admin_rider_cash() c where c.rider_id = pg_temp.u(3)), 1, 'rider stays on the staff cash list');
insert into food.rider_remittances (rider_id, amount_centavos, recorded_by) values (pg_temp.u(3), 20000, pg_temp.u(4));
select is(core.erase_closed(), 1, 'erased after the cash is settled');
select is(core.roles_json(pg_temp.u(3)), '{"customer": "active"}'::jsonb, 'customer role stays');
select is((select role::text || display_name from core.profiles where id = pg_temp.u(3)), 'customerCy Rider', 'name stays with the customer account');
select is((select string_agg(doc_type::text, ',' order by doc_type::text) from core.kyc_documents where user_id = pg_temp.u(3) and purge_after is not null),
  'drivers_license', 'only the rider documents get an end date');
select is((select legal_name || role from core.closed_partners where user_id = pg_temp.u(3)), 'Cy Riderdelivery_rider', 'rider details kept for claims');
select ok((select purge_after = closed_at + interval '2 years' from core.closed_partners where user_id = pg_temp.u(3)), 'for 2 years');

-- -------------------------------------------------- one role: close my store
select is(core.request_deletion(pg_temp.u(2), 'merchant') ->> 'ok', 'true', 'owner closes the store');
select is((select s.status || '/' || p.status from food.stores s join food.promotions p on p.store_id = s.id where s.owner_id = pg_temp.u(2)),
  'paused/ended', 'store hidden and promotion ended at once');
select pg_temp.sign_in(2);
select core.keep_account('merchant');
select is((select status::text || accepting_orders from food.stores where owner_id = pg_temp.u(2)), 'livetrue', 'keeping it puts the store back');
select core.request_deletion(pg_temp.u(2), 'merchant');
update core.account_roles set status = 'suspended' where user_id = pg_temp.u(2) and role = 'merchant';
select pg_temp.due(2);
select core.run_retention();
select is((select concat_ws('|', name, street, phone, description) from food.stores where owner_id = pg_temp.u(2)), 'Delete Test Store|Closed store', 'store page erased, name stays');
select is((select count(*)::int from food.menu_items where store_id = '00000000-0000-0000-0000-0000000de1c1'), 0, 'menu erased');
select is((select name from food.order_items where order_id = (select id from o)), 'Adobo', 'order lines stay');
select is((select count(*)::int from core.erase_files where bucket = 'media'), 1, 'store pictures queued');
select is((select stores -> 0 ->> 'street' from core.closed_partners where user_id = pg_temp.u(2)), 'Rizal St.', 'business details kept for claims');

-- ------------------------------------------------------------- bans hold
insert into core.account_roles (user_id, role, status) values (pg_temp.u(2), 'merchant', 'pending_review');
select is((select status::text from core.account_roles where user_id = pg_temp.u(2) and role = 'merchant'), 'suspended',
  'a suspended merchant cannot start again by deleting');

-- ---------------------------------------------------------- end dates
update core.kyc_documents set purge_after = now() where user_id = pg_temp.u(3) and doc_type = 'drivers_license';
update food.orders set placed_at = now() - interval '200 days' where id = (select id from o);
select core.run_retention();
select is((select count(*)::int from core.kyc_documents where user_id = pg_temp.u(3)), 2, 'expired rider document erased, customer ones stay');
select is((select count(*)::int from core.erase_files where path = pg_temp.u(3) || '/drivers_license-t.webp'), 1, 'its photo is queued');
select is((select count(*)::int from food.order_messages where order_id = (select id from o)), 0, 'chat erased after 180 days');
update food.orders set placed_at = now() - interval '8 years' where id = (select id from o);
select core.run_retention();
select is((select count(*)::int from food.orders where id = (select id from o)), 0, 'order erased after 7 years');
select is(food.rider_cash_owed(pg_temp.u(3)), 0, 'the rider balance does not change when an old order goes');
select throws_ok($$ delete from core.audit_log $$, '42501', 'audit_log is append-only', 'audit log is still append-only');

select * from finish();
rollback;
