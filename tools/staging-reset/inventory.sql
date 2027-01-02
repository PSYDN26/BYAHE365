-- Read only. Counts and dates only: the workflow log is public.
select jsonb_build_object(
  'tables', (
    select jsonb_object_agg(t.table_schema || '.' || t.table_name,
      ((xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', t.table_schema, t.table_name), false, true, '')))[1]::text)::bigint
      order by t.table_schema, t.table_name)
    from information_schema.tables t
    where t.table_schema in ('core', 'food', 'kyc_private') and t.table_type = 'BASE TABLE'),
  'logins', (select count(*) from auth.users),
  'logins_without_profile', (select count(*) from auth.users u where not exists (select 1 from core.profiles p where p.id = u.id)),
  'profiles_by_role', (select jsonb_agg(to_jsonb(x)) from (
    select p.role::text, p.status::text, count(*), max(u.last_sign_in_at)::date as last_sign_in,
      count(*) filter (where u.email is not null) as with_email,
      count(*) filter (where u.phone is not null and u.phone <> '') as with_phone
    from core.profiles p join auth.users u on u.id = p.id group by 1, 2 order by 1, 2) x),
  'extra_roles', (select jsonb_agg(to_jsonb(x)) from (
    select role::text, status::text, count(*) from core.account_roles group by 1, 2 order by 1, 2) x),
  'banners_active', (select count(*) from core.home_banners where is_active),
  'banners_linked_to_store', (select count(*) from core.home_banners where link_store_id is not null),
  'promos_active', (select count(*) from core.promos where is_active),
  'community_places_from_suggestions', (select count(*) from core.community_places where suggestion_id is not null),
  'suggestions_by_status', (select jsonb_object_agg(status, n) from (select status::text, count(*) n from core.place_suggestions group by 1) x),
  'files', (select jsonb_agg(to_jsonb(x)) from (
    select bucket_id, case when (storage.foldername(name))[1] in ('home', 'promo') then (storage.foldername(name))[1] else 'other' end as folder, count(*)
    from storage.objects group by 1, 2 order by 1, 2) x),
  'foreign_keys_to_users', (select jsonb_agg(c.conrelid::regclass::text || ' ' || pg_get_constraintdef(c.oid) order by 1)
    from pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'core.profiles'::regclass)
      and c.connamespace <> 'auth'::regnamespace and c.confdeltype = 'a')
) as inventory
