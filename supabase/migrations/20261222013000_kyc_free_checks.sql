-- Free KYC checks (Sherwin, Dec 22 2026): hints for staff, never an approval.
--  * The phone checks the photo (sharp, bright, face found) and reads the ID
--    text (name match, 18+, expiry, ID number). The ID text never leaves the
--    phone; only the results and a keyed hash of the ID number are stored.
--  * Same ID number on ANOTHER account = possible duplicate. The same account
--    holding several roles is not a duplicate.
--  * Phone results can be faked by a modified app, so staff see them as hints.
--    Staff can type the ID number from the photo to check it themselves.
--  * New consent text kyc-v2 mentions the checks; kyc-v1 stays valid.

create or replace function kyc_private.notice_ok(v text)
returns boolean language sql immutable set search_path = '' as $$
  select v in ('kyc-v1', 'kyc-v2')
$$;

alter table core.kyc_documents drop constraint kyc_documents_notice_version_check;
alter table core.kyc_documents add constraint kyc_documents_notice_version_check
  check (notice_version is null or notice_version in ('kyc-v1', 'kyc-v2'));

drop policy kyc_owner_insert on core.kyc_documents;
create policy kyc_owner_insert on core.kyc_documents for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'submitted' and reviewer_id is null and reviewed_at is null
    and notice_version in ('kyc-v1', 'kyc-v2')
    and storage_path like (user_id::text || '/' || doc_type::text || '-%')
    and doc_type = any (kyc_private.my_kyc_doc_types())
    and exists (select 1 from storage.objects o
      where o.bucket_id = 'kyc' and o.name = kyc_documents.storage_path));

-- Key for the ID number hash. Made here, never leaves the database.
create table kyc_private.id_hash_key (
  id boolean primary key default true check (id),
  key bytea not null default extensions.gen_random_bytes(32)
);
insert into kyc_private.id_hash_key default values;
revoke all on kyc_private.id_hash_key from public, anon, authenticated;

