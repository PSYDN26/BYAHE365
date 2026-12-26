-- pgTAP tests for the Phase 0 core migrations.
-- Run: supabase test db  (local)  or psql -f in CI against a throwaway DB.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(14);

-- Schema and RLS
select has_schema('core');
select has_schema('food');
select ok((select relrowsecurity from pg_class where oid = 'core.profiles'::regclass), 'profiles has RLS');
select ok((select relrowsecurity from pg_class where oid = 'core.idempotency_keys'::regclass), 'idempotency_keys has RLS');

-- New user gets a customer profile with a public id
-- No phone needs an open staff invite (public sign-up is phone only).
insert into core.staff_invites (email, role, code_hash) values ('nophone@example.test', 'csr', 'x');
insert into auth.users (id, phone, email) values
  ('00000000-0000-0000-0000-00000000000a', '639171234567', null),
  ('00000000-0000-0000-0000-00000000000b', null, 'nophone@example.test');

select is((select role::text from core.profiles where id = '00000000-0000-0000-0000-00000000000a'), 'customer', 'default role is customer');
select matches((select public_id from core.profiles where id = '00000000-0000-0000-0000-00000000000a'), '^BYAHE-[2-9A-HJ-NP-Z]{6}$', 'public id format');
select is((select phone from core.profiles where id = '00000000-0000-0000-0000-00000000000a'), '+639171234567', 'phone normalized to E.164');

-- RLS: user A sees only their own row and cannot touch idempotency keys
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}';
select is((select count(*)::int from core.profiles), 1, 'user sees only own profile');
select throws_ok('select * from core.idempotency_keys', '42501', null, 'apps cannot read idempotency keys');
select throws_ok($$update core.profiles set role = 'super_admin'$$, '42501', null, 'user cannot change own role');
reset role;

-- Idempotency flow
select is((core.idempotency_begin('00000000-0000-0000-0000-00000000000a', '018f0000-0000-7000-8000-000000000001', 'orders.place', repeat('a', 64))).outcome, 'new', 'first call is new');
select is((core.idempotency_begin('00000000-0000-0000-0000-00000000000a', '018f0000-0000-7000-8000-000000000001', 'orders.place', repeat('a', 64))).outcome, 'in_progress', 'repeat while running is in_progress');
select core.idempotency_finish('00000000-0000-0000-0000-00000000000a', '018f0000-0000-7000-8000-000000000001', 201::smallint, '{"order_id":"x"}');
select is((core.idempotency_begin('00000000-0000-0000-0000-00000000000a', '018f0000-0000-7000-8000-000000000001', 'orders.place', repeat('a', 64))).response, '{"order_id":"x"}'::jsonb, 'repeat after done replays the response');
select is((core.idempotency_begin('00000000-0000-0000-0000-00000000000a', '018f0000-0000-7000-8000-000000000001', 'orders.place', repeat('b', 64))).outcome, 'mismatch', 'same key, other body is a mismatch');

select * from finish();
rollback;
