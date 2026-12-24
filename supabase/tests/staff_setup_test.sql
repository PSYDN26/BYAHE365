-- pgTAP: staff set-up codes and super admin user management.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(20);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000bb01', '639176660001', '{}'),   -- super admin
  ('00000000-0000-0000-0000-00000000bb02', '639176660002', '{}'),   -- manager
  ('00000000-0000-0000-0000-00000000bb03', '639176660003', '{"display_name":"Rina Rider"}'),
  ('00000000-0000-0000-0000-00000000bb05', '639176660005', '{"signup_as":"merchant"}');
insert into auth.users (id, email, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000bb04', 'csr001@example.test', '639176660004', '{}');
delete from core.account_roles where user_id in ('00000000-0000-0000-0000-00000000bb01', '00000000-0000-0000-0000-00000000bb02');
update core.profiles set role = 'super_admin' where id = '00000000-0000-0000-0000-00000000bb01';
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-00000000bb02';

-- 1) Owner makes the first code in the SQL editor (no session).
create temp table c1 as select core.create_staff_invite('Admin@Example.test ', 'super_admin') as code;
select matches((select code from c1), '^[A-HJ-NP-Z2-9]{5}-[A-HJ-NP-Z2-9]{5}$', 'code is 10 easy characters');
select is((select email from core.staff_invites), 'admin@example.test', 'email saved in lower case');
select isnt((select code_hash from core.staff_invites), (select code from c1), 'only a hash is stored');
select is((select reason from core.check_staff_invite('admin@example.test', 'WRONG-CODE1')), 'wrong_code', 'wrong code refused');
select is((select role::text from core.check_staff_invite('ADMIN@example.test', lower((select code from c1)))), 'super_admin',
  'right code works (case and dash do not matter)');
update core.staff_invites set attempts = 5;
select is((select reason from core.check_staff_invite('admin@example.test', (select code from c1))), 'too_many_tries', 'five wrong tries lock the code');
select is((select reason from core.check_staff_invite('nobody@example.test', 'X')), 'no_invite', 'no code for unknown email');

-- 2) Finish: email-only account becomes CSR, customer role removed, code used up.
create temp table c2 as select core.create_staff_invite('csr001@example.test', 'csr') as code;
select lives_ok($$select core.finish_staff_invite(
  (select invite_id from core.check_staff_invite('csr001@example.test', (select code from c2))),
  '00000000-0000-0000-0000-00000000bb04')$$, 'set-up finishes');
select is((select role::text from core.profiles where id = '00000000-0000-0000-0000-00000000bb04'), 'csr', 'person is now CSR');
select is((select count(*)::int from core.account_roles where user_id = '00000000-0000-0000-0000-00000000bb04'), 0, 'staff hold no other role');
select is((select reason from core.check_staff_invite('csr001@example.test', (select code from c2))), 'no_invite', 'a code works once');

-- 3) Only super admins make codes and manage users.
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000bb02","role":"authenticated"}';
select throws_ok($$select core.create_staff_invite('x@example.test', 'csr')$$, '42501', null, 'manager cannot make staff codes');
select throws_ok($$select * from core.admin_users()$$, '42501', null, 'manager cannot list users');
select throws_ok($$select core.check_staff_invite('csr001@example.test', 'x')$$, '42501', null, 'apps cannot check codes directly');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000bb01","role":"authenticated"}';
select matches(core.create_staff_invite('new.csr@example.test', 'csr'), '^.{5}-.{5}$', 'super admin makes a code');
select is((select display_name from core.admin_users('rina')), 'Rina Rider', 'search by name');
select is((select count(*)::int from core.admin_users('6660005')), 1, 'search by number');
select is((select count(*)::int from core.admin_users(null, 'pending')), 1, 'filter pending applications');
select throws_ok($$select core.admin_sign_out_user('00000000-0000-0000-0000-00000000bb01')$$, '42501', null, 'cannot sign yourself out here');
reset role;
select ok((select count(*) from core.audit_log where action in ('staff.invite', 'staff.setup')) >= 4, 'codes and set-ups are audited');

select * from finish();
rollback;
