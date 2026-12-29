-- pgTAP: sign-up roles, access token hook, audit log, OTP limits.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(15);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000c1', '639170000001', '{"display_name":"Ana"}'),
  ('00000000-0000-0000-0000-0000000000c2', '639170000002', '{"signup_as":"delivery_rider"}'),
  ('00000000-0000-0000-0000-0000000000c3', '639170000003', '{"signup_as":"super_admin"}');

select is((select role::text || '/' || status::text from core.profiles where id = '00000000-0000-0000-0000-0000000000c1'), 'customer/active', 'plain sign-up is an active customer');
select is((select display_name from core.profiles where id = '00000000-0000-0000-0000-0000000000c1'), 'Ana', 'display name kept');
select is((select role::text || '/' || status::text from core.account_roles where user_id = '00000000-0000-0000-0000-0000000000c2'), 'delivery_rider/pending_review', 'rider sign-up waits for review');
select is((select role::text from core.profiles where id = '00000000-0000-0000-0000-0000000000c3'), 'customer', 'staff role cannot be self-assigned');

-- Access token hook
select is(
  core.custom_access_token_hook('{"user_id":"00000000-0000-0000-0000-0000000000c2","claims":{"sub":"x"}}') -> 'claims' ->> 'app_role',
  'delivery_rider', 'hook adds app_role');
select is(
  core.custom_access_token_hook('{"user_id":"00000000-0000-0000-0000-0000000000c2","claims":{"sub":"x"}}') -> 'claims' ->> 'sub',
  'x', 'hook keeps existing claims');

-- Audit log is append-only
insert into core.audit_log (actor_id, action) values ('00000000-0000-0000-0000-0000000000c1', 'test');
select throws_ok($$update core.audit_log set action = 'x'$$, '42501', null, 'audit log cannot be changed');

-- Account deletion clears personal data
select is(core.request_deletion('00000000-0000-0000-0000-0000000000c1', 'account') ->> 'ok', 'true', 'deletion succeeds');
update core.account_deletions set erase_after = now() where user_id = '00000000-0000-0000-0000-0000000000c1';
select core.erase_closed();
select is((select status::text from core.profiles where id = '00000000-0000-0000-0000-0000000000c1'), 'deleted', 'account marked deleted');
select is((select phone from core.profiles where id = '00000000-0000-0000-0000-0000000000c1'), null, 'phone cleared');

-- Public sign-up is phone only (Dec 24); trusted staff email accounts pass.
select throws_ok($$insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000e1', 'someone@example.test')$$,
  '42501', 'email_signup_closed', 'public email sign-up is refused');
insert into core.staff_invites (email, role, code_hash) values ('staff@example.test', 'csr', 'x');
select lives_ok($$insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000e2', 'staff@example.test')$$, 'email account with an open staff invite is allowed');

-- OTP limits
insert into core.otp_tickets (phone, ip, channel) select '+639170000009', '203.0.113.9', 'app' from generate_series(1, 3);
select ok((core.otp_try_reserve('+639170000009')).send_id is not null, 'first OTP allowed');
select is((core.otp_try_reserve('+639170000009')).reason, 'wait_60_seconds', 'second OTP within 60 s refused');
update core.otp_sends set sent_at = sent_at - interval '2 minutes';
select ok((core.otp_try_reserve('+639170000009')).send_id is not null, 'allowed again after 60 s');

select * from finish();
rollback;
