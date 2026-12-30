-- pgTAP: the staging wipe (B365-088).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(19);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000dd01', '639176770001', '{}'),   -- super admin
  ('00000000-0000-0000-0000-00000000dd02', '639176770002', '{}'),   -- CSR
  ('00000000-0000-0000-0000-00000000dd03', '639176770003', '{}');   -- customer
delete from core.account_roles where user_id in ('00000000-0000-0000-0000-00000000dd01', '00000000-0000-0000-0000-00000000dd02');
update core.profiles set role = 'super_admin' where id = '00000000-0000-0000-0000-00000000dd01';
update core.profiles set role = 'csr' where id = '00000000-0000-0000-0000-00000000dd02';
insert into core.audit_log (actor_id, action) values ('00000000-0000-0000-0000-00000000dd03', 'old');
insert into storage.objects (bucket_id, name) values
  ('kyc', '00000000-0000-0000-0000-00000000dd03/selfie-1.jpg'),
  ('media', 'home/banner.webp'), ('media', 'promo/ad.webp'), ('kyc-engine', 'zz-test.bin');
create temp table kept as select (select count(*) from core.psgc) as psgc,
  (select count(*) from core.fare_configs) as fares, (select count(*) from food.store_categories) as cats;

select is_empty($$
  select table_schema || '.' || table_name from information_schema.tables
  where table_schema in ('core', 'food', 'kyc_private') and table_type = 'BASE TABLE'
  except select name from core.test_wipe_tables $$, 'every table is sorted into emptied or kept');
select is_empty($$
  select name from core.test_wipe_tables
  except select table_schema || '.' || table_name from information_schema.tables $$, 'the list has no table that is gone');

-- Refused anywhere but staging.
delete from vault.secrets where name = 'project_url';
select throws_ok($$ select core.wipe_test_data('00000000-0000-0000-0000-00000000dd01', 'WIPE STAGING') $$,
  '42501', 'not_staging', 'refused when the project is not known');
select vault.create_secret('https://someotherproject.supabase.co', 'project_url');
select throws_ok($$ select core.wipe_test_data('00000000-0000-0000-0000-00000000dd01', 'WIPE STAGING') $$,
  '42501', 'not_staging', 'refused on another project, such as production');
select throws_ok($$ select core.wipe_test_data(null, 'WIPE STAGING') $$,
  '42501', 'not_staging', 'the workflow path is refused there too');
delete from vault.secrets where name = 'project_url';
select vault.create_secret('https://jpvzoqzzxdulxlvomofe.supabase.co', 'project_url');

-- Refused for the wrong person or without the words.
select throws_ok($$ select core.wipe_test_data('00000000-0000-0000-0000-00000000dd02', 'WIPE STAGING') $$,
  '42501', 'not_allowed', 'other staff cannot');
select throws_ok($$ select core.wipe_test_data('00000000-0000-0000-0000-00000000dd03', 'WIPE STAGING') $$,
  '42501', 'not_allowed', 'a customer cannot');
select throws_ok($$ select core.wipe_test_data('00000000-0000-0000-0000-00000000dd01', 'wipe') $$,
  '22023', 'not_confirmed', 'the exact words are needed');
select ok(not has_function_privilege('authenticated', 'core.wipe_test_data(uuid, text)', 'execute')
  and not has_function_privilege('service_role', 'core.wipe_test_data(uuid, text)', 'execute')
  and not has_function_privilege('anon', 'core.wipe_test_data(uuid, text)', 'execute'), 'no app role can call it directly');
select ok(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-00000000dd03'), 'refusals removed nobody');

create temp table r as select core.wipe_test_data('00000000-0000-0000-0000-00000000dd01', 'WIPE STAGING') as j;
select is((select (j->>'staff')::int from r), 1, 'the answer counts the other staff');
select results_eq($$ select id from auth.users $$,
  $$ values ('00000000-0000-0000-0000-00000000dd01'::uuid) $$, 'only the super admin is left');
select is((select count(*)::int from core.profiles), 1, 'one profile is left');
select is((select count(*)::int from food.stores), 0, 'stores are gone');
select results_eq($$ select action from core.audit_log $$, $$ values ('staging.reset'::text) $$, 'only the wipe is in the audit log');
select is((select count(*) from core.psgc), (select psgc from kept), 'barangays stay');
select is((select count(*) from core.fare_configs), (select fares from kept), 'fares stay');
select is((select count(*) from food.store_categories), (select cats from kept), 'store categories stay');
select results_eq($$ select path from core.wipe_files() where path in
  ('00000000-0000-0000-0000-00000000dd03/selfie-1.jpg', 'home/banner.webp', 'promo/ad.webp', 'zz-test.bin') $$,
  $$ values ('00000000-0000-0000-0000-00000000dd03/selfie-1.jpg'::text) $$, 'files of people go; banners, ads and the face model stay');

select * from finish();
rollback;
