-- One phone number, several roles (Sherwin, Dec 22 2026). Replaces the
-- Dec 15 "one role per account" rule (D15).
--
-- * One login per number. The app opened decides the role:
--   Customer app = customer, Rider app = delivery_rider, web = merchant/staff.
-- * core.account_roles holds the non-staff roles of an account, each with its
--   own status. Customer is active at once; rider and merchant start in
--   pending_review and need KYC + admin approval.
-- * Staff roles (csr, admin_*, super_admin) stay in core.profiles.role and
--   are exclusive: a staff number holds no customer/rider/merchant role.
-- * core.profiles.status is now the account-level status (active, suspended,
--   deleted). Role approval lives in core.account_roles.status.
-- * Conflict checks: a rider never gets their own order or an order from
--   their own store; a merchant cannot order from their own store.

-- ------------------------------------------------------------ table
create table core.account_roles (
  user_id uuid not null references core.profiles (id) on delete cascade,
  role core.app_role not null check (role in ('customer', 'delivery_rider', 'merchant')),
  status core.account_status not null default 'pending_review'
    check (status in ('active', 'pending_review', 'suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, role)
);

comment on table core.account_roles is
  'Non-staff roles of an account (one number, several roles). Written only by SQL functions.';

create index account_roles_role_status_idx on core.account_roles (role, status);

create trigger account_roles_set_updated_at
  before update on core.account_roles
  for each row execute function core.set_updated_at();

-- Staff numbers stay separate.
create or replace function core.account_roles_staff_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from core.profiles p where p.id = new.user_id
             and p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin')) then
    raise exception 'staff_account' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function core.account_roles_staff_guard() from public, anon, authenticated;

create trigger account_roles_staff_guard
  before insert or update on core.account_roles
  for each row execute function core.account_roles_staff_guard();

alter table core.account_roles enable row level security;

create policy account_roles_select_own on core.account_roles
  for select to authenticated using (user_id = (select auth.uid()));
create policy account_roles_staff_read on core.account_roles
  for select to authenticated using (core.staff_level() >= 1);

grant select on core.account_roles to authenticated;
grant all on core.account_roles to service_role;
grant select on core.account_roles to supabase_auth_admin;

-- Backfill: every non-staff profile keeps its one role and status.
insert into core.account_roles (user_id, role, status, created_at)
select p.id, p.role, p.status, p.created_at
from core.profiles p
where p.role in ('customer', 'delivery_rider', 'merchant')
  and p.status in ('active', 'pending_review', 'suspended');

-- Role approval moved to account_roles; the account itself is active.
update core.profiles set status = 'active' where status = 'pending_review';

-- ------------------------------------------------------------ helpers
-- True when the account is active and holds the role in active status.
-- Internal: other users' roles are not exposed to apps.
create or replace function core.has_role(p_user uuid, p_role core.app_role)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_role in ('csr', 'admin_manager', 'admin_executive', 'super_admin') then exists (
      select 1 from core.profiles p where p.id = p_user and p.role = p_role and p.status = 'active')
    else exists (
      select 1 from core.account_roles r
      join core.profiles p on p.id = r.user_id
      where r.user_id = p_user and r.role = p_role and r.status = 'active' and p.status = 'active'
        and p.role not in ('csr', 'admin_manager', 'admin_executive', 'super_admin'))
  end
$$;

revoke all on function core.has_role(uuid, core.app_role) from public, anon, authenticated;
grant execute on function core.has_role(uuid, core.app_role) to service_role;

-- Status of one non-staff role, with a held account winning. Null = no role.
create or replace function core.role_status(p_user uuid, p_role core.app_role)
returns core.account_status
language sql
stable
security definer
set search_path = ''
as $$
  select case when p.status in ('suspended', 'deleted') then p.status else r.status end
  from core.account_roles r
  join core.profiles p on p.id = r.user_id
  where r.user_id = p_user and r.role = p_role
    and p.role not in ('csr', 'admin_manager', 'admin_executive', 'super_admin')
$$;

revoke all on function core.role_status(uuid, core.app_role) from public, anon, authenticated;
grant execute on function core.role_status(uuid, core.app_role) to service_role;

-- Roles map for the access token and the apps: {"customer": "active", ...}.
create or replace function core.roles_json(p_user uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin')
      then jsonb_build_object(p.role::text, p.status::text)
    else coalesce((
      select jsonb_object_agg(r.role::text,
        case when p.status in ('suspended', 'deleted') then p.status::text else r.status::text end)
      from core.account_roles r where r.user_id = p.id), '{}'::jsonb)
  end
  from core.profiles p where p.id = p_user
$$;

revoke all on function core.roles_json(uuid) from public, anon, authenticated;
grant execute on function core.roles_json(uuid) to service_role, supabase_auth_admin;

-- The signed-in user's own roles (used after add_my_role, before the token refreshes).
create or replace function core.my_roles()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(core.roles_json((select auth.uid())), '{}'::jsonb)
$$;

revoke all on function core.my_roles() from public, anon;
grant execute on function core.my_roles() to authenticated;

-- Adds a role to the signed-in account. No SMS code: the user is already
-- signed in with their password. Customer is active at once; rider and
-- merchant wait for KYC + admin approval.
create or replace function core.add_my_role(p_role core.app_role)
returns core.account_status
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  p core.profiles;
  st core.account_status;
begin
  if uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  if p_role is null or p_role not in ('customer', 'delivery_rider', 'merchant') then
    raise exception 'bad_role' using errcode = '22023';
  end if;
  select * into p from core.profiles where id = uid for update;
  if not found or p.status <> 'active' then
    raise exception 'account_inactive' using errcode = '42501';
  end if;
  if p.role in ('csr', 'admin_manager', 'admin_executive', 'super_admin') then
    raise exception 'staff_account' using errcode = '42501';
  end if;
  insert into core.account_roles (user_id, role, status)
  values (uid, p_role, case when p_role = 'customer' then 'active' else 'pending_review' end::core.account_status)
  on conflict (user_id, role) do nothing
  returning status into st;
  if st is null then
    select status into st from core.account_roles where user_id = uid and role = p_role;
  else
    insert into core.audit_log (actor_id, action, target_type, target_id, detail)
    values (uid, 'account.add_role', 'profile', uid::text, jsonb_build_object('role', p_role, 'status', st));
  end if;
  return st;
end;
$$;

revoke all on function core.add_my_role(core.app_role) from public, anon;
grant execute on function core.add_my_role(core.app_role) to authenticated;

-- ------------------------------------------------------------ sign-up + token
create or replace function core.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  wanted text := new.raw_user_meta_data ->> 'signup_as';
  chosen core.app_role := 'customer';
  first_status core.account_status := 'active';
  name text := nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '');
begin
  -- Partner sign-up only asks for a role; it starts in pending_review.
  -- Staff roles are never set here.
  if wanted in ('delivery_rider', 'merchant') then
    chosen := wanted::core.app_role;
    first_status := 'pending_review';
  end if;

  insert into core.profiles (id, phone, role, status, display_name)
  values (
    new.id,
    case when new.phone is null or new.phone = '' then null
         else '+' || ltrim(new.phone, '+') end,
    chosen,
    'active',
    left(name, 80)
  );
  insert into core.account_roles (user_id, role, status) values (new.id, chosen, first_status);
  return new;
end;
$$;

revoke all on function core.handle_new_user() from public, anon, authenticated;

-- app_roles = every role with its status. app_role/app_status stay for
-- older app builds (first role and its status).
create or replace function core.custom_access_token_hook(event jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  claims jsonb := coalesce(event -> 'claims', '{}'::jsonb);
  p record;
  roles jsonb;
begin
  select id, role, status, public_id into p
  from core.profiles
  where id = (event ->> 'user_id')::uuid;

  if found then
    roles := coalesce(core.roles_json(p.id), '{}'::jsonb);
    claims := claims
      || jsonb_build_object('app_role', p.role::text)
      || jsonb_build_object('app_status', coalesce(roles ->> p.role::text, p.status::text))
      || jsonb_build_object('app_roles', roles)
      || jsonb_build_object('public_id', p.public_id);
  else
    claims := claims
      || jsonb_build_object('app_role', null)
      || jsonb_build_object('app_status', null)
      || jsonb_build_object('app_roles', '{}'::jsonb);
  end if;

  return jsonb_set(event, '{claims}', claims);
end;
$$;

grant execute on function core.custom_access_token_hook(jsonb) to supabase_auth_admin;
revoke execute on function core.custom_access_token_hook(jsonb) from public, anon, authenticated;

-- ------------------------------------------------------------ KYC per role
-- Document types the signed-in user may upload now: customer (active) and
-- rider/merchant applications (pending_review). Shared types (ID, selfie)
-- serve every role.
create or replace function kyc_private.my_kyc_doc_types()
returns core.kyc_doc_type[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct t), array[]::core.kyc_doc_type[])
  from core.account_roles r
  join core.profiles p on p.id = r.user_id and p.status = 'active'
  cross join lateral unnest(core.kyc_required_documents(r.role)) t
  where r.user_id = (select auth.uid())
    and ((r.role = 'customer' and r.status = 'active')
      or (r.role in ('delivery_rider', 'merchant') and r.status = 'pending_review'))
$$;

revoke all on function kyc_private.my_kyc_doc_types() from public, anon;
grant execute on function kyc_private.my_kyc_doc_types() to authenticated;

drop policy kyc_owner_insert on core.kyc_documents;
create policy kyc_owner_insert on core.kyc_documents for insert to authenticated
  with check (user_id = (select auth.uid()) and status = 'submitted'
    and reviewer_id is null and reviewed_at is null and notice_version = 'kyc-v1'
    and storage_path like user_id::text || '/' || doc_type::text || '-%'
    and doc_type = any(kyc_private.my_kyc_doc_types())
    and exists (select 1 from storage.objects o where o.bucket_id = 'kyc' and o.name = storage_path));

drop policy kyc_upload_own on storage.objects;
create policy kyc_upload_own on storage.objects for insert to authenticated with check (
  bucket_id = 'kyc' and (storage.foldername(name))[1] = (select auth.uid())::text
  and exists (select 1 from unnest(kyc_private.my_kyc_doc_types()) t
              where storage.filename(name) like t::text || '-%'));

-- Every required document of the role has its latest copy approved.
create or replace function core.kyc_approved_for(p_user uuid, p_role core.app_role)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select cardinality(core.kyc_required_documents(p_role)) > 0
    and cardinality(core.kyc_required_documents(p_role)) = (
      select count(*) from kyc_private.latest_evidence(p_user, p_role) d
      where d.status = 'approved' and d.notice_version = 'kyc-v1'
        and d.reviewer_id is not null and d.reviewed_at is not null)
$$;

revoke all on function core.kyc_approved_for(uuid, core.app_role) from public, anon, authenticated;
grant execute on function core.kyc_approved_for(uuid, core.app_role) to service_role;

-- One-argument form = cash on delivery (customer KYC).
create or replace function core.kyc_approved_for(p_user uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select core.kyc_approved_for(p_user, 'customer')
$$;

create or replace function kyc_private.my_cod_eligible()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(core.has_role((select auth.uid()), 'customer')
    and core.kyc_approved_for((select auth.uid()), 'customer'), false)
$$;

create or replace function core.assert_cod_eligible(p_customer uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if not (core.has_role(p_customer, 'customer') and core.kyc_approved_for(p_customer, 'customer')) then
    raise exception 'cod_kyc_required' using errcode = '42501';
  end if;
end
$$;

-- Review cases are per (person, role). Documents already approved for
-- another role count; only the new (submitted) ones are shown and decided.
drop function core.kyc_review_queue();
drop function kyc_private.review_queue();

create function kyc_private.review_queue()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  result jsonb;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q)), '[]'::jsonb) into result from (
    select p.id as user_id, p.public_id, r.role,
      (select jsonb_agg(jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path)
         order by d.doc_type)
       from kyc_private.latest_evidence(p.id, r.role) d
       where d.status = 'submitted' and d.notice_version = 'kyc-v1') as documents,
      (select coalesce(jsonb_agg(d.doc_type order by d.doc_type), '[]'::jsonb)
       from kyc_private.latest_evidence(p.id, r.role) d
       where d.status = 'approved' and d.notice_version = 'kyc-v1') as already_approved
    from core.account_roles r
    join core.profiles p on p.id = r.user_id and p.status = 'active'
    where ((r.role = 'customer' and r.status = 'active')
        or (r.role in ('delivery_rider', 'merchant') and r.status = 'pending_review'))
      and cardinality(core.kyc_required_documents(r.role)) = (
        select count(*) from kyc_private.latest_evidence(p.id, r.role) d
        where d.status in ('submitted', 'approved') and d.notice_version = 'kyc-v1')
      and exists (select 1 from kyc_private.latest_evidence(p.id, r.role) d
        where d.status = 'submitted' and d.notice_version = 'kyc-v1')
    order by r.created_at, p.id, r.role
    limit 30) q;
  return result;
