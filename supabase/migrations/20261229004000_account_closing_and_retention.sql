-- B365-063 Account deletion with set keep periods (D44, Sherwin 2026-12-29:
-- "Balanced"). Replaces core.delete_account (20261224001000).
--
--   Day 0   core.request_deletion: one role (rider or merchant) or the whole
--           account is locked. Status 'deleted', signed out, store hidden,
--           promotions ended, rider offline. Nothing is erased yet.
--   0 to 30 core.keep_account: the person signs in again and keeps it.
--   Day 30  core.erase_closed (daily): personal data is erased. It waits while
--           a rider still holds company cash.
--   Later   core.run_retention (daily): every kept record goes on its own date.
--
-- Files and the sign-in itself can only be removed through the Storage and Auth
-- APIs: SQL queues files in core.erase_files, and the data-retention Edge
-- Function removes them and soft-deletes the sign-in.

-- ------------------------------------------------------------------ tables
create table core.account_deletions (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  scope text not null check (scope in ('account', 'delivery_rider', 'merchant')),
  requested_at timestamptz not null default now(),
  erase_after timestamptz not null default now() + interval '30 days',
  -- What to put back when the person keeps the account.
  before jsonb not null default '{}',
  cancelled_at timestamptz,
  erased_at timestamptz,
  auth_deleted_at timestamptz
);
create unique index account_deletions_open_idx on core.account_deletions (user_id, scope)
  where cancelled_at is null and erased_at is null;
create index account_deletions_user_idx on core.account_deletions (user_id);

-- Storage files to remove (the Edge Function empties it).
create table core.erase_files (
  bucket text not null,
  path text not null,
  created_at timestamptz not null default now(),
  primary key (bucket, path)
);

-- Who a closed rider or merchant was: 2 years, because a customer has 2 years
-- to file a claim (RA 11967 s.28). Managers and up only.
create table core.closed_partners (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  public_id text not null,
  role core.app_role not null,
  legal_name text,
  phone text,
  stores jsonb not null default '[]',
  closed_at timestamptz not null,
  purge_after timestamptz not null
);

-- Keyed hashes of the number and ID of a suspended person who deleted the
-- account, so that the ban still holds. scope = 'account' or the one role.
create table core.banned_keys (
  key_hash bytea not null,
  scope text not null,
  created_at timestamptz not null default now(),
  purge_after timestamptz not null default now() + interval '5 years',
  primary key (key_hash, scope)
);

-- Cash a rider still owed on orders that were erased after 7 years, so that
-- the rider's balance does not change when an old order goes.
create table food.rider_cash_carry (
  rider_id uuid primary key references core.profiles (id) on delete cascade,
  amount_centavos bigint not null default 0
);

alter table core.account_deletions enable row level security;
alter table core.erase_files enable row level security;
alter table core.closed_partners enable row level security;
alter table core.banned_keys enable row level security;
alter table food.rider_cash_carry enable row level security;
revoke all on core.account_deletions, core.erase_files, core.closed_partners, core.banned_keys,
  food.rider_cash_carry from public, anon, authenticated;
grant all on core.account_deletions, core.erase_files, core.closed_partners to service_role;
create policy closed_partners_staff_read on core.closed_partners for select to authenticated
  using (core.staff_level() >= 2);
grant select on core.closed_partners to authenticated;

alter table food.orders add column personal_erased_at timestamptz;
alter table food.stores add column erased_at timestamptz;

-- An erased Express order has no receiver number any more.
do $$
declare c text;
begin
  select conname into strict c from pg_constraint
  where conrelid = 'food.orders'::regclass and contype = 'c'
    and pg_get_constraintdef(oid) like '%recipient_phone IS NOT NULL%';
  execute format('alter table food.orders drop constraint %I', c);
end;
$$;
alter table food.orders add constraint orders_express_fields check (
  service <> 'express' or personal_erased_at is not null
  or (parcel_size is not null and payer is not null and recipient_phone is not null));

alter table core.account_roles drop constraint account_roles_status_check;
alter table core.account_roles add constraint account_roles_status_check
  check (status in ('active', 'pending_review', 'suspended', 'deleted'));

