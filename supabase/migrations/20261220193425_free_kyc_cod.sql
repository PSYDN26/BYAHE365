-- Candidate migration: generate filename with CLI; tested in ephemeral CI DB.
create schema if not exists kyc_private;
revoke all on schema kyc_private from public, anon, authenticated;
grant usage on schema kyc_private to authenticated, service_role;

create function core.kyc_required_documents(p_role core.app_role)
returns core.kyc_doc_type[] language sql immutable set search_path = '' as $$
 select case p_role
 when 'customer' then array['government_id','selfie']::core.kyc_doc_type[]
 when 'delivery_rider' then array['government_id','selfie','drivers_license','vehicle_or_cr','nbi_clearance']::core.kyc_doc_type[]
 when 'merchant' then array['government_id','business_permit','dti_or_sec','bir_2303']::core.kyc_doc_type[]
 else array[]::core.kyc_doc_type[] end
$$;
revoke all on function core.kyc_required_documents(core.app_role) from public, anon;
grant execute on function core.kyc_required_documents(core.app_role) to authenticated, service_role;
alter table core.kyc_documents add column notice_version text
 check (notice_version is null or notice_version = 'kyc-v1');
create index kyc_latest_idx on core.kyc_documents (user_id,doc_type,created_at desc,id desc);
revoke insert on core.kyc_documents from authenticated;
grant insert (doc_type,storage_path,notice_version) on core.kyc_documents to authenticated;
drop policy kyc_owner_insert on core.kyc_documents;
create policy kyc_owner_insert on core.kyc_documents for insert to authenticated
 with check (user_id = (select auth.uid()) and status = 'submitted'
 and reviewer_id is null and reviewed_at is null and notice_version = 'kyc-v1'
 and storage_path like user_id::text || '/' || doc_type::text || '-%'
 and exists(select 1 from core.profiles p where p.id = (select auth.uid())
 and ((p.role = 'customer' and p.status = 'active') or
 (p.role in ('delivery_rider','merchant') and p.status = 'pending_review'))
 and doc_type = any(core.kyc_required_documents(p.role)))
 and exists(select 1 from storage.objects o where o.bucket_id = 'kyc' and o.name = storage_path));
drop policy kyc_upload_own on storage.objects;
create policy kyc_upload_own on storage.objects for insert to authenticated with check (
 bucket_id = 'kyc' and (storage.foldername(name))[1] = (select auth.uid())::text
 and exists(select 1 from core.profiles p where p.id = (select auth.uid())
 and ((p.role = 'customer' and p.status = 'active') or
 (p.role in ('delivery_rider','merchant') and p.status = 'pending_review'))
 and exists(select 1 from unnest(core.kyc_required_documents(p.role)) t
 where storage.filename(name) like t::text || '-%')));

create function core.is_kyc_reviewer() returns boolean language sql stable set search_path = '' as $$
 select coalesce((select auth.jwt()->>'aal') = 'aal2'
 and core.current_role() in ('admin_manager','super_admin'),false)
$$;
revoke all on function core.is_kyc_reviewer() from public, anon;
grant execute on function core.is_kyc_reviewer() to authenticated;
create function kyc_private.can_read_evidence(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$
 select core.is_kyc_reviewer() and exists(select 1 from core.kyc_documents d
 where d.storage_path = p_path and d.status = 'submitted' and d.notice_version = 'kyc-v1')
$$;
revoke all on function kyc_private.can_read_evidence(text) from public, anon;
grant execute on function kyc_private.can_read_evidence(text) to authenticated;
create policy kyc_reviewer_submitted_storage on storage.objects for select to authenticated
 using (bucket_id = 'kyc' and kyc_private.can_read_evidence(name));

create function kyc_private.latest_evidence(p_user uuid,p_role core.app_role)
returns setof core.kyc_documents language sql stable set search_path = '' as $$
 select distinct on (d.doc_type) d.* from core.kyc_documents d
 where d.user_id = p_user and d.doc_type = any(core.kyc_required_documents(p_role))
 order by d.doc_type,d.created_at desc,d.id desc
$$;
revoke all on function kyc_private.latest_evidence(uuid,core.app_role) from public, anon, authenticated;
grant execute on function kyc_private.latest_evidence(uuid,core.app_role) to service_role;
create function core.kyc_approved_for(p_user uuid)
returns boolean language sql stable security invoker set search_path = '' as $$
 select coalesce((select cardinality(core.kyc_required_documents(p.role)) > 0
 and cardinality(core.kyc_required_documents(p.role)) =
 (select count(*) from kyc_private.latest_evidence(p.id,p.role) d where d.status = 'approved'
 and d.notice_version = 'kyc-v1' and d.reviewer_id is not null and d.reviewed_at is not null)
 from core.profiles p where p.id = p_user),false)
$$;
revoke all on function core.kyc_approved_for(uuid) from public, anon, authenticated;
grant execute on function core.kyc_approved_for(uuid) to service_role;
create function kyc_private.my_cod_eligible()
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from core.profiles p where p.id = (select auth.uid())
 and p.role = 'customer' and p.status = 'active' and core.kyc_approved_for(p.id))
$$;
revoke all on function kyc_private.my_cod_eligible() from public, anon;
grant execute on function kyc_private.my_cod_eligible() to authenticated;
create function core.my_cod_eligible() returns boolean language sql stable set search_path = '' as $$
 select kyc_private.my_cod_eligible()
$$;
revoke all on function core.my_cod_eligible() from public, anon;
grant execute on function core.my_cod_eligible() to authenticated;

