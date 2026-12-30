-- B365-085 (Sherwin, 2026-12-30): staff see one standard table of everything
-- the system checked, with the result, what is needed, and pass / staff / fail.
-- And the reason 'id_number' ("not read, or another account uses it") becomes
-- three: id_unread, id_used, id_banned.

create function kyc_private.id_number_state(p_doc uuid)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select case
      when c.id_hash is null then 'unread'
      when exists (select 1 from core.banned_keys b where b.key_hash = c.id_hash and b.purge_after > now()) then 'banned'
      when exists (select 1 from kyc_private.doc_checks o where o.id_hash = c.id_hash and o.user_id <> c.user_id) then 'used'
      else 'read' end
    from kyc_private.doc_checks c where c.doc_id = p_doc), 'unread')
$$;
revoke all on function kyc_private.id_number_state(uuid) from public, anon, authenticated;

-- One rule for both.
create or replace function kyc_private.id_is_clean(p_doc uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select kyc_private.id_number_state(p_doc) = 'read'
$$;

create or replace function kyc_private.staff_reasons(p_user uuid, p_id uuid, p_selfie uuid, p_check jsonb)
returns text[] language plpgsql stable security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  g jsonb;
  s jsonb;
  out text[] := '{}';
begin
  select * into cfg from core.kyc_auto_settings;
  select c.hints into g from kyc_private.doc_checks c where c.doc_id = p_id;
  select c.hints into s from kyc_private.doc_checks c where c.doc_id = p_selfie;
  if not cfg.enabled then out := out || 'off'::text; end if;
  if coalesce((p_check ->> 'score')::numeric, 0) < cfg.face_pass then out := out || 'score'::text; end if;
  -- The faces inside the live selfie must be one person too.
  if coalesce((p_check ->> 'same')::numeric, 0) < 0.4 then out := out || 'same'::text; end if;
  if (s @> '{"live":{"oval":true,"closer":true,"turn":true}}') is not true
     or (p_check ->> 'turned')::boolean is false then out := out || 'steps'::text; end if;
  if (p_check ->> 'face_follows')::boolean is not true
     or (cfg.need_eyes and (p_check ->> 'eyes_follow')::boolean is not true) then out := out || 'colors'::text; end if;
  if (g @> '{"sharp":true,"bright":true}') is not true then out := out || 'photo'::text; end if;
  if (g @> '{"name":"match"}') is not true then out := out || 'name'::text; end if;
  if (g @> '{"adult":true}') is not true then out := out || 'age'::text; end if;
  -- An ID without an expiry date has no 'expired' result.
  if g @> '{"expired":true}' then out := out || 'expired'::text; end if;
  if kyc_private.id_number_state(p_id) <> 'read' then
    out := out || ('id_' || kyc_private.id_number_state(p_id));
  end if;
  -- Staff sent a paper back as suspicious, or gave no reason code: a person looks
  -- first. After a photo problem or a wrong paper the new one is checked as usual.
  if exists (select 1 from core.kyc_documents d
    where d.user_id = p_user and d.status = 'rejected' and d.reviewer_id is not null
      and not exists (select 1 from kyc_private.send_backs b
        where b.doc_id = d.id and b.code in ('photo', 'wrong_paper'))) then
    out := out || 'sent_back'::text;
  end if;
  if kyc_private.failed_tries(p_user) >= cfg.max_face_tries then out := out || 'tries'::text; end if;
  -- A ban of any kind.
  if exists (select 1 from core.profiles p cross join unnest(array['account', 'delivery_rider', 'merchant']) x(scope)
    where p.id = p_user and core.is_banned(p.id, p.phone, x.scope)) then
    out := out || 'ban'::text;
  end if;
  if cfg.hold_repeat_numbers and kyc_private.number_repeats(p_user) then out := out || 'number'::text; end if;
  return out;
end;
$$;

-- What staff still have to look at gets the exact reason too.
update kyc_private.face_checks c
set reasons = array_replace(c.reasons, 'id_number',
  case kyc_private.id_number_state(c.id_doc) when 'used' then 'id_used' when 'banned' then 'id_banned' else 'id_unread' end)
where 'id_number' = any (c.reasons);

-- Failed tries (system and staff) in the 24 hours before one check.
create function kyc_private.failed_tries_before(p_user uuid, p_at timestamptz)
returns int language sql stable security definer set search_path = '' as $$
  select ((select count(*) from kyc_private.face_checks c
      where c.user_id = p_user and c.result = 'reject' and c.created_at < p_at and c.created_at > p_at - interval '24 hours')
    + (select count(distinct d.reviewed_at) from core.kyc_documents d
      where d.user_id = p_user and d.status = 'rejected' and d.reviewer_id is not null
        and d.doc_type in ('government_id', 'selfie') and d.reviewed_at < p_at and d.reviewed_at > p_at - interval '24 hours'))::int
$$;
revoke all on function kyc_private.failed_tries_before(uuid, timestamptz) from public, anon, authenticated;

-- One row per check: k = what, v = the result, need = the limit (when it is a
-- number), r = pass / staff / fail / info. 'info' never changes the decision.
-- The app writes the words. The decision itself is staff_reasons; this only
-- shows the same facts. Color limits: supabase/functions/_shared/face/colors.ts.
create function kyc_private.check_table(f kyc_private.face_checks)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  d jsonb := coalesce(f.detail, '{}');
  g jsonb;
  s jsonb;
  same numeric := (d ->> 'same')::numeric;
  num text := kyc_private.id_number_state(f.id_doc);
  tries int := kyc_private.failed_tries_before(f.user_id, f.created_at);
  steps boolean;
begin
  select * into cfg from core.kyc_auto_settings;
  select c.hints into g from kyc_private.doc_checks c where c.doc_id = f.id_doc;
  select c.hints into s from kyc_private.doc_checks c where c.doc_id = f.selfie_doc;
  steps := (s @> '{"live":{"oval":true,"closer":true,"turn":true}}') is true and (d ->> 'turned')::boolean is not false;
  return jsonb_build_array(
    jsonb_build_object('k', 'id_face', 'v', d -> 'id_face',
      'r', case when (d ->> 'id_face')::boolean then 'pass' else 'fail' end),
    jsonb_build_object('k', 'selfie_face', 'v', d -> 'selfie_face',
      'r', case when (d ->> 'selfie_face')::boolean then 'pass' else 'fail' end),
    jsonb_build_object('k', 'score', 'v', round(f.score::numeric, 2), 'need', cfg.face_pass,
      'r', case when f.score is null or f.score < cfg.face_reject then 'fail' when f.score < cfg.face_pass then 'staff' else 'pass' end),
    jsonb_build_object('k', 'score_more', 'v', (select jsonb_agg(round(x::numeric, 2))
        from unnest(array[d ->> 'id_closer', d ->> 'id_color']) x where x is not null), 'r', 'info'),
    jsonb_build_object('k', 'same', 'v', round(same, 2), 'need', 0.4,
      'r', case when same >= 0.4 then 'pass' else 'staff' end),
    jsonb_build_object('k', 'steps', 'v', steps, 'r', case when steps then 'pass' else 'staff' end),
    jsonb_build_object('k', 'color_face', 'v', round((d ->> 'color_face')::numeric, 2), 'need', 0.03,
      'r', case when (d ->> 'face_follows')::boolean then 'pass' else 'staff' end),
    jsonb_build_object('k', 'color_eyes', 'v', round((d ->> 'color_eyes')::numeric, 2), 'need', 0.05,
      'r', case when (d ->> 'eyes_follow')::boolean then 'pass' when cfg.need_eyes then 'staff' else 'info' end),
    jsonb_build_object('k', 'sharp', 'v', g -> 'sharp', 'r', case when (g ->> 'sharp')::boolean then 'pass' else 'staff' end),
    jsonb_build_object('k', 'bright', 'v', g -> 'bright', 'r', case when (g ->> 'bright')::boolean then 'pass' else 'staff' end),
    jsonb_build_object('k', 'name', 'v', g -> 'name', 'r', case when g ->> 'name' = 'match' then 'pass' else 'staff' end),
    jsonb_build_object('k', 'adult', 'v', g -> 'adult',
      'r', case (g ->> 'adult')::boolean when true then 'pass' when false then 'fail' else 'staff' end),
    -- Many Philippine IDs have no expiry date.
    jsonb_build_object('k', 'expired', 'v', g -> 'expired',
      'r', case (g ->> 'expired')::boolean when true then 'fail' when false then 'pass' else 'info' end),
    jsonb_build_object('k', 'id_number', 'v', num,
      'r', case num when 'read' then 'pass' when 'unread' then 'staff' else 'fail' end),
    jsonb_build_object('k', 'tries', 'v', tries, 'need', cfg.max_face_tries,
      'r', case when tries >= cfg.max_face_tries then 'staff' else 'pass' end),
    jsonb_build_object('k', 'sent_back', 'v', 'sent_back' = any (f.reasons),
      'r', case when 'sent_back' = any (f.reasons) then 'staff' else 'pass' end),
    jsonb_build_object('k', 'number', 'v', kyc_private.number_repeats(f.user_id),
      'r', case when not kyc_private.number_repeats(f.user_id) then 'pass' when cfg.hold_repeat_numbers then 'staff' else 'info' end),
    jsonb_build_object('k', 'ban', 'v', 'ban' = any (f.reasons),
      'r', case when 'ban' = any (f.reasons) then 'fail' else 'pass' end));
end;
$$;
revoke all on function kyc_private.check_table(kyc_private.face_checks) from public, anon, authenticated;

create or replace function kyc_private.review_queue()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  result jsonb;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q) - 'since' - 'later' order by q.later, q.since, q.user_id), '[]'::jsonb) into result from (
    select p.id as user_id, p.public_id, c.since, c.documents, r.roles,
      kyc_private.live_need(p.id) as live,
      a.passed as auto_passed,
      a.passed and r.roles = '["customer"]'::jsonb as later,
      (select jsonb_build_object('result', f.result, 'reasons', f.reasons, 'score', round(f.score::numeric, 2),
          'face_follows', f.detail -> 'face_follows', 'eyes_follow', f.detail -> 'eyes_follow',
          'color_face', f.detail -> 'color_face', 'color_eyes', f.detail -> 'color_eyes',
          'table', kyc_private.check_table(f))
       from kyc_private.face_checks f
       where f.id_doc = (select l.id from kyc_private.latest_evidence(p.id, 'customer') l where l.doc_type = 'government_id')
         and f.selfie_doc = (select l.id from kyc_private.latest_evidence(p.id, 'customer') l where l.doc_type = 'selfie')) as face,
      (select jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path)
       from kyc_private.compare_document(p.id) d limit 1) as compare
    from core.profiles p
    cross join lateral (
      select min(d.created_at) as since,
        jsonb_agg(jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path,
          'checks', kyc_private.doc_hints(d.id)) order by d.doc_type) as documents
      from kyc_private.case_documents(p.id) d) c
    cross join lateral (select kyc_private.auto_passed(p.id) as passed) a
    cross join lateral (select jsonb_agg(x.role order by x.role) as roles from kyc_private.ready_roles(p.id) x(role)) r
    where p.status = 'active' and c.documents is not null
      and exists (select 1 from core.kyc_documents k where k.user_id = p.id and k.status = 'submitted')
    order by later, c.since, p.id
    limit 30) q;
  return result;
end
$$;
