-- B365-078 (D52): verify the person once, for all roles.
--  * Everyone sends ID + selfie, stores too. A role adds only its own papers.
--  * One review per person, with every new paper of every role that is complete.
--  * Staff send back only the bad papers, each with its own reason.
--  * When only the ID or only the selfie is new, staff also see the approved
--    other one, so they can really compare the two.

create or replace function core.kyc_required_documents(p_role core.app_role)
returns core.kyc_doc_type[] language sql immutable set search_path = '' as $$
 select case p_role
 when 'customer' then array['government_id','selfie']::core.kyc_doc_type[]
 when 'delivery_rider' then array['government_id','selfie','drivers_license','vehicle_or_cr','nbi_clearance']::core.kyc_doc_type[]
 when 'merchant' then array['government_id','selfie','business_permit','dti_or_sec','bir_2303']::core.kyc_doc_type[]
 else array[]::core.kyc_doc_type[] end
$$;

-- What the signed-in user may upload now. New: an active rider or store may
-- also send a paper that was never approved (stores approved before this rule
-- have no selfie). They stay active meanwhile.
create or replace function kyc_private.my_kyc_doc_types()
returns core.kyc_doc_type[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct t), array[]::core.kyc_doc_type[])
  from core.account_roles r
  join core.profiles p on p.id = r.user_id and p.status = 'active'
  cross join lateral unnest(core.kyc_required_documents(r.role)) t
  where r.user_id = (select auth.uid())
    and ((r.role = 'customer' and r.status = 'active')
      or (r.role in ('delivery_rider', 'merchant') and (r.status = 'pending_review'
        or (r.status = 'active' and not exists (
          select 1 from kyc_private.latest_evidence(r.user_id, r.role) d
          where d.doc_type = t and d.status = 'approved')))))
$$;

-- Roles of one person that staff can review now: every paper of the role is
-- sent or approved, and at least one waits for review.
create function kyc_private.ready_roles(p_user uuid)
returns setof core.app_role
language sql stable set search_path = '' as $$
  select r.role
  from core.account_roles r
  join core.profiles p on p.id = r.user_id and p.status = 'active'
  cross join lateral (
    select count(*) filter (where d.status in ('submitted', 'approved')) as sent,
           count(*) filter (where d.status = 'submitted') as waiting
    from kyc_private.latest_evidence(r.user_id, r.role) d
    where kyc_private.notice_ok(d.notice_version)) n
  where r.user_id = p_user
    and ((r.role = 'customer' and r.status = 'active')
      or (r.role in ('delivery_rider', 'merchant') and r.status in ('pending_review', 'active')))
    and n.sent = cardinality(core.kyc_required_documents(r.role))
    and n.waiting > 0
$$;
revoke all on function kyc_private.ready_roles(uuid) from public, anon, authenticated;

-- The new papers in one person's review. A shared paper is listed one time.
create function kyc_private.case_documents(p_user uuid)
returns setof core.kyc_documents
language sql stable set search_path = '' as $$
  select distinct on (d.id) d.*
  from kyc_private.ready_roles(p_user) r(role)
  cross join lateral kyc_private.latest_evidence(p_user, r.role) d
  where d.status = 'submitted' and kyc_private.notice_ok(d.notice_version)
  order by d.id
$$;
revoke all on function kyc_private.case_documents(uuid) from public, anon, authenticated;

-- The approved ID (when only the selfie is new) or selfie (when only the ID is new).
create function kyc_private.compare_document(p_user uuid)
returns setof core.kyc_documents
language sql stable set search_path = '' as $$
  select l.*
  from kyc_private.latest_evidence(p_user, 'customer') l
  where l.status = 'approved' and kyc_private.notice_ok(l.notice_version)
    and exists (select 1 from kyc_private.case_documents(p_user) c
      where c.doc_type in ('government_id', 'selfie') and c.doc_type <> l.doc_type)
$$;
revoke all on function kyc_private.compare_document(uuid) from public, anon, authenticated;

create or replace function kyc_private.can_read_evidence(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select core.is_kyc_reviewer() and exists (
    select 1 from core.kyc_documents d
    where d.storage_path = p_path and kyc_private.notice_ok(d.notice_version)
      and (d.status = 'submitted'
        or (d.status = 'approved' and d.doc_type in ('government_id', 'selfie')
          and exists (select 1 from kyc_private.compare_document(d.user_id) c where c.id = d.id))))
$$;

create or replace function kyc_private.review_queue()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  result jsonb;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q) - 'since' order by q.since, q.user_id), '[]'::jsonb) into result from (
    select p.id as user_id, p.public_id, c.since, c.documents,
      (select jsonb_agg(r.role order by r.role) from kyc_private.ready_roles(p.id) r(role)) as roles,
      (select jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path)
       from kyc_private.compare_document(p.id) d limit 1) as compare
    from core.profiles p
    cross join lateral (
      select min(d.created_at) as since,
        jsonb_agg(jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path,
          'checks', kyc_private.doc_hints(d.id)) order by d.doc_type) as documents
      from kyc_private.case_documents(p.id) d) c
    where p.status = 'active' and c.documents is not null
      and exists (select 1 from core.kyc_documents k where k.user_id = p.id and k.status = 'submitted')
    order by c.since, p.id
    limit 30) q;
  return result;