-- ------------------------------------------------------- closed stays closed
-- While an account or role is closing, staff can still suspend or clear it:
-- that only changes what it goes back to. Nothing else reopens it.
create or replace function core.closed_stays_closed()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := case when tg_table_name = 'profiles' then (to_jsonb(new) ->> 'id')::uuid
                   else (to_jsonb(new) ->> 'user_id')::uuid end;
  s text := case when tg_table_name = 'profiles' then 'account' else to_jsonb(new) ->> 'role' end;
begin
  if coalesce(current_setting('core.restoring', true), '') = '1' then
    return new;
  end if;
  update core.account_deletions set before = before || jsonb_build_object('status', new.status)
  where user_id = uid and scope = s and cancelled_at is null and erased_at is null;
  if not found then
    raise exception 'account_closed' using errcode = '42501';
  end if;
  new.status := 'deleted';
  return new;
end;
$$;
revoke all on function core.closed_stays_closed() from public, anon, authenticated;
create trigger profiles_closed_stays_closed before update of status on core.profiles
  for each row when (old.status = 'deleted' and new.status <> 'deleted')
  execute function core.closed_stays_closed();
create trigger account_roles_closed_stays_closed before update of status on core.account_roles
  for each row when (old.status = 'deleted' and new.status <> 'deleted')
  execute function core.closed_stays_closed();

-- ------------------------------------------------------------------ request
-- Why this person cannot delete now, or null.
create or replace function core.deletion_block(p_user_id uuid, p_scope text)
returns text language plpgsql stable security definer set search_path = '' as $$
declare
  p core.profiles;
begin
  if p_scope is null or p_scope not in ('account', 'delivery_rider', 'merchant') then
    return 'bad_scope';
  end if;
  select * into p from core.profiles where id = p_user_id;
  if not found then return 'not_found'; end if;
  if p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin') then
    return 'staff_account';
  end if;
  if p_scope <> 'account' then
    if not exists (select 1 from core.account_roles r where r.user_id = p_user_id and r.role::text = p_scope) then
      return 'no_role';
    end if;
    -- The last role is the account itself.
    if not exists (select 1 from core.account_roles r
                   where r.user_id = p_user_id and r.role::text <> p_scope and r.status <> 'deleted') then
      return 'only_role';
    end if;
  end if;
  if exists (
    select 1 from food.orders o
    where o.status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')
      and ((p_scope = 'account' and o.customer_id = p_user_id)
        or (p_scope in ('account', 'delivery_rider') and o.rider_id = p_user_id)
        or (p_scope in ('account', 'merchant')
            and o.store_id in (select s.id from food.stores s where s.owner_id = p_user_id)))
  ) then
    return 'open_orders';
  end if;
  return null;
end;
$$;
revoke all on function core.deletion_block(uuid, text) from public, anon, authenticated;
grant execute on function core.deletion_block(uuid, text) to service_role;

drop function core.delete_account(uuid);

