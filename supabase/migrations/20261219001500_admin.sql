-- Phase 5: admin and support. Staff use the Partners website.
-- Levels: csr 1 (support), admin_manager 2, admin_executive 3, super_admin 4.
--   csr      read users, orders, chats; close reports; cancel orders (order-move)
--   manager  + approve partners, KYC, stores, store categories, homepage
--   exec     + read the audit log
--   super    + change roles (make staff)
-- Every admin write goes through a function that records core.audit_log.

create or replace function core.staff_level()
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select case p.role
      when 'csr' then 1 when 'admin_manager' then 2
      when 'admin_executive' then 3 when 'super_admin' then 4 else 0 end
    from core.profiles p where p.id = (select auth.uid()) and p.status = 'active'
  ), 0)
$$;

revoke all on function core.staff_level() from public, anon;
grant execute on function core.staff_level() to authenticated;

create or replace function core.require_staff(p_level int)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if core.staff_level() < p_level then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  return (select auth.uid());
end;
$$;

revoke all on function core.require_staff(int) from public, anon, authenticated;

create or replace function core.audit(p_action text, p_type text, p_id text, p_detail jsonb default '{}')
returns void
language sql
security definer
set search_path = ''
as $$
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values ((select auth.uid()), p_action, p_type, p_id, coalesce(p_detail, '{}'))
$$;

