-- pgTAP: how often a number made and deleted an account (B365-079).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-0000000be1' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.sign_in(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
create function pg_temp.h(f text) returns text language sql as $$
  select core.admin_number_history(p_phone => '+639171140001') ->> f $$;

insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(9), '639171140009', '{"display_name":"Eve Csr"}'),
  (pg_temp.u(1), '639171140001', '{"display_name":"Ana Customer"}');
update core.profiles set role = 'csr' where id = pg_temp.u(9);

select pg_temp.sign_in(9);
select is(pg_temp.h('made'), '0', 'a sign-up without the SMS code does not count');
update auth.users set phone_confirmed_at = now() where id = pg_temp.u(1);
select is(pg_temp.h('made'), '1', 'the account counts once the number is confirmed');
update auth.users set phone_confirmed_at = null where id = pg_temp.u(1);
update auth.users set phone_confirmed_at = now() where id = pg_temp.u(1);
select is(pg_temp.h('made'), '1', 'confirming the same account again does not count twice');

-- Deleted, then kept.
select is(core.request_deletion(pg_temp.u(1), 'account') ->> 'ok', 'true', 'asks to delete');
select is(pg_temp.h('deleted'), '1', 'the deletion counts at once');
select is((select count(*)::int from core.profiles where phone = '+639171140001'), 1,
  'the number stays with the closing account for 30 days');
select throws_ok($$insert into auth.users (id, phone) values (pg_temp.u(2), '639171140001')$$, '23505', null,
  'so nobody can make a second account with it in that time');
select pg_temp.sign_in(1);
select core.keep_account('account');
select pg_temp.sign_in(9);
select is(pg_temp.h('kept'), '1', 'keeping the account is counted apart');

-- Deleted and erased.
select core.request_deletion(pg_temp.u(1), 'account');
update core.account_deletions set erase_after = now() - interval '1 minute'
where user_id = pg_temp.u(1) and cancelled_at is null;
select is(core.erase_closed(), 1, 'the account is erased');
select is(pg_temp.h('deleted'), '2', 'the count stays after the account is erased');
select is((core.admin_number_history(p_phone => '+639171140001') -> 'events' -> 0 ->> 'kind'), 'erased', 'the erase day is listed first');
select is((select count(*)::int from core.number_events where user_id = pg_temp.u(1)), 0,
  'no line leads from the erased account to the number');

-- The number signs up again. The sign-in clean-up frees it in auth.users.
update auth.users set phone = null where id = pg_temp.u(1);
insert into auth.users (id, phone, phone_confirmed_at, raw_user_meta_data)
values (pg_temp.u(3), '639171140001', now(), '{"signup_as":"delivery_rider","display_name":"Ana Again"}');
select is((core.admin_number_history(pg_temp.u(3)) ->> 'made'), '2', 'the new account shows that the number was used before');
insert into core.account_roles (user_id, role, status) values (pg_temp.u(3), 'customer', 'active');
select core.request_deletion(pg_temp.u(3), 'delivery_rider');
select is(pg_temp.h('deleted'), '2', 'deleting one role is not an account deletion');
select is((core.admin_number_history(pg_temp.u(3)) -> 'events' -> 0 ->> 'scope'), 'delivery_rider', 'but it is in the list');

-- Clean-up: 2 years after the last event, never while an account has the number.
update core.number_events set on_day = on_day - 1000;
select core.purge_number_events();
select is(pg_temp.h('made'), '2', 'old lines stay while the number has an account');
update core.number_events set user_id = null;
insert into core.number_events (phone_hash, kind) values (core.ban_key('phone', '+639171140008'), 'made');
select core.purge_number_events();
select is(pg_temp.h('made'), '0', 'all lines go 2 years after the last one');
select is((core.admin_number_history(p_phone => '+639171140008') ->> 'made'), '1', 'a newer number stays');

-- Who may read.
select throws_ok($$select core.admin_number_history(p_phone => '123')$$, '22023', 'bad_phone', 'needs a full number');
select pg_temp.sign_in(3);
select throws_ok($$select core.admin_number_history(pg_temp.u(3))$$, '42501', null, 'not for customers and riders');
select is(has_table_privilege('authenticated', 'core.number_events', 'select'), false, 'the table is closed');
select is((select count(*)::int from cron.job where jobname = 'purge-number-events'), 1, 'the clean-up runs daily');
select * from finish();
rollback;