-- Called by the account-delete Edge Function after it checked the password.
create or replace function core.request_deletion(p_user_id uuid, p_scope text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  p core.profiles;
  d core.account_deletions;
  why text;
  old jsonb;
begin
  select * into p from core.profiles where id = p_user_id for update;
  -- Asked twice: the first date stands.
  select * into d from core.account_deletions
  where user_id = p_user_id and scope = p_scope and cancelled_at is null and erased_at is null;
  if found then
    return jsonb_build_object('ok', true, 'erase_on', d.erase_after);
  end if;
  if p.status = 'deleted' then
    return jsonb_build_object('ok', false, 'code', 'already_closed');
  end if;
  why := core.deletion_block(p_user_id, p_scope);
  if why is not null then
    return jsonb_build_object('ok', false, 'code', why);
  end if;

  old := jsonb_build_object('status', case when p_scope = 'account' then p.status::text else
    (select r.status::text from core.account_roles r where r.user_id = p_user_id and r.role::text = p_scope) end);
  if p_scope in ('account', 'merchant') then
    old := old || jsonb_build_object('stores', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'status', s.status, 'accepting', s.accepting_orders))
      from food.stores s where s.owner_id = p_user_id and s.erased_at is null), '[]'));
    update food.stores set status = case when status = 'live' then 'paused' else status end,
      accepting_orders = false
    where owner_id = p_user_id and erased_at is null;
    update food.promotions pr set status = 'ended' from food.stores s
    where s.id = pr.store_id and s.owner_id = p_user_id and pr.status <> 'ended';
    delete from food.store_devices sd using food.stores s where s.id = sd.store_id and s.owner_id = p_user_id;
    delete from core.device_tokens where user_id = p_user_id and app = 'web';
  end if;
  if p_scope in ('account', 'delivery_rider') then
    update food.rider_presence set online = false where rider_id = p_user_id;
    delete from core.device_tokens where user_id = p_user_id and app = 'partner';
  end if;

  insert into core.account_deletions (user_id, scope, before) values (p_user_id, p_scope, old) returning * into d;
  if p_scope = 'account' then
    delete from core.device_tokens where user_id = p_user_id;
    update core.profiles set status = 'deleted' where id = p_user_id;   -- signs out everywhere
  else
    update core.account_roles set status = 'deleted' where user_id = p_user_id and role::text = p_scope;
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_user_id, 'account.delete', 'profile', p_user_id::text, jsonb_build_object('scope', p_scope));
  return jsonb_build_object('ok', true, 'erase_on', d.erase_after);
end;
$$;
revoke all on function core.request_deletion(uuid, text) from public, anon, authenticated;
grant execute on function core.request_deletion(uuid, text) to service_role;

-- "Keep my account" within the 30 days. Promotions stay ended.
create or replace function core.keep_account(p_scope text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := (select auth.uid());
  d core.account_deletions;
begin
  if uid is null then raise exception 'not_signed_in' using errcode = '42501'; end if;
  perform 1 from core.profiles where id = uid for update;
  select * into d from core.account_deletions
  where user_id = uid and scope = p_scope and cancelled_at is null and erased_at is null for update;
  if not found then raise exception 'nothing_to_keep' using errcode = 'P0002'; end if;
  perform set_config('core.restoring', '1', true);
  if p_scope = 'account' then
    update core.profiles set status = (d.before ->> 'status')::core.account_status where id = uid;
  else
    update core.account_roles set status = (d.before ->> 'status')::core.account_status
    where user_id = uid and role::text = p_scope;
  end if;
  perform set_config('core.restoring', '', true);
  -- A store that closes for its own reason (role deletion) stays closed.
  if p_scope = 'merchant' or not exists (
    select 1 from core.account_deletions x where x.user_id = uid and x.scope = 'merchant'
      and x.cancelled_at is null and x.erased_at is null) then
    update food.stores s set status = (b ->> 'status')::food.store_status,
      accepting_orders = (b ->> 'accepting')::boolean
    from jsonb_array_elements(coalesce(d.before -> 'stores', '[]')) b
    where s.id = (b ->> 'id')::uuid and s.owner_id = uid and s.erased_at is null;
  end if;
  update core.account_deletions set cancelled_at = now() where id = d.id;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (uid, 'account.keep', 'profile', uid::text, jsonb_build_object('scope', p_scope));
end;
$$;
revoke all on function core.keep_account(text) from public, anon;
grant execute on function core.keep_account(text) to authenticated;

-- The signed-in person's open deletions.
create or replace function core.my_closings()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('scope', d.scope, 'erase_on', d.erase_after,
    'cash_owed_centavos', case when d.scope <> 'merchant'
      then greatest(food.rider_cash_owed(d.user_id), 0) else 0 end) order by d.id), '[]')
  from core.account_deletions d
  where d.user_id = (select auth.uid()) and d.cancelled_at is null and d.erased_at is null
$$;
revoke all on function core.my_closings() from public, anon;
grant execute on function core.my_closings() to authenticated;

-- ------------------------------------------------------------ bans that hold
create or replace function core.ban_key(p_kind text, p_value text)
returns bytea language sql stable security definer set search_path = '' as $$
  select kyc_private.id_hash(p_kind || ':' || p_value)
