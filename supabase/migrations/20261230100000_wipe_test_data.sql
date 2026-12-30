-- B365-088 "Wipe test data" for the super admin (Sherwin, 2026-12-30), for
-- testing on STAGING. Empties everything people made and removes every login
-- except the super admins. The same function serves the staging-db workflow.
--
-- It can never run on production:
--   * core.wipe_allowed() is true only when the project URL saved in Vault is
--     the staging project. Anything else, also no URL at all, is refused.
--   * The Edge Function wipe-test-data checks its own project too, and
--     prod-db.yml does not deploy it.

-- Every table of core, food and kyc_private has one line here. A migration that
-- adds a table adds its line (wipe_test_data_test.sql fails without it):
--   insert into core.test_wipe_tables values ('food.new_table', true);
create table core.test_wipe_tables (
  name text primary key,
  emptied boolean not null  -- true = made by people; false = set-up, kept
);
comment on table core.test_wipe_tables is 'Which tables the staging wipe empties. Read only by core.wipe_test_data.';
alter table core.test_wipe_tables enable row level security;
revoke all on core.test_wipe_tables from public, anon, authenticated;

insert into core.test_wipe_tables (name, emptied)
select unnest(array[
  'core.account_deletions', 'core.addresses', 'core.audit_log', 'core.banned_keys', 'core.bans',
  'core.closed_partners', 'core.community_place_history', 'core.community_places', 'core.device_tokens',
  'core.erase_files', 'core.fee_quotes', 'core.home_featured', 'core.idempotency_keys',
  'core.kyc_documents', 'core.notification_outbox', 'core.number_events', 'core.ops_alerts',
  'core.otp_sends', 'core.otp_tickets', 'core.place_reports', 'core.place_suggestions',
  'core.route_cache', 'core.user_blocks',
  'food.call_signals', 'food.calls', 'food.deposit_qrs', 'food.menu_categories', 'food.menu_items',
  'food.message_reports', 'food.order_events', 'food.order_items', 'food.order_messages', 'food.orders',
  'food.promotion_items', 'food.promotions', 'food.rider_cash_carry', 'food.rider_locations',
  'food.rider_presence', 'food.rider_remittances', 'food.store_category_links', 'food.store_devices',
  'food.store_fee_ledger', 'food.store_hours', 'food.store_moves', 'food.store_ratings',
  'food.support_messages', 'food.support_tickets', 'food.voucher_claims', 'food.voucher_uses',
  'kyc_private.auto_passes', 'kyc_private.doc_checks', 'kyc_private.face_checks',
  'kyc_private.live_checks', 'kyc_private.send_backs']), true
union all
-- Kept. In profiles, account_roles and stores the rows of removed people still go.
select unnest(array[
  'core.account_roles', 'core.barangay_shapes', 'core.dispatch_settings', 'core.fare_configs',
  'core.home_banners', 'core.home_settings', 'core.kyc_auto_settings', 'core.osm_house_numbers',
  'core.osm_house_numbers_import', 'core.osm_place_hidden', 'core.osm_places', 'core.osm_places_import',
  'core.osm_streets', 'core.osm_streets_import', 'core.overture_places', 'core.overture_places_import',
  'core.profiles', 'core.promos', 'core.psgc', 'core.service_areas', 'core.staff_invites',
  'core.test_wipe_tables', 'food.order_status_rules', 'food.store_categories', 'food.stores',
  'kyc_private.id_hash_key']), false;

create function core.wipe_allowed()
returns boolean language plpgsql stable set search_path = '' as $$
begin
  return coalesce((select decrypted_secret = 'https://jpvzoqzzxdulxlvomofe.supabase.co'
    from vault.decrypted_secrets where name = 'project_url'), false);
exception when undefined_table or invalid_schema_name then
  return false;
end;
$$;

-- Uploaded files of people. Banner and ad pictures and the face match model stay.
create function core.wipe_files()
returns table (bucket text, path text) language sql stable set search_path = '' as $$
  select o.bucket_id, o.name from storage.objects o
  where o.bucket_id <> 'kyc-engine'
    and not (o.bucket_id = 'media' and split_part(o.name, '/', 1) in ('home', 'promo'))
$$;

create function core.wipe_preview()
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'accounts', (select count(*) from auth.users u where not exists (
      select 1 from core.profiles p where p.id = u.id and p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin'))),
    'staff', (select count(*) from core.profiles where role in ('csr', 'admin_manager', 'admin_executive')),
    'stores', (select count(*) from food.stores),
    'orders', (select count(*) from food.orders),
    'files', (select count(*) from core.wipe_files()))
$$;

-- p_actor null = the staging-db workflow. Atomic: a refusal changes nothing.
-- Returns what was there. The files are deleted afterwards through the Storage API.
create function core.wipe_test_data(p_actor uuid, p_confirm text)
returns jsonb language plpgsql set search_path = '' set lock_timeout = '15s' as $$
declare
  before jsonb;
  bad text;
begin
  if not core.wipe_allowed() then
    raise exception 'not_staging' using errcode = '42501';
  end if;
  if p_confirm is distinct from 'WIPE STAGING' then
    raise exception 'not_confirmed' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtext('core.wipe_test_data'));
  if p_actor is not null and not exists (
    select 1 from core.profiles where id = p_actor and role = 'super_admin' and status = 'active') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from core.profiles where role = 'super_admin' and status = 'active') then
    raise exception 'no_super_admin' using errcode = '22023';
  end if;

  select string_agg(t.table_schema || '.' || t.table_name, ', ') into bad from information_schema.tables t
  where t.table_schema in ('core', 'food', 'kyc_private') and t.table_type = 'BASE TABLE'
    and not exists (select 1 from core.test_wipe_tables w where w.name = t.table_schema || '.' || t.table_name);
  if bad is not null then
    raise exception 'unsorted_tables: %', bad using errcode = '22023';
  end if;

  before := core.wipe_preview();
  execute (select 'truncate ' || string_agg(w.name::regclass::text, ', ') || ' restart identity'
    from core.test_wipe_tables w where w.emptied);
  delete from food.stores where true;
  delete from auth.users u where not exists (
    select 1 from core.profiles p where p.id = u.id and p.role = 'super_admin');
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_actor, 'staging.reset', 'database', 'staging', before);
  return before;
end;
$$;

-- Only the owner calls these: the Edge Function's own connection and the workflow.
revoke all on function core.wipe_allowed(), core.wipe_files(), core.wipe_preview(),
  core.wipe_test_data(uuid, text) from public, anon, authenticated, service_role;