end
$$;

revoke all on function kyc_private.review_queue() from public, anon;
grant execute on function kyc_private.review_queue() to authenticated;

create function core.kyc_review_queue()
returns jsonb
language sql
stable
set search_path = ''
as $$
  select kyc_private.review_queue()
$$;

revoke all on function core.kyc_review_queue() from public, anon;
grant execute on function core.kyc_review_queue() to authenticated;

drop function core.review_kyc_case(uuid, uuid[], boolean, boolean, boolean, boolean, text);
drop function kyc_private.review_case(uuid, uuid[], boolean, boolean, boolean, boolean, text);

-- Human attestation only, exact evidence IDs. No automatic biometric decision.
create function kyc_private.review_case(p_user uuid, p_role core.app_role, p_documents uuid[],
  p_approve boolean, p_document_checked boolean, p_face_checked boolean, p_live_checked boolean, p_note text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.account_roles%rowtype;
  latest uuid[];
  approved_n int;
  needs_face boolean;
begin
  if not core.is_kyc_reviewer() or p_user = (select auth.uid()) then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select * into r from core.account_roles where user_id = p_user and role = p_role for update;
  if not found or not exists (select 1 from core.profiles p where p.id = p_user and p.status = 'active')
     or not ((r.role = 'customer' and r.status = 'active')
          or (r.role in ('delivery_rider', 'merchant') and r.status = 'pending_review')) then
    raise exception 'kyc_case_unavailable' using errcode = '42501';
  end if;
  select array_agg(d.id order by d.id) into latest
  from kyc_private.latest_evidence(p_user, p_role) d
  where d.status = 'submitted' and d.notice_version = 'kyc-v1';
  select count(*) into approved_n
  from kyc_private.latest_evidence(p_user, p_role) d
  where d.status = 'approved' and d.notice_version = 'kyc-v1';
  if coalesce(cardinality(latest), 0) = 0
     or cardinality(latest) + approved_n <> cardinality(core.kyc_required_documents(p_role))
     or latest is distinct from (select array_agg(x order by x) from unnest(p_documents) x) then
    raise exception 'kyc_case_changed' using errcode = '40001';
  end if;
  -- Face and liveness checks when a new ID or selfie is in the case (not merchants).
  needs_face := p_role <> 'merchant' and exists (select 1 from core.kyc_documents d
    where d.id = any(latest) and d.doc_type in ('government_id', 'selfie'));
  if p_approve is null or (p_approve and
     (p_document_checked is distinct from true or (needs_face and
      (p_face_checked is distinct from true or p_live_checked is distinct from true)))) then
    raise exception 'kyc_checks_required' using errcode = '23514';
  end if;
  if not p_approve and nullif(btrim(p_note), '') is null then
    raise exception 'kyc_reason_required' using errcode = '23514';
  end if;
  if p_approve and exists (select 1 from core.kyc_documents d where d.id = any(latest)
     and not exists (select 1 from storage.objects o where o.bucket_id = 'kyc' and o.name = d.storage_path)) then
    raise exception 'kyc_evidence_missing' using errcode = '23514';
  end if;
  update core.kyc_documents
  set status = case when p_approve then 'approved'::core.kyc_status else 'rejected'::core.kyc_status end,
      reviewer_id = (select auth.uid()), reviewed_at = now(),
      review_note = case when p_approve then null else left(btrim(p_note), 300) end
  where id = any(latest);
  if p_approve and p_role <> 'customer' then
    update core.account_roles set status = 'active' where user_id = p_user and role = p_role;
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values ((select auth.uid()), case when p_approve then 'kyc.approve' else 'kyc.reject' end, 'profile', p_user::text,
    jsonb_build_object('role', p_role, 'evidence', latest, 'document_checked', p_document_checked,
      'face_checked', p_face_checked, 'live_checked', p_live_checked));
end
$$;

revoke all on function kyc_private.review_case(uuid, core.app_role, uuid[], boolean, boolean, boolean, boolean, text)
  from public, anon;
grant execute on function kyc_private.review_case(uuid, core.app_role, uuid[], boolean, boolean, boolean, boolean, text)
  to authenticated;

create function core.review_kyc_case(p_user uuid, p_role core.app_role, p_documents uuid[], p_approve boolean,
  p_document_checked boolean, p_face_checked boolean, p_live_checked boolean, p_note text)
returns void
language sql
set search_path = ''
as $$
  select kyc_private.review_case(p_user, p_role, p_documents, p_approve, p_document_checked,
    p_face_checked, p_live_checked, p_note)
$$;

revoke all on function core.review_kyc_case(uuid, core.app_role, uuid[], boolean, boolean, boolean, boolean, text)
  from public, anon;
grant execute on function core.review_kyc_case(uuid, core.app_role, uuid[], boolean, boolean, boolean, boolean, text)
  to authenticated;

-- ------------------------------------------------------------ stores + orders
create or replace function food.owns_store(p_store_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from food.stores s
    where s.id = p_store_id and s.owner_id = (select auth.uid())
      and core.has_role(s.owner_id, 'merchant')
  );
$$;

create or replace function food.actor_of(p_user_id uuid, p_order food.orders)
returns food.actor_kind
language sql
stable
set search_path = ''
as $$
  select case
    when p.role in ('admin_manager', 'admin_executive', 'super_admin', 'csr') and p.status = 'active' then 'admin'::food.actor_kind
    when p_order.customer_id = p_user_id then 'customer'::food.actor_kind
    when p_order.rider_id = p_user_id then 'rider'::food.actor_kind
    when p_order.store_id is not null and exists (
      select 1 from food.stores s where s.id = p_order.store_id and s.owner_id = p_user_id
    ) and core.has_role(p_user_id, 'merchant') then 'merchant'::food.actor_kind
    else null
  end
  from core.profiles p where p.id = p_user_id;
$$;

create or replace function food.place_order(p_user_id uuid, p_key uuid, p_request_hash text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  idem core.idempotency_result;
  q core.fee_quotes;
  s food.stores;
  a record;
  o food.orders;
  items_total int := 0;
  line record;
  deposit int := 0;
  first_status food.order_status := 'placed';
  result jsonb;
  item_count int;
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome = 'in_progress' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Your order is still being placed.'));
  elsif idem.outcome = 'mismatch' then
    return food.result(422, jsonb_build_object('code', 'key_reused', 'message', 'Please try again.'));
  end if;

  -- The person must be an active customer.
  if not core.has_role(p_user_id, 'customer') then
    result := jsonb_build_object('code', 'not_customer', 'message', 'Only customer accounts can order.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  -- Cash on delivery is the only payment (D6). It needs approved KYC
  -- (Free KYC and COD eligibility). Never trust a client flag for this.
  if not core.kyc_approved_for(p_user_id) then
    result := jsonb_build_object('code', 'cod_kyc_required',
      'message', 'Verify your ID to use cash on delivery.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  select * into q from core.fee_quotes
  where id = (p_payload ->> 'quote_id')::uuid and user_id = p_user_id
  for update;
  if not found or q.expires_at <= now() or exists (select 1 from food.orders where quote_id = q.id) then
    result := jsonb_build_object('code', 'quote_expired', 'message', 'The delivery fee changed. Please check the new fee.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  if q.service = 'express' then
    if coalesce(p_payload ->> 'recipient_phone', '') !~ '^\+639[0-9]{9}$'
       or coalesce(p_payload ->> 'payer', '') not in ('sender', 'recipient')
       or char_length(coalesce(p_payload ->> 'dropoff_text', '')) < 3
       or char_length(coalesce(p_payload ->> 'pickup_text', '')) < 3 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please complete the parcel details.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    insert into food.orders (
      service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note,
      parcel_size, parcel_description, payer, recipient_name, recipient_phone
    ) values (
      'express', 'placed', p_user_id, q.id, q.fee_centavos, q.rider_pay_centavos,
      -- Cash collected by the rider: from the sender at pickup or the recipient at drop-off.
      q.fee_centavos,
      p_payload ->> 'pickup_text', q.pickup, p_payload ->> 'dropoff_text', q.dropoff,
      nullif(p_payload ->> 'dropoff_landmark', ''), nullif(p_payload ->> 'note', ''),
      q.parcel_size, nullif(p_payload ->> 'parcel_description', ''),
      (p_payload ->> 'payer')::food.express_payer, nullif(p_payload ->> 'recipient_name', ''),
      p_payload ->> 'recipient_phone'
    ) returning * into o;
  else
    select * into s from food.stores where id = (p_payload ->> 'store_id')::uuid;
    if not found or not food.store_is_open(s.id) then
      result := jsonb_build_object('code', 'store_closed', 'message', 'This store is closed right now.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if (s.kind = 'pasalubong') <> (q.service = 'pasalubong') then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    select ad.*, b.name as brgy, c.name as city into a
    from core.addresses ad
    join core.psgc b on b.code = ad.barangay_code
    left join core.psgc c on c.code = b.parent_code
    where ad.id = (p_payload ->> 'address_id')::uuid and ad.user_id = p_user_id and ad.location is not null;

    -- The quote must be for THIS store and THIS address (within 50 m).
    if not found
       or extensions.st_dwithin(q.pickup, s.location, 50) is not true
       or extensions.st_dwithin(q.dropoff, a.location, 50) is not true then
      result := jsonb_build_object('code', 'quote_mismatch', 'message', 'The delivery fee changed. Please check the new fee.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;

    select count(*) into item_count from jsonb_array_elements(coalesce(p_payload -> 'items', '[]'::jsonb));
    if item_count = 0 or item_count > 50 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Your cart is empty.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    insert into food.orders (
      service, status, customer_id, store_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, if_missing, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note
    ) values (
      q.service, 'placed', p_user_id, s.id, q.id, q.fee_centavos, q.rider_pay_centavos,
      0, coalesce((p_payload ->> 'if_missing')::food.if_missing, 'remove'),
      s.name || ', ' || s.street, q.pickup,
      a.street || ', ' || a.brgy || coalesce(', ' || a.city, ''), q.dropoff, a.landmark,
      nullif(p_payload ->> 'note', '')
    ) returning * into o;

    -- Prices come from the menu, never from the app.
    for line in
      select m.id, m.name, m.price_centavos, m.is_available, (e ->> 'qty')::int as qty
      from jsonb_array_elements(p_payload -> 'items') e
      left join food.menu_items m on m.id = (e ->> 'menu_item_id')::uuid and m.store_id = s.id
    loop
      if line.id is null or not line.is_available or line.qty is null or line.qty < 1 or line.qty > 50 then
        raise exception 'item_unavailable' using errcode = 'P0001';
      end if;
      insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty)
      values (o.id, line.id, line.name, line.price_centavos, line.qty);
      items_total := items_total + line.price_centavos * line.qty;
    end loop;

    -- Large-order deposit (D27): based on the items total.
    if s.deposit_threshold_centavos is not null and items_total >= s.deposit_threshold_centavos then
      deposit := case s.deposit_kind
        when 'percent' then (items_total * s.deposit_value + 99) / 100
        else least(s.deposit_value, items_total) end;
      first_status := 'awaiting_deposit';
    end if;

    update food.orders set
      items_total_centavos = items_total,
      deposit_centavos = deposit,
      cash_due_centavos = items_total + delivery_fee_centavos - deposit,
      status = first_status
    where id = o.id
    returning * into o;
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor)
  values (o.id, null, o.status, p_user_id, 'customer');

  result := jsonb_build_object('order_id', o.id, 'code', o.code, 'status', o.status,
    'cash_due_centavos', o.cash_due_centavos, 'deposit_centavos', o.deposit_centavos);
  perform core.idempotency_finish(p_user_id, p_key, 201::smallint, result);
  return food.result(201, result);
exception
  when raise_exception then
    if sqlerrm = 'item_unavailable' then
      -- The whole transaction (order rows) rolls back; record the answer in a new key row.
      result := jsonb_build_object('code', 'item_unavailable', 'message', 'An item in your cart is no longer available.');
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    raise;
end;
$$;

create or replace function food.rider_grab(p_user_id uuid, p_key uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  idem core.idempotency_result;
  o food.orders;
  result jsonb;
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.grab', rpad(md5(p_order_id::text), 64, '0'));
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome <> 'new' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Please wait.'));
  end if;

  if not core.has_role(p_user_id, 'delivery_rider') then
    result := jsonb_build_object('code', 'not_rider', 'message', 'Only approved riders can take orders.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  if exists (select 1 from food.orders where rider_id = p_user_id and status in ('accepted', 'preparing', 'ready', 'picked_up')) then
    result := jsonb_build_object('code', 'busy', 'message', 'Finish your current delivery first.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  -- Conflict of interest: never deliver your own order or your own store's order.
  if exists (select 1 from food.orders x left join food.stores s on s.id = x.store_id
             where x.id = p_order_id and (x.customer_id = p_user_id or s.owner_id = p_user_id)) then
    result := jsonb_build_object('code', 'own_order',
      'message', 'You cannot deliver your own order or an order from your own store.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  update food.orders
  set rider_id = p_user_id,
      status = case when flow = 'express' then 'accepted'::food.order_status else status end,
      version = version + 1
  where id = p_order_id and rider_id is null
    and ((flow = 'store' and status in ('accepted', 'preparing', 'ready'))
      or (flow = 'express' and status = 'placed'))
  returning * into o;

  if not found then
    result := jsonb_build_object('code', 'taken', 'message', 'Another rider took this order.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor, note)
  values (o.id, case when o.flow = 'express' then 'placed'::food.order_status else o.status end,
          o.status, p_user_id, 'rider', 'rider assigned');

  result := jsonb_build_object('order_id', o.id, 'status', o.status);
  perform core.idempotency_finish(p_user_id, p_key, 200::smallint, result);
  return food.result(200, result);
end;
$$;

create or replace function food.rider_pool()
 RETURNS TABLE(order_id uuid, code text, service core.service_kind, status food.order_status, pickup_text text, pickup_lat double precision, pickup_lng double precision, dropoff_lat double precision, dropoff_lng double precision, distance_m integer, rider_pay_centavos integer, cash_due_centavos integer, placed_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
  select o.id, o.code, o.service, o.status, o.pickup_text,
    extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
    extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
    q.distance_m, o.rider_pay_centavos, o.cash_due_centavos, o.placed_at
  from food.orders o
  join core.fee_quotes q on q.id = o.quote_id
  join food.rider_presence r on r.rider_id = (select auth.uid())
  cross join core.dispatch_settings ds
  where o.rider_id is null
    and ((o.flow = 'store' and o.status in ('accepted', 'preparing', 'ready'))
      or (o.flow = 'express' and o.status = 'placed'))
    and r.online
    and r.seen_at > now() - make_interval(mins => ds.rider_fresh_minutes)
    -- Pre-filter only (who sees the job); fees and pay use the road route.
    and extensions.st_dwithin(o.pickup, r.position, ds.rider_job_radius_m)
    and core.has_role((select auth.uid()), 'delivery_rider')
    -- Conflict of interest: hide own orders and own store's orders.
    and o.customer_id <> (select auth.uid())
    and not exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = (select auth.uid()))
  order by extensions.st_distance(o.pickup, r.position), o.placed_at
  limit 50;
$$;

create or replace function food.create_my_store(p_name text, p_kind food.store_kind, p_barangay_code text, p_street text, p_lat double precision, p_lng double precision, p_phone text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  uid uuid := (select auth.uid());
  new_id uuid;
begin
  if core.role_status(uid, 'merchant') is distinct from 'active'
     and core.role_status(uid, 'merchant') is distinct from 'pending_review' then
    raise exception 'not_merchant' using errcode = '42501';
  end if;
  if p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  if core.service_area_at(p_lat, p_lng) is null then
    raise exception 'outside_service_area' using errcode = '22023';
  end if;
  insert into food.stores (owner_id, kind, status, name, phone, barangay_code, street, location)
  values (uid, p_kind, 'pending_review', trim(p_name), nullif(p_phone, ''), p_barangay_code, trim(p_street),
    extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography)
  returning id into new_id;
  return new_id;
end;
$$;

create or replace function core.riders_online_in(p_area_id smallint)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
  select count(*)::int
  from food.rider_presence r
  join core.service_areas a on a.id = p_area_id
  where r.online
    and core.has_role(r.rider_id, 'delivery_rider')
    and r.seen_at > now() - make_interval(mins => (select rider_fresh_minutes from core.dispatch_settings))
    and extensions.st_covers(a.area, r.position)
$$;

create or replace function food.rider_heartbeat(p_lat double precision, p_lng double precision)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null or not core.has_role(uid, 'delivery_rider') then
    raise exception 'not_rider' using errcode = '42501';
  end if;
  if p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  insert into food.rider_presence as r (rider_id, position, online, seen_at)
  values (uid, extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography, true, now())
  on conflict (rider_id) do update set position = excluded.position, online = true, seen_at = now();
end;
$$;

create or replace function food.notify_order_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  o food.orders;
  owner uuid;
  data jsonb;
begin
  select * into o from food.orders where id = new.order_id;
  select owner_id into owner from food.stores where id = o.store_id;
  data := jsonb_build_object('type', 'order', 'order_id', o.id::text);

  -- Customer: every change made by someone else.
  if new.actor <> 'customer' then
    perform core.notify(o.customer_id, 'Order ' || o.code, case
      when new.note = 'rider assigned' then 'A rider is assigned to your order.'
      when new.to_status = 'accepted' then 'Your order was accepted.'
      when new.to_status = 'preparing' then 'The store is preparing your order.'
      when new.to_status = 'ready' then 'Your order is ready for pick-up.'
      when new.to_status = 'picked_up' then 'Your order is on the way.'
      when new.to_status = 'delivered' then 'Delivered. Thank you!'
      when new.to_status = 'declined' then 'The store could not take your order.'
      when new.to_status = 'cancelled' then 'Your order was cancelled.'
      else 'Your order was updated.'
    end, data);
  end if;

  -- Merchant: new orders are LOUD (alert channel), customer cancels too.
  if owner is not null and new.to_status in ('placed', 'awaiting_deposit') and new.actor = 'customer' then
    perform core.notify(owner, 'New order ' || o.code,
      case when new.to_status = 'awaiting_deposit' then 'Large order: waiting for the deposit.' else 'Open Byahe365 to accept.' end,
      data, 'alert');
  elsif owner is not null and new.to_status = 'cancelled' and new.actor in ('customer', 'system') then
    perform core.notify(owner, 'Order ' || o.code, 'The order was cancelled.', data);
  end if;

  -- Rider: told when the customer cancels their job.
  if o.rider_id is not null and new.to_status = 'cancelled' then
    perform core.notify(o.rider_id, 'Job ' || o.code, 'This job was cancelled.', data, 'alert');
  end if;

  -- Riders: a new job enters the pool (store accepted, or express placed).
  if o.rider_id is null and (
       (o.flow = 'store' and new.to_status = 'accepted')
    or (o.flow = 'express' and new.to_status = 'placed')) then
    insert into core.notification_outbox (user_id, title, body, data, channel)
    select r.user_id, 'New job', 'Pick up at ' || left(o.pickup_text, 60), data, 'alert'
    from core.account_roles r
    where r.role = 'delivery_rider' and r.status = 'active'
      and core.has_role(r.user_id, 'delivery_rider')
      and r.user_id <> o.customer_id
      and not exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = r.user_id)
      and not exists (select 1 from food.orders a where a.rider_id = r.user_id
        and a.status in ('accepted', 'preparing', 'ready', 'picked_up'))
    limit 300;
  end if;
  return new;
end;
$$;

create or replace function food.orders_dispatch_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  q core.fee_quotes;
  limit_m int;
  st jsonb;
begin
  select * into q from core.fee_quotes where id = new.quote_id;
  -- Conflict of interest: a merchant cannot order from their own store.
  if new.store_id is not null and exists (
    select 1 from food.stores s where s.id = new.store_id and s.owner_id = new.customer_id) then
    raise exception 'own_store_order' using errcode = '42501';
  end if;
  if new.store_id is not null then
    select delivery_limit_m into limit_m from food.stores where id = new.store_id;
    -- Road distance from the quote (OSRM), never straight-line.
    if q.distance_m > limit_m then
      raise exception 'beyond_store_limit' using errcode = '22023';
    end if;
  end if;
  st := core.service_status(q.service,
    extensions.st_y(q.pickup::extensions.geometry), extensions.st_x(q.pickup::extensions.geometry));
  if st ->> 'code' = 'no_riders' then
    raise exception 'no_riders_online' using errcode = '22023';
  elsif st ->> 'code' <> 'ok' then
    raise exception '%', st ->> 'code' using errcode = '22023';
  end if;
  return new;
end;
$$;

-- ------------------------------------------------------------ admin
-- Account-level status: active or suspended (all roles at once).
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
  if p_status not in ('active', 'suspended') or p_user_id = (select auth.uid()) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  update core.profiles set status = p_status where id = p_user_id;
  perform core.audit('account.status', 'profile', p_user_id::text,
    jsonb_build_object('from', target.status, 'to', p_status, 'note', p_note));
end;
$$;

-- One role's status. A rider or merchant goes live only when the latest
-- required evidence for that role is approved.
create or replace function core.admin_set_role_status(p_user_id uuid, p_role core.app_role,
  p_status core.account_status, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.account_roles;
begin
  perform core.require_staff(2);
  if p_user_id = (select auth.uid()) or p_status not in ('active', 'suspended', 'pending_review') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into r from core.account_roles where user_id = p_user_id and role = p_role for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_status = 'active' and p_role in ('delivery_rider', 'merchant')
     and not core.kyc_approved_for(p_user_id, p_role) then
    raise exception 'documents_missing' using errcode = '23514';
  end if;
  update core.account_roles set status = p_status where user_id = p_user_id and role = p_role;
  perform core.audit('account.role_status', 'profile', p_user_id::text,
    jsonb_build_object('role', p_role, 'from', r.status, 'to', p_status, 'note', p_note));
end;
$$;

revoke all on function core.admin_set_role_status(uuid, core.app_role, core.account_status, text) from public, anon;
grant execute on function core.admin_set_role_status(uuid, core.app_role, core.account_status, text) to authenticated;

-- Super admin only. Staff numbers stay separate: making someone staff
-- removes their customer role and is refused while they hold a rider or
-- merchant role. Setting a non-staff role adds it (customer active,
-- rider/merchant pending review).
create or replace function core.admin_set_role(p_user_id uuid, p_role core.app_role)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  old core.app_role;
  is_staff boolean := p_role in ('csr', 'admin_manager', 'admin_executive', 'super_admin');
begin
  perform core.require_staff(4);
  if p_user_id = (select auth.uid()) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select role into old from core.profiles where id = p_user_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if is_staff then
    if exists (select 1 from core.account_roles where user_id = p_user_id and role <> 'customer') then
      raise exception 'partner_roles_in_use' using errcode = '42501';
    end if;
    delete from core.account_roles where user_id = p_user_id;
    update core.profiles set role = p_role where id = p_user_id;
  else
    update core.profiles set role = p_role where id = p_user_id;
    insert into core.account_roles (user_id, role, status)
    values (p_user_id, p_role, case when p_role = 'customer' then 'active' else 'pending_review' end::core.account_status)
    on conflict (user_id, role) do nothing;
  end if;
  perform core.audit('account.role', 'profile', p_user_id::text, jsonb_build_object('from', old, 'to', p_role));
end;
$$;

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
    'partners_pending', (select count(*) from core.account_roles
      where role in ('delivery_rider', 'merchant') and status = 'pending_review'),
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

-- A store goes live only when its owner is an approved merchant.
create or replace function food.admin_set_store_status(p_store_id uuid, p_status food.store_status, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  old food.store_status;
begin
  perform core.require_staff(2);
  select status into old from food.stores where id = p_store_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_status = 'live' and not exists (
    select 1 from food.stores s
    where s.id = p_store_id and core.has_role(s.owner_id, 'merchant')
  ) then
    raise exception 'owner_not_active' using errcode = '23514';
  end if;
  update food.stores set status = p_status where id = p_store_id;
  perform core.audit('store.status', 'store', p_store_id::text,
    jsonb_build_object('from', old, 'to', p_status, 'note', p_note));
end;
$$;