$$;
revoke all on function core.ban_key(text, text) from public, anon, authenticated;

create or replace function core.apply_ban_to_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and exists (select 1 from core.banned_keys b
      where b.key_hash = core.ban_key('phone', new.phone) and b.scope = 'account' and b.purge_after > now()) then
    new.status := 'suspended';
  end if;
  return new;
end;
$$;
revoke all on function core.apply_ban_to_profile() from public, anon, authenticated;
create trigger profiles_apply_ban before insert on core.profiles
  for each row execute function core.apply_ban_to_profile();

create or replace function core.apply_ban_to_role()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from core.profiles p join core.banned_keys b
      on b.key_hash = core.ban_key('phone', p.phone) and b.scope = new.role::text and b.purge_after > now()
      where p.id = new.user_id) then
    new.status := 'suspended';
  end if;
  return new;
end;
$$;
revoke all on function core.apply_ban_to_role() from public, anon, authenticated;
create trigger account_roles_apply_ban before insert on core.account_roles
  for each row execute function core.apply_ban_to_role();

-- As in 20261222013000, plus a banned person's ID number.
create or replace function kyc_private.doc_hints(p_doc uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when c.doc_id is null then null else
    c.hints || jsonb_build_object(
      'id_last4', c.id_last4,
      'id_source', c.id_source,
      'duplicates', coalesce((
        select jsonb_agg(distinct x.who) from (
          select p.public_id as who
          from kyc_private.doc_checks o
          join core.profiles p on p.id = o.user_id
          where o.id_hash = c.id_hash and o.user_id <> c.user_id
          union all
          select 'a banned account that was deleted'
          from core.banned_keys b where b.key_hash = c.id_hash and b.purge_after > now()
        ) x), '[]'::jsonb))
  end
  from (select 1) one
  left join kyc_private.doc_checks c on c.doc_id = p_doc
$$;
revoke all on function kyc_private.doc_hints(uuid) from public, anon, authenticated;

-- ----------------------------------------------------------- erase helpers
-- An open report or support ticket on an order: its records wait.
create or replace function food.order_on_hold(p_order uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from food.message_reports r where r.order_id = p_order and r.status = 'open')
      or exists (select 1 from food.support_tickets t where t.order_id = p_order and t.status <> 'closed')
$$;
revoke all on function food.order_on_hold(uuid) from public, anon, authenticated;

-- Only the barangay (and city) of an address text. Express addresses are free
-- text, so keep a part only when it is the name of a real barangay.
create or replace function core.barangay_only(p_text text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce((
    select b.name || coalesce(', ' || c.name, '')
    from regexp_split_to_table(p_text, '\s*,\s*') with ordinality part(txt, n)
    join core.psgc b on b.level = 'barangay'
      and lower(b.name) = lower(regexp_replace(btrim(part.txt), '^(brgy\.?|barangay)\s+', '', 'i'))
    left join core.psgc c on c.code = b.parent_code
    -- The barangay comes after the street; the served city first when names repeat.
    order by part.n desc, b.in_service desc, (p_text ilike '%' || c.name || '%') desc, b.code
    limit 1), 'Address erased')
$$;
revoke all on function core.barangay_only(text) from public, anon, authenticated;

-- About 1 km: enough for the area, not for the house.
create or replace function core.coarse_point(p extensions.geography)
returns extensions.geography language sql immutable set search_path = '' as $$
  select extensions.st_snaptogrid(p::extensions.geometry, 0.01)::extensions.geography
$$;
revoke all on function core.coarse_point(extensions.geography) from public, anon, authenticated;

-- Queues every file in a folder of a bucket.
create or replace function core.queue_folder(p_bucket text, p_folder uuid)
returns void language sql security definer set search_path = '' as $$
  insert into core.erase_files (bucket, path)
  select o.bucket_id, o.name from storage.objects o
  where o.bucket_id = p_bucket and o.name like p_folder::text || '/%'
  on conflict do nothing
$$;
revoke all on function core.queue_folder(text, uuid) from public, anon, authenticated;

-- Removes what one partner role leaves behind.
create or replace function core.erase_partner_role(p_user uuid, p_role core.app_role, p_closed timestamptz, p_status text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  p core.profiles;
  s food.stores;
  shops jsonb := '[]';
begin
  select * into p from core.profiles where id = p_user;
  if p_role = 'merchant' then
    select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'phone', x.phone, 'street', x.street,
        'barangay_code', x.barangay_code, 'lat', x.lat, 'lng', x.lng)), '[]')
      into shops from food.stores x where x.owner_id = p_user and x.erased_at is null;
  end if;
  -- Applicants who were never approved sold and delivered nothing: not kept.
  if p.phone is not null and (coalesce(p_status, 'active') <> 'pending_review'
      or exists (select 1 from food.orders o where o.rider_id = p_user and p_role = 'delivery_rider')
      or exists (select 1 from food.orders o join food.stores x on x.id = o.store_id
                 where x.owner_id = p_user and p_role = 'merchant')) then
    insert into core.closed_partners (user_id, public_id, role, legal_name, phone, stores, closed_at, purge_after)
    values (p_user, p.public_id, p_role, p.display_name, p.phone, shops, p_closed, p_closed + interval '2 years');
  end if;

  if p_role = 'delivery_rider' then
    delete from food.rider_presence where rider_id = p_user;
    delete from food.rider_locations where rider_id = p_user;
  else
    for s in select * from food.stores where owner_id = p_user and erased_at is null loop
      perform core.queue_folder('media', s.id);
      perform core.queue_folder('deposit-qr', s.id);
      delete from core.home_featured where store_id = s.id;
      delete from food.store_devices where store_id = s.id;
      delete from food.deposit_qrs where store_id = s.id;
      delete from food.promotions where store_id = s.id;      -- order lines keep their discount
      delete from food.menu_items where store_id = s.id;      -- order lines keep name and price
      delete from food.menu_categories where store_id = s.id;
      delete from food.store_hours where store_id = s.id;
      delete from food.store_category_links where store_id = s.id;
      update food.store_ratings set note = null where store_id = s.id and note is not null;
      update food.stores set status = 'paused', accepting_orders = false, description = null, phone = null,
        logo_path = null, cover_path = null, street = 'Closed store', location = core.coarse_point(location),
        erased_at = now()
      where id = s.id;
    end loop;
  end if;
