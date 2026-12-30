-- pgTAP: one login per account in each app (B365-095).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-0000000109' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.s(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-0000000105' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.sign_in(n int, login int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated',
    'session_id', pg_temp.s(login))::text, true) $$;

insert into auth.users (id, phone, raw_user_meta_data) values
  (pg_temp.u(1), '639171190001', '{}'),
  (pg_temp.u(2), '639171190002', '{"signup_as":"merchant"}'),
  (pg_temp.u(3), '639171190003', '{}');
update core.account_roles set status = 'active' where user_id = pg_temp.u(2);
update core.profiles set role = 'super_admin' where id = pg_temp.u(3);
insert into food.stores (id, owner_id, status, name, barangay_code, street, location)
values ('00000000-0000-0000-0000-0000000109c1', pg_temp.u(2), 'live',
  'One Login Store', '1705205051', 'Rizal St.', 'SRID=4326;POINT(121.1803 13.4115)');
-- 1 and 2: phone A then phone B. 3: the rider app of the same person.
insert into auth.sessions (id, user_id, created_at) values
  (pg_temp.s(1), pg_temp.u(1), now() - interval '2 hours'),
  (pg_temp.s(2), pg_temp.u(1), now() - interval '1 hour'),
  (pg_temp.s(3), pg_temp.u(1), now() - interval '3 hours'),
  (pg_temp.s(4), pg_temp.u(1), now() - interval '4 hours'),
  (pg_temp.s(11), pg_temp.u(2), now() - interval '2 hours'),
  (pg_temp.s(12), pg_temp.u(2), now() - interval '1 hour'),
  (pg_temp.s(21), pg_temp.u(3), now() - interval '2 hours'),
  (pg_temp.s(22), pg_temp.u(3), now() - interval '1 hour');

-- ------------------------------------------------------------ customer
select pg_temp.sign_in(1, 1);
select core.register_device('token-phone-a-0000000000', 'android', 'customer');
select is(core.claim_app_login('customer'), 'kept', 'first phone');
select is(core.claim_app_login('customer'), 'kept', 'same phone after a restart');
select is((select count(*)::int from core.device_tokens where user_id = pg_temp.u(1)), 1, 'keeps its alerts');
select pg_temp.sign_in(1, 3);
select core.register_device('token-rider-app-00000000', 'android', 'partner');
select is(core.claim_app_login('partner'), 'kept', 'the rider app is separate');

select pg_temp.sign_in(1, 2);
select core.register_device('token-phone-b-0000000000', 'android', 'customer');
select is(core.claim_app_login('customer'), 'moved', 'second phone takes the login');
select is(core.claim_app_login('customer'), 'moved', 'asking again right away says the same');
select is((select array_agg(id order by id) from auth.sessions where user_id = pg_temp.u(1)),
  array[pg_temp.s(2), pg_temp.s(3), pg_temp.s(4)], 'only the old customer login is gone');
select is((select array_agg(token order by token) from core.device_tokens where user_id = pg_temp.u(1)),
  array['token-phone-b-0000000000', 'token-rider-app-00000000'], 'the old phone gets no more alerts');
select lives_ok($$ select core.check_login() $$, 'the new phone works');
select pg_temp.sign_in(1, 3);
select lives_ok($$ select core.check_login() $$, 'the rider app works');

select pg_temp.sign_in(1, 1);
set local role authenticated;
select throws_ok($$ select core.check_login() $$, 'PT401', 'login_ended', 'the old phone is refused');
select is(core.claim_app_login('customer'), 'ended', 'and cannot take the login back');
reset role;
-- Two phones that were both logged in before this rule: the newer sign-in stays.
select pg_temp.sign_in(1, 4);
select is(core.claim_app_login('customer'), 'ended', 'an older sign-in never wins');
select is((select count(*)::int from auth.sessions where id = pg_temp.s(4)), 0, 'and is logged out');

select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select isnt(core.login_ended_at(pg_temp.s(1)), null, 'the old phone can ask why');
select is(core.login_ended_at(pg_temp.s(2)), null, 'a normal log-out has no reason');
select lives_ok($$ select core.check_login() $$, 'guests are not checked');
select throws_ok($$ select core.claim_app_login('customer') $$, '42501', null, 'guests cannot claim');
select throws_ok($$ select * from core.ended_logins $$, '42501', null, 'the list is private');
reset role;

-- Logged out by the person, then a new sign-in: nobody was thrown out.
delete from auth.sessions where id = pg_temp.s(2);
insert into auth.sessions (id, user_id, created_at) values (pg_temp.s(5), pg_temp.u(1), now());
select pg_temp.sign_in(1, 5);
select is(core.claim_app_login('customer'), 'kept', 'no message after a normal log-out');

-- ------------------------------------------------------------ merchant
select pg_temp.sign_in(2, 11);
select is(food.claim_store_mode('pos', pg_temp.s(91), 'Tablet') ->> 'ok', 'true', 'POS on the tablet');
select pg_temp.sign_in(2, 12);
select is(food.claim_store_mode('pos', pg_temp.s(92), 'Phone') ->> 'ok', 'true', 'the new device gets POS without a question');
select is(core.claim_app_login('web'), 'moved', 'one merchant login');
select is((select count(*)::int from food.store_devices where store_id = '00000000-0000-0000-0000-0000000109c1'), 1, 'one device');

-- ------------------------------------------------------------ staff
select pg_temp.sign_in(3, 21);
select core.claim_app_login('web');
select pg_temp.sign_in(3, 22);
select is(core.claim_app_login('web'), 'kept', 'staff are not limited');
select is((select count(*)::int from auth.sessions where user_id = pg_temp.u(3)), 2, 'both staff logins stay');

select * from finish();
rollback;