-- Order-create must call this inside its future transaction.
create function core.assert_cod_eligible(p_customer uuid) returns void
language plpgsql set search_path = '' as $$
begin
 if not exists(select 1 from core.profiles p where p.id = p_customer and p.role = 'customer'
 and p.status = 'active' and core.kyc_approved_for(p.id)) then
 raise exception 'cod_kyc_required' using errcode = '42501';
 end if;
end
$$;
revoke all on function core.assert_cod_eligible(uuid) from public, anon, authenticated;
grant execute on function core.assert_cod_eligible(uuid) to service_role;

create function kyc_private.review_queue() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare result jsonb;
begin
 if not core.is_kyc_reviewer() then
 raise exception 'kyc_reviewer_required' using errcode = '42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) into result from (
 select p.id as user_id,p.public_id,p.role,
 (select jsonb_agg(jsonb_build_object('id',d.id,'type',d.doc_type,'path',d.storage_path)
 order by d.doc_type) from kyc_private.latest_evidence(p.id,p.role) d) as documents
 from core.profiles p where ((p.role = 'customer' and p.status = 'active') or
 (p.role in ('delivery_rider','merchant') and p.status = 'pending_review'))
 and cardinality(core.kyc_required_documents(p.role)) > 0
 and cardinality(core.kyc_required_documents(p.role)) =
 (select count(*) from kyc_private.latest_evidence(p.id,p.role) d
 where d.status = 'submitted' and d.notice_version = 'kyc-v1')
 order by p.created_at,p.id limit 30) q;
 return result;
end
$$;
revoke all on function kyc_private.review_queue() from public, anon;
grant execute on function kyc_private.review_queue() to authenticated;
create function core.kyc_review_queue() returns jsonb language sql stable set search_path = '' as $$
 select kyc_private.review_queue()
$$;
revoke all on function core.kyc_review_queue() from public, anon;
grant execute on function core.kyc_review_queue() to authenticated;

-- Human attestation only, exact evidence IDs. No automatic biometric decision.
create function kyc_private.review_case(p_user uuid,p_documents uuid[],p_approve boolean,
 p_document_checked boolean,p_face_checked boolean,p_live_checked boolean,p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare p core.profiles%rowtype; latest uuid[];
begin
 if not core.is_kyc_reviewer() or p_user = (select auth.uid()) then
 raise exception 'kyc_reviewer_required' using errcode = '42501'; end if;
 select * into p from core.profiles where id = p_user for update;
 if not found or not ((p.role = 'customer' and p.status = 'active') or
 (p.role in ('delivery_rider','merchant') and p.status = 'pending_review')) then
 raise exception 'kyc_case_unavailable' using errcode = '42501'; end if;
 select array_agg(d.id order by d.id) into latest from kyc_private.latest_evidence(p.id,p.role) d
 where d.status = 'submitted' and d.notice_version = 'kyc-v1';
 if coalesce(cardinality(latest),0) <> cardinality(core.kyc_required_documents(p.role))
 or latest is distinct from (select array_agg(x order by x) from unnest(p_documents) x) then
 raise exception 'kyc_case_changed' using errcode = '40001'; end if;
 if p_approve is null or (p_approve and
 (p_document_checked is distinct from true or (p.role <> 'merchant' and
 (p_face_checked is distinct from true or p_live_checked is distinct from true)))) then
 raise exception 'kyc_checks_required' using errcode = '23514'; end if;
 if not p_approve and nullif(btrim(p_note),'') is null then
 raise exception 'kyc_reason_required' using errcode = '23514'; end if;
 if p_approve and exists(select 1 from core.kyc_documents d where d.id = any(latest)
 and not exists(select 1 from storage.objects o where o.bucket_id = 'kyc' and o.name = d.storage_path)) then
 raise exception 'kyc_evidence_missing' using errcode = '23514'; end if;
 update core.kyc_documents set status = case when p_approve then 'approved'::core.kyc_status
 else 'rejected'::core.kyc_status end,reviewer_id = (select auth.uid()),reviewed_at = now(),
 review_note = case when p_approve then null else left(btrim(p_note),300) end where id = any(latest);
 if p_approve and p.role <> 'customer' then update core.profiles set status = 'active' where id = p.id; end if;
 insert into core.audit_log(actor_id,action,target_type,target_id,detail)
 values ((select auth.uid()),case when p_approve then 'kyc.approve' else 'kyc.reject' end,'profile',p.id::text,
 jsonb_build_object('role',p.role,'evidence',latest,'document_checked',p_document_checked,
 'face_checked',p_face_checked,'live_checked',p_live_checked));
end
$$;
revoke all on function kyc_private.review_case(uuid,uuid[],boolean,boolean,boolean,boolean,text) from public, anon;
grant execute on function kyc_private.review_case(uuid,uuid[],boolean,boolean,boolean,boolean,text) to authenticated;
create function core.review_kyc_case(p_user uuid,p_documents uuid[],p_approve boolean,
 p_document_checked boolean,p_face_checked boolean,p_live_checked boolean,p_note text)
returns void language sql set search_path = '' as $$
 select kyc_private.review_case(p_user,p_documents,p_approve,p_document_checked,p_face_checked,p_live_checked,p_note)
$$;
revoke all on function core.review_kyc_case(uuid,uuid[],boolean,boolean,boolean,boolean,text) from public, anon;
grant execute on function core.review_kyc_case(uuid,uuid[],boolean,boolean,boolean,boolean,text) to authenticated;