end;
$$;
revoke all on function core.erase_partner_role(uuid, core.app_role, timestamptz, text) from public, anon, authenticated;

-- ID documents that no role of the account needs any more: 1 year from closing.
create or replace function core.date_unneeded_documents(p_user uuid, p_closed timestamptz)
returns void language sql security definer set search_path = '' as $$
  update core.kyc_documents d set purge_after = p_closed + interval '1 year'
  where d.user_id = p_user and d.purge_after is null
    and not exists (select 1 from core.account_roles r
      where r.user_id = p_user and d.doc_type = any (core.kyc_required_documents(r.role)))
$$;
revoke all on function core.date_unneeded_documents(uuid, timestamptz) from public, anon, authenticated;

-- ------------------------------------------------------------------- day 30
create or replace function core.erase_closed()
returns int language plpgsql security definer set search_path = '' as $$
declare
  d core.account_deletions;
  p core.profiles;
  r record;
  n int := 0;
  partner boolean;
begin
  for d in
    select * from core.account_deletions
    where cancelled_at is null and erased_at is null and erase_after <= now()
    order by id for update skip locked
  loop
    -- Company cash first; staff record it as handed in (or write it off).
    continue when d.scope <> 'merchant' and food.rider_cash_owed(d.user_id) > 0;
    continue when core.deletion_block(d.user_id, d.scope) = 'open_orders';
    select * into p from core.profiles where id = d.user_id for update;

    -- Keep a ban alive (number and ID, hashed).
    insert into core.banned_keys (key_hash, scope)
    select k.h, b.scope
    from (
      select 'account' as scope where d.scope = 'account' and d.before ->> 'status' = 'suspended'
      union select r2.role::text from core.account_roles r2
        where d.scope = 'account' and r2.user_id = d.user_id and r2.status = 'suspended'
      union select d.scope where d.scope <> 'account' and d.before ->> 'status' = 'suspended'
      union select x.scope from core.account_deletions x
        where d.scope = 'account' and x.user_id = d.user_id and x.scope <> 'account'
          and x.cancelled_at is null and x.erased_at is null and x.before ->> 'status' = 'suspended'
    ) b
    cross join lateral (
      select core.ban_key('phone', p.phone) as h where p.phone is not null
      union select c.id_hash from kyc_private.doc_checks c where c.user_id = d.user_id and c.id_hash is not null
    ) k
    on conflict (key_hash, scope) do update set purge_after = excluded.purge_after;

    if d.scope <> 'account' then
      perform core.erase_partner_role(d.user_id, d.scope::core.app_role, d.requested_at, d.before ->> 'status');
      delete from core.account_roles where user_id = d.user_id and role::text = d.scope;
      -- The account's first role must be one it still has.
      update core.profiles set role = (select r3.role from core.account_roles r3
          where r3.user_id = d.user_id order by r3.created_at limit 1)
      where id = d.user_id and role::text = d.scope
        and exists (select 1 from core.account_roles r3 where r3.user_id = d.user_id);
      perform core.date_unneeded_documents(d.user_id, d.requested_at);
    else
      partner := exists (select 1 from core.account_roles a where a.user_id = d.user_id and a.role in ('delivery_rider', 'merchant'))
        or p.role in ('delivery_rider', 'merchant')
        or exists (select 1 from food.stores s where s.owner_id = d.user_id)
        or exists (select 1 from core.kyc_documents k where k.user_id = d.user_id and k.purge_after is not null);
      for r in select a.role, coalesce((select x.before ->> 'status' from core.account_deletions x
                 where x.user_id = d.user_id and x.scope = a.role::text and x.cancelled_at is null and x.erased_at is null),
                 a.status::text) as st
               from core.account_roles a where a.user_id = d.user_id and a.role in ('delivery_rider', 'merchant')
      loop
        perform core.erase_partner_role(d.user_id, r.role, d.requested_at, r.st);
      end loop;
      -- Stores of accounts deleted before this migration (their roles are gone).
      if exists (select 1 from food.stores s where s.owner_id = d.user_id and s.erased_at is null) then
        perform core.erase_partner_role(d.user_id, 'merchant', d.requested_at, null);
      end if;
      delete from core.account_roles where user_id = d.user_id;

      if partner then
        perform core.date_unneeded_documents(d.user_id, d.requested_at);
        -- Uploads that never became a document.
        insert into core.erase_files (bucket, path)
        select 'kyc', o.name from storage.objects o
        where o.bucket_id = 'kyc' and o.name like d.user_id::text || '/%'
          and not exists (select 1 from core.kyc_documents k where k.storage_path = o.name)
        on conflict do nothing;
      else
        perform core.queue_folder('kyc', d.user_id);
        delete from core.kyc_documents where user_id = d.user_id;
      end if;

      delete from core.addresses where user_id = d.user_id;
      delete from core.device_tokens where user_id = d.user_id;
      delete from core.fee_quotes q where q.user_id = d.user_id
        and not exists (select 1 from food.orders o where o.quote_id = q.id);
      delete from core.user_blocks where blocker_id = d.user_id or blocked_id = d.user_id;
      delete from core.notification_outbox where user_id = d.user_id;
      delete from core.idempotency_keys where user_id = d.user_id;
      delete from food.voucher_claims where user_id = d.user_id;
      update food.store_ratings set note = null where customer_id = d.user_id and note is not null;
      -- Approved places stay on the map without the person.
      insert into core.erase_files (bucket, path)
      select 'place-photos', o.name from storage.objects o
      where o.bucket_id = 'place-photos' and o.name like d.user_id::text || '/%'
        and not exists (select 1 from core.community_places c where c.photo_path = o.name)
      on conflict do nothing;
      delete from core.place_suggestions where user_id = d.user_id;
      delete from core.place_reports where user_id = d.user_id;
      update core.profiles set display_name = null, phone = null where id = d.user_id;
      update auth.users set raw_user_meta_data = '{}' where id = d.user_id;
      update core.account_deletions set erased_at = now()
      where user_id = d.user_id and cancelled_at is null and erased_at is null;
    end if;
    update core.account_deletions set erased_at = now(), before = '{}' where id = d.id;
    insert into core.audit_log (action, target_type, target_id, detail)
    values ('account.erased', 'profile', d.user_id::text, jsonb_build_object('scope', d.scope));
    n := n + 1;
  end loop;
  return n;
