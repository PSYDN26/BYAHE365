-- pgTAP: account deletion works for people with orders, keeps order history,
-- removes personal data, keeps partner ID documents 1 year (Dec 24).
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(12);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000de101', '639171120001', '{}'),                          -- customer
  ('00000000-0000-0000-0000-0000000de102', '639171120002', '{"signup_as":"merchant"}');    -- merchant
update core.account_roles set status = 'active' where user_id = '00000000-0000-0000-0000-0000000de102';
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000de1c1', '00000000-0000-0000-0000-0000000de102', 'live',
  'Delete Test Store', '1705205001', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
insert into food.store_hours (store_id, weekday, opens, closes)
select '00000000-0000-0000-0000-0000000de1c1', d, '00:00', '23:59:59' from generate_series(0, 6) d;
insert into food.menu_items (id, store_id, name, price_centavos) values
  ('00000000-0000-0000-0000-0000000de1f1', '00000000-0000-0000-0000-0000000de1c1', 'Adobo', 12900);
insert into core.addresses (id, user_id, barangay_code, street, location) values
  ('00000000-0000-0000-0000-0000000de1ad', '00000000-0000-0000-0000-0000000de101', '1705205001', 'Mabini St. 5', 'SRID=4326;POINT(121.1966 13.4235)');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000de101', t, '00000000-0000-0000-0000-0000000de101/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000de102', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;
insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version) values
  ('00000000-0000-0000-0000-0000000de102', 'government_id', '00000000-0000-0000-0000-0000000de102/government_id-t.webp', 'kyc-v1');

create temp table q as select (core.create_fee_quote('00000000-0000-0000-0000-0000000de101', 'food', 'small',
  13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}')).id;
create temp table o as select ((food.place_order('00000000-0000-0000-0000-0000000de101', '018f0000-0000-7000-8000-0000000de101', repeat('d', 64),
  jsonb_build_object('store_id', '00000000-0000-0000-0000-0000000de1c1', 'quote_id', (select id from q),
    'address_id', '00000000-0000-0000-0000-0000000de1ad',
    'items', jsonb_build_array(jsonb_build_object('menu_item_id', '00000000-0000-0000-0000-0000000de1f1', 'qty', 1)))) -> 'body') ->> 'order_id')::uuid as id;

-- An open order blocks deletion (customer and store owner).
select is(core.delete_account('00000000-0000-0000-0000-0000000de101') ->> 'code', 'open_orders', 'customer with an open order cannot delete');
select is(core.delete_account('00000000-0000-0000-0000-0000000de102') ->> 'code', 'open_orders', 'store owner with an open order cannot delete');

update food.orders set status = 'delivered' where id = (select id from o);

-- Customer: deleted, order kept, personal data and ID documents gone.
create temp table r1 as select core.delete_account('00000000-0000-0000-0000-0000000de101') as r;
select is((select r ->> 'ok' from r1), 'true', 'customer can delete after the order is done');
select is((select jsonb_array_length(r -> 'kyc_paths') from r1), 2, 'customer ID photo paths returned for removal');
select is((select count(*)::int from core.kyc_documents where user_id = '00000000-0000-0000-0000-0000000de101'), 0, 'customer ID document rows removed');
select is((select count(*)::int from core.addresses where user_id = '00000000-0000-0000-0000-0000000de101'), 0, 'saved addresses removed');
select is((select count(*)::int from food.orders where id = (select id from o)), 1, 'order record kept');
select is((select phone from core.profiles where id = '00000000-0000-0000-0000-0000000de101'), null, 'number cleared');

-- Merchant: store paused, ID documents kept 1 year.
create temp table r2 as select core.delete_account('00000000-0000-0000-0000-0000000de102') as r;
select is((select jsonb_array_length(r -> 'kyc_paths') from r2), 0, 'partner ID photos are not removed now');
select ok((select purge_after between now() + interval '364 days' and now() + interval '366 days'
  from core.kyc_documents where user_id = '00000000-0000-0000-0000-0000000de102'), 'partner ID documents kept 1 year');
select is((select status::text from food.stores where id = '00000000-0000-0000-0000-0000000de1c1'), 'paused', 'their store is paused');
select is((select count(*)::int from core.account_roles where user_id = '00000000-0000-0000-0000-0000000de102'), 0, 'roles removed');

select * from finish();
rollback;