end
$$;

drop function core.review_kyc_case(uuid, core.app_role, uuid[], boolean, boolean, boolean, boolean, text);
drop function kyc_private.review_case(uuid, core.app_role, uuid[], boolean, boolean, boolean, boolean, text);

-- One review of one person. p_documents = exactly the papers the reviewer saw.
-- p_send_back = {"<document id>": "reason"}; every other paper is approved.
create function kyc_private.review_person(p_user uuid, p_documents uuid[], p_send_back jsonb,
  p_document_checked boolean, p_face_checked boolean, p_live_checked boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  back jsonb := coalesce(p_send_back, '{}'::jsonb);
  latest uuid[];
  approved uuid[];
  ready core.app_role[];
  activated core.app_role[];
  needs_face boolean;
begin
  if not core.is_kyc_reviewer() or p_user = (select auth.uid()) then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  perform 1 from core.profiles where id = p_user and status = 'active' for update;
  if not found then
    raise exception 'kyc_case_unavailable' using errcode = '42501';
  end if;
  perform 1 from core.account_roles where user_id = p_user for update;
  select array_agg(r.role order by r.role) into ready from kyc_private.ready_roles(p_user) r(role);
  select array_agg(d.id order by d.id) into latest from kyc_private.case_documents(p_user) d;
  if latest is null
     or latest is distinct from (select array_agg(x order by x) from unnest(p_documents) x) then
    raise exception 'kyc_case_changed' using errcode = '40001';
  end if;
  if jsonb_typeof(back) <> 'object'
     or exists (select 1 from jsonb_object_keys(back) k where k <> all (latest::text[])) then
    raise exception 'kyc_case_changed' using errcode = '40001';
  end if;
  if exists (select 1 from jsonb_each_text(back) e where nullif(btrim(e.value), '') is null) then
    raise exception 'kyc_reason_required' using errcode = '23514';
  end if;
  select array_agg(x order by x) into approved from unnest(latest) x where not back ? x::text;

  if approved is not null then
    -- Compare the face as soon as this review leaves both ID and selfie approved.
    needs_face := exists (select 1 from core.kyc_documents d
        where d.id = any (approved) and d.doc_type in ('government_id', 'selfie'))
      and (select count(*) = 2 from kyc_private.latest_evidence(p_user, 'customer') l
        where l.id = any (approved)
          or (l.status = 'approved' and kyc_private.notice_ok(l.notice_version)));
    if p_document_checked is distinct from true or (needs_face and
       (p_face_checked is distinct from true or p_live_checked is distinct from true)) then
      raise exception 'kyc_checks_required' using errcode = '23514';
    end if;
    if exists (select 1 from core.kyc_documents d where d.id = any (approved)
       and not exists (select 1 from storage.objects o where o.bucket_id = 'kyc' and o.name = d.storage_path)) then
      raise exception 'kyc_evidence_missing' using errcode = '23514';
    end if;
  end if;

  update core.kyc_documents d
  set status = case when back ? d.id::text then 'rejected' else 'approved' end::core.kyc_status,
      reviewer_id = (select auth.uid()), reviewed_at = now(),
      review_note = left(btrim(back ->> d.id::text), 300)
  where d.id = any (latest);

  with a as (
    update core.account_roles r set status = 'active'
    where r.user_id = p_user and r.role = any (ready) and r.status = 'pending_review'
      and core.kyc_approved_for(p_user, r.role)
    returning r.role)
  select array_agg(a.role order by a.role) into activated from a;

  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values ((select auth.uid()), case when back = '{}'::jsonb then 'kyc.approve' else 'kyc.reject' end,
    'profile', p_user::text,
    jsonb_build_object('roles', ready, 'activated', coalesce(activated, '{}'), 'evidence', latest,
      'sent_back', (select coalesce(jsonb_agg(k), '[]'::jsonb) from jsonb_object_keys(back) k),
      'document_checked', p_document_checked, 'face_checked', p_face_checked, 'live_checked', p_live_checked));
end
$$;
revoke all on function kyc_private.review_person(uuid, uuid[], jsonb, boolean, boolean, boolean) from public, anon;
grant execute on function kyc_private.review_person(uuid, uuid[], jsonb, boolean, boolean, boolean) to authenticated;

create function core.review_kyc_person(p_user uuid, p_documents uuid[], p_send_back jsonb,
  p_document_checked boolean, p_face_checked boolean, p_live_checked boolean)
returns void language sql set search_path = '' as $$
  select kyc_private.review_person(p_user, p_documents, p_send_back,
    p_document_checked, p_face_checked, p_live_checked)
$$;
revoke all on function core.review_kyc_person(uuid, uuid[], jsonb, boolean, boolean, boolean) from public, anon;
grant execute on function core.review_kyc_person(uuid, uuid[], jsonb, boolean, boolean, boolean) to authenticated;