end;
$$;
revoke all on function core.erase_closed() from public, anon, authenticated;

-- As in 20261227001000, plus the carried balance of erased old orders.
create or replace function food.rider_cash_owed(p_rider uuid)
returns int language sql stable security definer set search_path = '' as $$
  select (coalesce((select sum(greatest(o.cash_due_centavos - food.store_cash(o) - o.rider_pay_centavos, 0))
                    from food.orders o where o.rider_id = p_rider and o.status = 'delivered'), 0)
        + coalesce((select c.amount_centavos from food.rider_cash_carry c where c.rider_id = p_rider), 0)
        - coalesce((select sum(r.amount_centavos) from food.rider_remittances r
                    where r.rider_id = p_rider), 0))::int
$$;
revoke all on function food.rider_cash_owed(uuid) from public, anon, authenticated;

-- The audit log stays append-only, except for the 2-year clean-up.
create or replace function core.audit_log_block_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' and old.at < now() - interval '2 years'
     and coalesce(current_setting('core.retention', true), '') = '1' then
    return old;
  end if;
  raise exception 'audit_log is append-only' using errcode = '42501';
end;
$$;

-- ------------------------------------------------------------- daily clean-up
create or replace function core.run_retention()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  done constant food.order_status[] := '{delivered,declined,cancelled}';
  c jsonb := '{}';
  n int;
  old_orders uuid[];
