-- pgTAP: B365-075 the person who hands the parcel over at the pick-up.
begin;
update core.dispatch_settings set pause_without_riders = false;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(7);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', '639171110001', '{}');
insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
select '00000000-0000-0000-0000-0000000000a1', t, '00000000-0000-0000-0000-0000000000a1/' || t || '-t.webp', 'approved',
  '00000000-0000-0000-0000-0000000000a1', now(), 'kyc-v1'
from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t;

-- Books with a fresh quote each time; returns the server's answer.
create function pg_temp.book(n int, extra jsonb) returns jsonb language plpgsql as $$
declare q uuid;
begin
  perform core.create_fee_quote('00000000-0000-0000-0000-0000000000a1', 'express', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'p', '{}');
  select id into q from core.fee_quotes where id not in (select quote_id from food.orders where quote_id is not null)
  order by created_at desc, id limit 1;
  return food.place_order('00000000-0000-0000-0000-0000000000a1', ('018f0000-0000-7000-8000-00000000ab0' || n)::uuid, repeat(n::text, 64),
    jsonb_build_object('quote_id', q, 'pickup_text', 'Rizal St. 1', 'dropoff_text', 'Mabini St. 5',
      'payer', 'sender', 'recipient_name', 'Ana', 'recipient_phone', '+639171110001') || extra);
end $$;

create temp table a as select pg_temp.book(1, '{"sender_name":"  Lola Nena ","sender_phone":"+639171110009"}') r;
select is((select (r ->> 'http_status')::int from a), 201, 'booked with a sender contact');
create temp table o as select (r -> 'body' ->> 'order_id')::uuid id from a;
select is((select sender_name || '|' || sender_phone from food.orders where id = (select id from o)), 'Lola Nena|+639171110009', 'name and number are on the order');

create temp table b as select pg_temp.book(2, '{"sender_name":"","sender_phone":null}') r;
select is((select (r ->> 'http_status')::int from b), 201, 'both are optional');
select ok((select sender_name is null and sender_phone is null from food.orders where id = (select (r -> 'body' ->> 'order_id')::uuid from b)), 'empty is stored as nothing');
select is((pg_temp.book(3, '{}') ->> 'http_status')::int, 201, 'an older app without the fields still books');
select is(pg_temp.book(4, '{"sender_phone":"12345"}') -> 'body' ->> 'code', 'bad_request', 'a wrong number is refused');

-- Erased with the customer's account.
update food.orders set status = 'delivered' where id = (select id from o);
insert into core.account_deletions (user_id, scope, erased_at) values ('00000000-0000-0000-0000-0000000000a1', 'account', now());
select core.run_retention();
select ok((select sender_name is null and sender_phone is null and recipient_phone is null from food.orders where id = (select id from o)), 'erased with the recipient after account deletion');

select * from finish();
rollback;
