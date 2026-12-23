-- Partners page (staff level 1+, no MFA) showed "Not sent yet" for every
-- document: it read core.kyc_documents directly, and those rows are readable
-- only by MFA reviewers (kyc_reviewer_read). Sherwin, Dec 23: merchant side
-- said 4 of 4 sent, admin said none.
-- This gives staff the document STATUS per required type for one role, the
-- same shape as core.my_application. No file paths, no evidence, no checks:
-- those stay in Identity reviews (MFA).
create or replace function core.admin_application(p_user uuid, p_role core.app_role)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  st core.account_status;
begin
  if core.staff_level() < 1 then
    raise exception 'staff_only' using errcode = '42501';
  end if;
  if p_role not in ('delivery_rider', 'merchant') then
    raise exception 'bad_role' using errcode = '22023';
  end if;
  st := core.role_status(p_user, p_role);
  if st is null then
    raise exception 'no_application' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'role', p_role,
    'status', st,
    'required', to_jsonb(core.kyc_required_documents(p_role)),
    'documents', coalesce((
      select jsonb_agg(jsonb_build_object('type', d.doc_type, 'status', d.status, 'note', d.review_note)
        order by d.doc_type)
      from kyc_private.latest_evidence(p_user, p_role) d), '[]'::jsonb));
end;
$$;
revoke all on function core.admin_application(uuid, core.app_role) from public, anon;
grant execute on function core.admin_application(uuid, core.app_role) to authenticated;