begin
  c := c || jsonb_build_object('accounts', core.erase_closed());

  -- Orders of erased customers: only the barangay stays.
  with o as (
    update food.orders x set
      dropoff_text = core.barangay_only(x.dropoff_text), dropoff = core.coarse_point(x.dropoff),
      dropoff_landmark = null, note = null, parcel_description = null,
      recipient_name = null, recipient_phone = null,
      -- Express is picked up at the customer's own place.
      pickup_text = case when x.store_id is null then core.barangay_only(x.pickup_text) else x.pickup_text end,
      pickup = case when x.store_id is null then core.coarse_point(x.pickup) else x.pickup end,
      personal_erased_at = now()
    where x.personal_erased_at is null and x.status = any (done) and not food.order_on_hold(x.id)
      and exists (select 1 from core.account_deletions d
        where d.user_id = x.customer_id and d.scope = 'account' and d.erased_at is not null)
    returning x.quote_id, x.dropoff, x.pickup
  ), q as (
    update core.fee_quotes f set polyline6 = '', h3_r9_cells = '{}', dropoff = o.dropoff, pickup = o.pickup
    from o where f.id = o.quote_id returning 1)
  select count(*) into n from q;
  c := c || jsonb_build_object('orders_cleaned', n);

  -- Pick-up address of a closed store: 2 years, like the merchant's details.
  update food.orders o set pickup_text = s.name, pickup = core.coarse_point(o.pickup)
  from food.stores s
  where s.id = o.store_id and s.erased_at < now() - interval '23 months' and o.pickup_text <> s.name
    and not exists (select 1 from core.closed_partners k
      where k.user_id = s.owner_id and k.role = 'merchant' and k.purge_after > now());

  -- Chat photos 90 days, chat text 180 days after the order. Everyone.
  insert into core.erase_files (bucket, path)
  select 'chat', f.name from storage.objects f
  join food.orders o on o.id = food.order_of_path(f.name)
  where f.bucket_id = 'chat' and o.placed_at < now() - interval '90 days'
    and o.status = any (done) and not food.order_on_hold(o.id)
  on conflict do nothing;
  get diagnostics n = row_count;
  c := c || jsonb_build_object('chat_photos', n);
  update food.order_messages m set photo_path = null, body = coalesce(m.body, 'Photo erased after 90 days.')
  from food.orders o
  where o.id = m.order_id and m.photo_path is not null and o.placed_at < now() - interval '90 days'
    and o.status = any (done) and not food.order_on_hold(o.id);
  delete from food.order_messages m using food.orders o
  where o.id = m.order_id and o.placed_at < now() - interval '180 days'
    and o.status = any (done) and not food.order_on_hold(o.id);
  get diagnostics n = row_count;
  c := c || jsonb_build_object('chat_messages', n);

  -- Reports and support tickets: 2 years after they are closed.
  delete from food.support_tickets where status = 'closed' and closed_at < now() - interval '2 years';
  delete from food.message_reports where status <> 'open' and created_at < now() - interval '2 years';

  -- ID documents past their date. A role added again needs them: clear the date.
  update core.kyc_documents d set purge_after = null
  where d.purge_after is not null and exists (select 1 from core.account_roles r
    where r.user_id = d.user_id and r.status <> 'deleted' and d.doc_type = any (core.kyc_required_documents(r.role)));
  insert into core.erase_files (bucket, path)
  select 'kyc', d.storage_path from core.kyc_documents d where d.purge_after <= now()
  on conflict do nothing;
  delete from core.kyc_documents where purge_after <= now();
  get diagnostics n = row_count;
  c := c || jsonb_build_object('id_documents', n);

  delete from core.closed_partners where purge_after <= now();
  delete from core.banned_keys where purge_after <= now();
  perform set_config('core.retention', '1', true);
  delete from core.audit_log where at < now() - interval '2 years';
  perform set_config('core.retention', '', true);

  -- Orders of erased customers: 7 years. The rider's cash balance is carried.
  select coalesce(array_agg(o.id), '{}') into old_orders from food.orders o
  where o.placed_at < now() - interval '7 years' and o.personal_erased_at is not null
    and not food.order_on_hold(o.id);
  if cardinality(old_orders) > 0 then
    insert into food.rider_cash_carry as k (rider_id, amount_centavos)
    select o.rider_id, sum(greatest(o.cash_due_centavos - food.store_cash(o) - o.rider_pay_centavos, 0))
    from food.orders o where o.id = any (old_orders) and o.rider_id is not null and o.status = 'delivered'
    group by o.rider_id
    on conflict (rider_id) do update set amount_centavos = k.amount_centavos + excluded.amount_centavos;
    update food.support_tickets set order_id = null where order_id = any (old_orders);
    delete from food.orders where id = any (old_orders);
  end if;
  c := c || jsonb_build_object('old_orders', cardinality(old_orders));
  return c;
