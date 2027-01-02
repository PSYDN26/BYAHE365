-- B365-091 "Set up test accounts" for the super admin (Sherwin, 2026-12-30),
-- STAGING only, like the wipe (core.wipe_allowed). One merchant with an open
-- store and items, one rider, both approved, so QA can start at once.
--
-- The numbers and the password are typed in the app the first time and saved in
-- Vault on staging. They are never in this repository, which is public.

create function core.qa_accounts_saved()
returns jsonb language sql stable set search_path = '' as $$
  select decrypted_secret::jsonb from vault.decrypted_secrets where name = 'qa_accounts'
$$;

create function core.qa_accounts_save(p_accounts jsonb)
returns void language plpgsql set search_path = '' as $$
declare
  s uuid;
begin
  if not core.wipe_allowed() then
    raise exception 'not_staging' using errcode = '42501';
  end if;
  select id into s from vault.secrets where name = 'qa_accounts';
  if s is null then
    perform vault.create_secret(p_accounts::text, 'qa_accounts');
  else
    perform vault.update_secret(s, p_accounts::text);
  end if;
end;
$$;

-- The two logins exist already (the Edge Function makes them, without an SMS).
-- Safe to run again: it repairs what a test changed and adds nothing twice.
create function core.setup_test_accounts(p_actor uuid, p_merchant uuid, p_rider uuid)
returns jsonb language plpgsql set search_path = '' as $$
declare
  -- Calapan City center, inside the service area.
  pin constant extensions.geography := extensions.st_setsrid(extensions.st_makepoint(121.1803, 13.4115), 4326)::extensions.geography;
  here jsonb;
  v_store food.stores;
  m uuid;
  d uuid;
begin
  if not core.wipe_allowed() then
    raise exception 'not_staging' using errcode = '42501';
  end if;
  if not exists (select 1 from core.profiles where id = p_actor and role = 'super_admin' and status = 'active') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_merchant is null or p_rider is null or p_merchant = p_rider then
    raise exception 'same_number' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtext('core.setup_test_accounts'));
  if exists (select 1 from core.profiles where id in (p_merchant, p_rider)
      and role in ('csr', 'admin_manager', 'admin_executive', 'super_admin')) then
    raise exception 'staff_account' using errcode = '42501';
  end if;
  if (select count(*) from core.profiles where id in (p_merchant, p_rider) and status <> 'deleted') <> 2 then
    raise exception 'account_closed' using errcode = '22023';
  end if;

  update core.profiles p set status = 'active',
    display_name = case when p.id = p_merchant then 'Maria Santos (QA)' else 'Juan Dela Cruz (QA)' end
  where p.id in (p_merchant, p_rider);
  insert into core.account_roles (user_id, role, status)
  values (p_merchant, 'merchant', 'active'), (p_rider, 'delivery_rider', 'active')
  on conflict (user_id, role) do update set status = 'active';

  -- Approved papers. There is no picture behind them.
  insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, review_note, notice_version)
  select a.id, t, a.id || '/' || t || '-qa-' || gen_random_uuid() || '.webp', 'approved', p_actor, now(),
    'QA test account, no real paper', 'kyc-v4'
  from (values (p_merchant, 'merchant'::core.app_role), (p_rider, 'delivery_rider')) a (id, role)
  cross join lateral unnest(core.kyc_required_documents(a.role)) t
  where not core.kyc_approved_for(a.id, a.role);

  -- A ban also stops these. The super admin lifts it first.
  if not core.has_role(p_merchant, 'merchant') or not core.has_role(p_rider, 'delivery_rider')
     or not core.kyc_approved_for(p_merchant, 'merchant') or not core.kyc_approved_for(p_rider, 'delivery_rider') then
    raise exception 'account_blocked' using errcode = '22023';
  end if;

  select * into v_store from food.stores where owner_id = p_merchant and erased_at is null order by created_at limit 1;
  if v_store.id is null then
    here := core.address_at(13.4115, 121.1803);
    insert into food.stores (owner_id, kind, status, name, description, barangay_code, street, location,
      prep_minutes, delivery_limit_m)
    values (p_merchant, 'restaurant', 'live', 'QA Kusina ni Maria', 'Test store. Orders here are not real.',
      here ->> 'barangay_code', coalesce(here ->> 'street', 'J.P. Rizal St.'), pin, 15, 20000)
    returning * into v_store;
    insert into food.store_category_links (store_id, category_id)
    select v_store.id, c.id from food.store_categories c where c.is_active order by c.sort, c.id limit 1;
  else
    update food.stores set status = 'live', accepting_orders = true where id = v_store.id;
  end if;

  -- Open all day, every day.
  delete from food.store_hours where store_id = v_store.id;
  insert into food.store_hours (store_id, weekday, opens, closes)
  select v_store.id, g, '00:00', '23:59:59' from generate_series(0, 6) g;

  if not exists (select 1 from food.menu_items where store_id = v_store.id) then
    insert into food.menu_categories (store_id, name, sort) values (v_store.id, 'Rice meals', 0) returning id into m;
    insert into food.menu_categories (store_id, name, sort) values (v_store.id, 'Drinks and dessert', 1) returning id into d;
    insert into food.menu_items (store_id, category_id, name, description, price_centavos, sort) values
      (v_store.id, m, 'Chicken adobo', 'With rice and egg', 12000, 0),
      (v_store.id, m, 'Pork sinigang', 'Sour tamarind soup with rice', 15000, 1),
      (v_store.id, m, 'Chicken inasal', 'Grilled, with rice', 13500, 2),
      (v_store.id, m, 'Tapsilog', 'Beef tapa, garlic rice and egg', 11000, 3),
      (v_store.id, d, 'Calamansi juice', null, 4500, 0),
      (v_store.id, d, 'Halo-halo', null, 9000, 1);
  end if;

  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_actor, 'staging.test_accounts', 'store', v_store.id::text, '{}');
  return (select jsonb_build_object('store', s.name,
    'items', (select count(*) from food.menu_items i where i.store_id = s.id),
    'open', food.store_is_open(s.id),
    'merchant', (select display_name from core.profiles where id = p_merchant),
    'rider', (select display_name from core.profiles where id = p_rider))
    from food.stores s where s.id = v_store.id);
end;
$$;

-- Only the owner calls these: the Edge Function's own connection.
revoke all on function core.qa_accounts_saved(), core.qa_accounts_save(jsonb),
  core.setup_test_accounts(uuid, uuid, uuid) from public, anon, authenticated, service_role;
