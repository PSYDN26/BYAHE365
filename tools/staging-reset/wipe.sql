-- QA reset of STAGING (B365-053). Empties everything people made and removes
-- every login except staff. Atomic: any surprise raises and nothing changes.
-- Not a migration; run only by staging-db.yml, steps reset-dry-run and reset-wipe.
do $reset$
declare
  -- Made by people: emptied.
  wipe text[] := array[
    'core.account_deletions', 'core.addresses', 'core.audit_log', 'core.banned_keys', 'core.bans', 'core.closed_partners',
    'core.number_events', 'core.erase_files', 'core.community_place_history', 'core.community_places',
    'core.device_tokens', 'core.fee_quotes', 'core.home_featured', 'core.idempotency_keys',
    'core.kyc_documents', 'core.notification_outbox', 'core.ops_alerts', 'core.otp_sends',
    'core.otp_tickets', 'core.place_reports', 'core.place_suggestions', 'core.route_cache',
    'core.user_blocks',
    'food.call_signals', 'food.calls', 'food.deposit_qrs', 'food.menu_categories', 'food.menu_items',
    'food.message_reports', 'food.order_events', 'food.order_items', 'food.order_messages', 'food.orders',
    'food.promotion_items', 'food.promotions', 'food.rider_cash_carry', 'food.rider_locations', 'food.rider_presence',
    'food.rider_remittances', 'food.store_category_links', 'food.store_devices', 'food.store_fee_ledger', 'food.store_hours',
    'food.store_ratings', 'food.support_messages', 'food.support_tickets', 'food.voucher_claims',
    'food.voucher_uses', 'kyc_private.doc_checks',
    'kyc_private.auto_passes', 'kyc_private.face_checks', 'kyc_private.live_checks', 'kyc_private.send_backs', 'food.store_moves'];
  -- Set-up the apps need, and staff: not emptied. Rows of removed logins still go
  -- (profiles, account_roles by cascade; stores by the delete below).
  keep text[] := array[
    'core.barangay_shapes', 'core.osm_house_numbers', 'core.osm_house_numbers_import',
    'core.osm_streets', 'core.osm_streets_import',
    'core.account_roles', 'core.kyc_auto_settings', 'core.dispatch_settings', 'core.fare_configs', 'core.home_banners',
    'core.home_settings', 'core.osm_place_hidden', 'core.osm_places', 'core.osm_places_import',
    'core.overture_places', 'core.overture_places_import', 'core.profiles', 'core.promos', 'core.psgc',
    'core.service_areas', 'core.staff_invites', 'food.order_status_rules', 'food.store_categories',
    'food.stores', 'kyc_private.id_hash_key'];
  staff core.app_role[] := array['csr', 'admin_manager', 'admin_executive', 'super_admin']::core.app_role[];
  unknown text;
  n int;
begin
  -- A table added later must be sorted into one of the lists first.
  select string_agg(x, ', ') into unknown from (
    select table_schema || '.' || table_name as x from information_schema.tables
    where table_schema in ('core', 'food', 'kyc_private') and table_type = 'BASE TABLE'
    except select unnest(wipe || keep)) t;
  if unknown is not null then raise exception 'reset: unsorted tables: %', unknown; end if;

  -- Sherwin kept one login, the admin. Any other number of staff needs a new answer.
  select count(*) into n from core.profiles where role = any (staff);
  if n <> 1 or not exists (select 1 from core.profiles where role = 'super_admin') then
    raise exception 'reset: expected exactly one staff login, the super admin; found %', n;
  end if;

  execute 'truncate ' || array_to_string(wipe, ', ') || ' restart identity';
  delete from food.stores;
  delete from auth.users u
    where not exists (select 1 from core.profiles p where p.id = u.id and p.role = any (staff));

  insert into core.audit_log (action, target_type, target_id, detail)
  values ('staging.reset', 'database', 'staging', '{"ticket": "B365-053"}');
end
$reset$;