revoke all on function core.audit(text, text, text, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------- read access
create policy profiles_staff_read on core.profiles for select to authenticated
  using (core.staff_level() >= 1);
create policy kyc_staff_read on core.kyc_documents for select to authenticated
  using (core.staff_level() >= 2);
create policy kyc_files_staff_read on storage.objects for select to authenticated
  using (bucket_id = 'kyc' and core.staff_level() >= 2);
create policy stores_staff_read on food.stores for select to authenticated
  using (core.staff_level() >= 1);
create policy orders_staff_read on food.orders for select to authenticated
  using (core.staff_level() >= 1);
create policy order_items_staff_read on food.order_items for select to authenticated
  using (core.staff_level() >= 1);
create policy order_events_staff_read on food.order_events for select to authenticated
  using (core.staff_level() >= 1);
create policy order_messages_staff_read on food.order_messages for select to authenticated
  using (core.staff_level() >= 1);
create policy chat_files_staff_read on storage.objects for select to authenticated
  using (bucket_id = 'chat' and core.staff_level() >= 1);
create policy message_reports_staff_read on food.message_reports for select to authenticated
  using (core.staff_level() >= 1);
create policy audit_log_exec_read on core.audit_log for select to authenticated
  using (core.staff_level() >= 3);
grant select on core.audit_log to authenticated;
grant select on core.profiles to authenticated;
grant select on core.kyc_documents to authenticated;

-- ------------------------------------------------------------ partner review
create or replace function core.admin_set_account_status(p_user_id uuid, p_status core.account_status, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  target core.profiles;
begin
  perform core.require_staff(2);
  select * into target from core.profiles where id = p_user_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if target.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin') and core.staff_level() < 4 then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_status = 'deleted' or p_user_id = (select auth.uid()) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  -- A partner can go live only with every required document approved.
  if p_status = 'active' and target.role in ('delivery_rider', 'merchant') and exists (
    select 1 from unnest(case target.role
        -- Same lists as KycDocType.requiredFor in the app.
        when 'delivery_rider' then array['government_id', 'selfie', 'drivers_license', 'vehicle_or_cr',
          'nbi_clearance']::core.kyc_doc_type[]
        else array['government_id', 'business_permit', 'dti_or_sec', 'bir_2303',
          'storefront_photo']::core.kyc_doc_type[] end) req(t)
    where not exists (
      select 1 from core.kyc_documents k where k.user_id = p_user_id and k.doc_type = req.t and k.status = 'approved'
    )
  ) then
    raise exception 'documents_missing' using errcode = '23514';
  end if;
  update core.profiles set status = p_status where id = p_user_id;
  perform core.audit('account.status', 'profile', p_user_id::text,
    jsonb_build_object('from', target.status, 'to', p_status, 'note', p_note));
end;
$$;

revoke all on function core.admin_set_account_status(uuid, core.account_status, text) from public, anon;
grant execute on function core.admin_set_account_status(uuid, core.account_status, text) to authenticated;

create or replace function core.admin_review_kyc(p_doc_id uuid, p_approve boolean, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  if not p_approve and coalesce(char_length(trim(p_note)), 0) < 3 then
    raise exception 'note_needed' using errcode = '23514';
  end if;
  update core.kyc_documents
  set status = case when p_approve then 'approved'::core.kyc_status else 'rejected'::core.kyc_status end,
      reviewer_id = (select auth.uid()), reviewed_at = now(), review_note = left(p_note, 300)
  where id = p_doc_id;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  perform core.audit(case when p_approve then 'kyc.approve' else 'kyc.reject' end, 'kyc', p_doc_id::text,
    jsonb_build_object('note', p_note));
end;
$$;

revoke all on function core.admin_review_kyc(uuid, boolean, text) from public, anon;
grant execute on function core.admin_review_kyc(uuid, boolean, text) to authenticated;

create or replace function core.admin_set_role(p_user_id uuid, p_role core.app_role)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  old core.app_role;
begin
  perform core.require_staff(4);
  if p_user_id = (select auth.uid()) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select role into old from core.profiles where id = p_user_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  update core.profiles set role = p_role where id = p_user_id;
  perform core.audit('account.role', 'profile', p_user_id::text, jsonb_build_object('from', old, 'to', p_role));
end;
$$;

revoke all on function core.admin_set_role(uuid, core.app_role) from public, anon;
grant execute on function core.admin_set_role(uuid, core.app_role) to authenticated;

-- ---------------------------------------------------------------- stores
create or replace function food.admin_set_store_status(p_store_id uuid, p_status food.store_status, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  old food.store_status;
begin
  perform core.require_staff(2);
  select status into old from food.stores where id = p_store_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_status = 'live' and not exists (
    select 1 from food.stores s join core.profiles p on p.id = s.owner_id
    where s.id = p_store_id and p.status = 'active'
  ) then
    raise exception 'owner_not_active' using errcode = '23514';
  end if;
  update food.stores set status = p_status where id = p_store_id;
  perform core.audit('store.status', 'store', p_store_id::text,
    jsonb_build_object('from', old, 'to', p_status, 'note', p_note));
end;
$$;

revoke all on function food.admin_set_store_status(uuid, food.store_status, text) from public, anon;
grant execute on function food.admin_set_store_status(uuid, food.store_status, text) to authenticated;

-- Store categories: admin-managed list (D26), up to 3 per store.
create policy store_categories_staff_read on food.store_categories for select to authenticated
  using (core.staff_level() >= 2);
create policy store_categories_staff_write on food.store_categories for all to authenticated
  using (core.staff_level() >= 2) with check (core.staff_level() >= 2);
grant insert, update, delete on food.store_categories to authenticated;

-- ---------------------------------------------------------------- reports
create or replace function food.admin_close_report(p_report_id bigint, p_status text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  if p_status not in ('reviewed', 'closed') then
    raise exception 'bad_status' using errcode = '22023';
  end if;
  update food.message_reports set status = p_status where id = p_report_id;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  perform core.audit('report.' || p_status, 'report', p_report_id::text, jsonb_build_object('note', p_note));
end;
$$;

revoke all on function food.admin_close_report(bigint, text, text) from public, anon;
grant execute on function food.admin_close_report(bigint, text, text) to authenticated;

-- ---------------------------------------------------- homepage manager (D20)
-- Manual banners and featured stores. When none are set, the app shows the
-- best-rated live stores (simple automatic fallback; scoring D21 comes later).
create table core.home_banners (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 2 and 80),
  subtitle text check (char_length(subtitle) <= 140),
  photo_path text not null,
  link_store_id uuid references food.stores (id) on delete set null,
  link_service core.service_kind,
  sort smallint not null default 0,
  is_active boolean not null default true,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now()
);

create table core.home_featured (
  store_id uuid primary key references food.stores (id) on delete cascade,
  sort smallint not null default 0,
  created_at timestamptz not null default now()
);

alter table core.home_banners enable row level security;
alter table core.home_featured enable row level security;
create policy home_banners_public_read on core.home_banners for select to anon, authenticated
  using (is_active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()));
create policy home_banners_staff on core.home_banners for all to authenticated
  using (core.staff_level() >= 2) with check (core.staff_level() >= 2);
create policy home_featured_public_read on core.home_featured for select to anon, authenticated using (true);
create policy home_featured_staff on core.home_featured for all to authenticated
  using (core.staff_level() >= 2) with check (core.staff_level() >= 2);
grant usage on schema core to anon;
grant select on core.home_banners, core.home_featured to anon, authenticated;
grant insert, update, delete on core.home_banners, core.home_featured to authenticated;

-- Banner photos live in the public media bucket under home/.
create policy media_home_staff_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = 'home' and core.staff_level() >= 2);
create policy media_home_staff_delete on storage.objects for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = 'home' and core.staff_level() >= 2);

-- ---------------------------------------------------------------- dashboard
create or replace function core.admin_counts()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return jsonb_build_object(
    'partners_pending', (select count(*) from core.profiles where status = 'pending_review'),
    'kyc_pending', (select count(*) from core.kyc_documents where status = 'submitted'),
    'stores_pending', (select count(*) from food.stores where status = 'pending_review'),
    'reports_open', (select count(*) from food.message_reports where status = 'open'),
    'orders_active', (select count(*) from food.orders
      where status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')),
    'orders_today', (select count(*) from food.orders
      where placed_at >= date_trunc('day', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila'),
    'delivered_today', (select count(*) from food.orders where status = 'delivered'
      and updated_at >= date_trunc('day', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila')
  );
end;
$$;

revoke all on function core.admin_counts() from public, anon;
grant execute on function core.admin_counts() to authenticated;

-- Guests only read the two home tables; no core function is open to them.
revoke execute on all functions in schema core from anon;