end;
$$;
revoke all on function core.run_retention() from public, anon, authenticated;
grant execute on function core.run_retention() to service_role;

-- 3:05 AM Manila every day.
select cron.schedule('data-retention-sql', '5 19 * * *', $$select core.run_retention()$$);

-- This clean-up failed as soon as one old quote belonged to an order.
select cron.schedule('purge-fee-quotes', '7 4 * * *',
  $$delete from core.fee_quotes q where q.expires_at < now() - interval '7 days'
    and not exists (select 1 from food.orders o where o.quote_id = q.id)$$);

-- 3:20 AM Manila: files and sign-ins (Edge Function data-retention).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_net')
     and exists (select 1 from pg_namespace where nspname = 'vault') then
    perform cron.schedule('data-retention', '20 19 * * *', $job$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/data-retention',
        headers := jsonb_build_object('Content-Type', 'application/json',
          'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret')),
        body := '{}'::jsonb,
        timeout_milliseconds := 60000)
    $job$);
  end if;
end;
$$;

-- Accounts deleted before this migration: their name and number are gone, so
-- there is nothing to keep. The first daily run erases the rest.
insert into core.account_deletions (user_id, scope, requested_at, erase_after)
select p.id, 'account', p.updated_at, now() from core.profiles p
where p.status = 'deleted';