create table kyc_private.doc_checks (
  doc_id uuid primary key references core.kyc_documents(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  hints jsonb not null default '{}'::jsonb
    check (jsonb_typeof(hints) = 'object' and pg_column_size(hints) <= 2048),
  id_hash bytea,
  id_last4 text check (id_last4 ~ '^[A-Z0-9]{1,4}$'),
  id_source text check (id_source in ('phone', 'staff')),
  updated_at timestamptz not null default now()
);
create index doc_checks_id_hash_idx on kyc_private.doc_checks (id_hash) where id_hash is not null;
alter table kyc_private.doc_checks enable row level security;
revoke all on kyc_private.doc_checks from public, anon, authenticated;

-- Upper-case letters and digits only; null when it can't be an ID number.
create or replace function kyc_private.clean_id_number(p text)
returns text language sql immutable set search_path = '' as $$
  select case when c ~ '^[A-Z0-9]{6,20}$' and c ~ '[0-9]{4}' then c end
  from (select upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9]', '', 'g')) as c) x
$$;

create or replace function kyc_private.id_hash(p_clean text)
returns bytea language sql stable security definer set search_path = '' as $$
  select extensions.hmac(convert_to(p_clean, 'UTF8'), k.key, 'sha256')
  from kyc_private.id_hash_key k
$$;
revoke all on function kyc_private.id_hash(text) from public, anon, authenticated;

-- Hints for one document, with other accounts that sent the same ID number.
create or replace function kyc_private.doc_hints(p_doc uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when c.doc_id is null then null else
    c.hints || jsonb_build_object(
      'id_last4', c.id_last4,
      'id_source', c.id_source,
      'duplicates', coalesce((
        select jsonb_agg(distinct p.public_id)
        from kyc_private.doc_checks o
        join core.profiles p on p.id = o.user_id
        where o.id_hash = c.id_hash and o.user_id <> c.user_id), '[]'::jsonb))
  end
  from (select 1) one
  left join kyc_private.doc_checks c on c.doc_id = p_doc
$$;
revoke all on function kyc_private.doc_hints(uuid) from public, anon, authenticated;

-- Owner: save what the phone found for a document still waiting for review.
create or replace function core.kyc_save_checks(p_doc uuid, p_hints jsonb, p_id_number text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
  clean text := kyc_private.clean_id_number(p_id_number);
begin
  if me is null then raise exception 'not_signed_in' using errcode = '42501'; end if;
  if p_hints is null or jsonb_typeof(p_hints) <> 'object' or pg_column_size(p_hints) > 2048 then
    raise exception 'bad_hints' using errcode = '22023';
  end if;
  if not exists (select 1 from core.kyc_documents d
                 where d.id = p_doc and d.user_id = me and d.status = 'submitted') then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  insert into kyc_private.doc_checks (doc_id, user_id, hints, id_hash, id_last4, id_source)
  values (p_doc, me, p_hints - 'id_last4' - 'id_source' - 'duplicates',
    case when clean is not null then kyc_private.id_hash(clean) end,
    case when clean is not null then right(clean, 4) end,
    case when clean is not null then 'phone' end)
  on conflict (doc_id) do update set
    hints = excluded.hints,
    -- A number typed by staff wins over the phone's reading.
    id_hash = case when kyc_private.doc_checks.id_source = 'staff'
      then kyc_private.doc_checks.id_hash else excluded.id_hash end,
    id_last4 = case when kyc_private.doc_checks.id_source = 'staff'
      then kyc_private.doc_checks.id_last4 else excluded.id_last4 end,
    id_source = case when kyc_private.doc_checks.id_source = 'staff'
      then 'staff' else excluded.id_source end,
    updated_at = now()
  where kyc_private.doc_checks.doc_id = excluded.doc_id;
end $$;
revoke all on function core.kyc_save_checks(uuid, jsonb, text) from public, anon;
grant execute on function core.kyc_save_checks(uuid, jsonb, text) to authenticated;

-- Reviewer: type the ID number seen on the photo; returns the hints again.
create or replace function core.kyc_check_id_number(p_doc uuid, p_id_number text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  clean text := kyc_private.clean_id_number(p_id_number);
  owner uuid;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  if clean is null then raise exception 'bad_id_number' using errcode = '22023'; end if;
  select d.user_id into owner from core.kyc_documents d where d.id = p_doc;
  if owner is null then raise exception 'not_found' using errcode = 'P0002'; end if;
  insert into kyc_private.doc_checks (doc_id, user_id, id_hash, id_last4, id_source)
  values (p_doc, owner, kyc_private.id_hash(clean), right(clean, 4), 'staff')
  on conflict (doc_id) do update set id_hash = excluded.id_hash,
    id_last4 = excluded.id_last4, id_source = 'staff', updated_at = now()
  where kyc_private.doc_checks.doc_id = excluded.doc_id;
  perform core.audit('kyc.id_number_checked', 'kyc_documents', p_doc::text,
    jsonb_build_object('id_last4', right(clean, 4)));
  return kyc_private.doc_hints(p_doc);
end $$;
revoke all on function core.kyc_check_id_number(uuid, text) from public, anon;
grant execute on function core.kyc_check_id_number(uuid, text) to authenticated;

create or replace function kyc_private.can_read_evidence(p_path text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
 select core.is_kyc_reviewer() and exists(select 1 from core.kyc_documents d
 where d.storage_path = p_path and d.status = 'submitted' and kyc_private.notice_ok(d.notice_version))
$$

;
create or replace function core.kyc_approved_for(p_user uuid, p_role core.app_role)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $$
  select cardinality(core.kyc_required_documents(p_role)) > 0
    and cardinality(core.kyc_required_documents(p_role)) = (
      select count(*) from kyc_private.latest_evidence(p_user, p_role) d
      where d.status = 'approved' and kyc_private.notice_ok(d.notice_version)
        and d.reviewer_id is not null and d.reviewed_at is not null)
$$

;
create or replace function kyc_private.review_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  result jsonb;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q)), '[]'::jsonb) into result from (
    select p.id as user_id, p.public_id, r.role,
      (select jsonb_agg(jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path,
           'checks', kyc_private.doc_hints(d.id))
         order by d.doc_type)
       from kyc_private.latest_evidence(p.id, r.role) d
       where d.status = 'submitted' and kyc_private.notice_ok(d.notice_version)) as documents,
      (select coalesce(jsonb_agg(d.doc_type order by d.doc_type), '[]'::jsonb)
       from kyc_private.latest_evidence(p.id, r.role) d
       where d.status = 'approved' and kyc_private.notice_ok(d.notice_version)) as already_approved
    from core.account_roles r
    join core.profiles p on p.id = r.user_id and p.status = 'active'
    where ((r.role = 'customer' and r.status = 'active')
        or (r.role in ('delivery_rider', 'merchant') and r.status = 'pending_review'))
      and cardinality(core.kyc_required_documents(r.role)) = (
        select count(*) from kyc_private.latest_evidence(p.id, r.role) d
        where d.status in ('submitted', 'approved') and kyc_private.notice_ok(d.notice_version))
      and exists (select 1 from kyc_private.latest_evidence(p.id, r.role) d
        where d.status = 'submitted' and kyc_private.notice_ok(d.notice_version))
    order by r.created_at, p.id, r.role
    limit 30) q;
  return result;
end
$$

;
create or replace function kyc_private.review_case(p_user uuid, p_role core.app_role, p_documents uuid[], p_approve boolean, p_document_checked boolean, p_face_checked boolean, p_live_checked boolean, p_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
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
  where d.status = 'submitted' and kyc_private.notice_ok(d.notice_version);
  select count(*) into approved_n
  from kyc_private.latest_evidence(p_user, p_role) d
  where d.status = 'approved' and kyc_private.notice_ok(d.notice_version);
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
$$

;
