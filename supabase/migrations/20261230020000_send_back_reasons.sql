-- B365-083 (Sherwin, 2026-12-30, D57): when staff send an ID or selfie back, the
-- reason decides who checks the next one.
--
--   photo        blurry, dark, cut off, wrong side   -> the system checks again
--   wrong_paper  wrong or expired paper              -> the system checks again
--   suspicious   other face, edited, not their own   -> staff, always
--   none         sent back before this rule          -> staff, always
--
-- And: after max_face_tries failed tries in 24 hours (by the system or staff)
-- the next one goes to staff, also with a high score.
--
-- The code is only for staff. The person reads the feedback text, so nobody
-- learns from the app that we suspect something.
create table kyc_private.send_backs (
  doc_id uuid primary key references core.kyc_documents (id) on delete cascade,
  code text not null check (code in ('photo', 'wrong_paper', 'suspicious')),
  created_at timestamptz not null default now()
);
alter table kyc_private.send_backs enable row level security;
revoke all on kyc_private.send_backs from public, anon, authenticated;

-- One staff review that sends back both photos is one try.
create function kyc_private.failed_tries(p_user uuid)
returns int language sql stable security definer set search_path = '' as $$
  select ((select count(*) from kyc_private.face_checks c
      where c.user_id = p_user and c.result = 'reject' and c.created_at > now() - interval '24 hours')
    + (select count(distinct d.reviewed_at) from core.kyc_documents d
      where d.user_id = p_user and d.status = 'rejected' and d.reviewer_id is not null
        and d.doc_type in ('government_id', 'selfie') and d.reviewed_at > now() - interval '24 hours'))::int
$$;
revoke all on function kyc_private.failed_tries(uuid) from public, anon, authenticated;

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
  if not kyc_private.id_is_clean(p_id) then out := out || 'id_number'::text; end if;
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

create or replace function core.kyc_save_face_check(p_user uuid, p_id_doc uuid, p_selfie_doc uuid, p_check jsonb)
returns text language plpgsql security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  old text;
  v_score numeric := (p_check ->> 'score')::numeric;
  why text[] := '{}';
  res text;
begin
  -- One at a time per person.
  perform 1 from core.profiles where id = p_user and status = 'active' for update;
  if not found then return 'staff'; end if;
  select c.result into old from kyc_private.face_checks c where c.id_doc = p_id_doc and c.selfie_doc = p_selfie_doc;
  if old is not null then return old; end if;
  -- Still the newest papers, and staff did not send one back meanwhile.
  if (select count(*) from kyc_private.latest_evidence(p_user, 'customer') d
      where (d.id = p_id_doc and d.doc_type = 'government_id' or d.id = p_selfie_doc and d.doc_type = 'selfie')
        and d.status in ('submitted', 'approved')) <> 2 then
    return 'changed';
  end if;
  select * into cfg from core.kyc_auto_settings;

  if (p_check ->> 'id_face')::boolean is not true then why := why || 'no_face_id'::text; end if;
  if (p_check ->> 'selfie_face')::boolean is not true then why := why || 'no_face_selfie'::text; end if;
  if why = '{}' and (v_score is null or v_score < cfg.face_reject) then why := array['mismatch']; end if;

  if why <> '{}' then
    if not cfg.enabled then
      why := why || 'off'::text;
      res := 'staff';
    elsif kyc_private.failed_tries(p_user) >= cfg.max_face_tries then
      why := why || 'tries'::text;
      res := 'staff';
    else
      res := 'reject';
    end if;
  else
    why := kyc_private.staff_reasons(p_user, p_id_doc, p_selfie_doc, p_check);
    res := case when why = '{}' then 'pass' else 'staff' end;
  end if;

  insert into kyc_private.face_checks (user_id, id_doc, selfie_doc, result, reasons, score, detail)
  values (p_user, p_id_doc, p_selfie_doc, res, why, v_score, p_check);

  if res = 'pass' then
    insert into kyc_private.auto_passes (user_id, id_doc, selfie_doc) values (p_user, p_id_doc, p_selfie_doc)
    on conflict (user_id) do update set id_doc = excluded.id_doc, selfie_doc = excluded.selfie_doc, passed_at = now();
  elsif res = 'reject' then
    -- Only new papers go back; a paper that staff approved stays approved.
    -- reviewer_id stays empty: the system did it, not a person.
    update core.kyc_documents d set status = 'rejected', reviewed_at = now(),
      review_note = case
        when 'mismatch' = any (why) and d.id = p_id_doc then 'The face on this ID and in your selfie look different. Send a clear photo of your own ID.'
        when 'mismatch' = any (why) then 'The face in your selfie and on your ID look different. Take it again in good light, without a cap, mask or glasses.'
        when d.id = p_id_doc then 'We could not see a face on this photo. Send the side of your ID with your picture, close and clear.'
        else 'We could not see your face well. Take the live selfie again in good light, alone in the picture.' end
    where d.status = 'submitted' and (
      (d.id = p_id_doc and ('mismatch' = any (why) or 'no_face_id' = any (why)))
      or (d.id = p_selfie_doc and ('mismatch' = any (why) or 'no_face_selfie' = any (why))));
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (null, 'kyc.face_check', 'profile', p_user::text,
    jsonb_build_object('result', res, 'reasons', why, 'score', v_score, 'evidence', jsonb_build_array(p_id_doc, p_selfie_doc)));
  return res;
end;
$$;

-- Writes the codes of papers that THIS review just sent back.
create function kyc_private.save_send_backs(p_user uuid, p_codes jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  codes jsonb := coalesce(p_codes, '{}'::jsonb);
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  if jsonb_typeof(codes) <> 'object'
     or exists (select 1 from jsonb_each_text(codes) e where e.value is null or e.value not in ('photo', 'wrong_paper', 'suspicious'))
     or exists (select 1 from jsonb_object_keys(codes) k where not exists (
       select 1 from core.kyc_documents d where d.id::text = k and d.user_id = p_user and d.status = 'rejected'
         and d.reviewer_id = (select auth.uid()) and d.reviewed_at = now())) then
    raise exception 'bad_reason' using errcode = '22023';
  end if;
  insert into kyc_private.send_backs (doc_id, code)
  select e.key::uuid, e.value from jsonb_each_text(codes) e
  on conflict (doc_id) do nothing;
  if codes <> '{}'::jsonb then
    perform core.audit('kyc.send_back_reasons', 'profile', p_user::text, codes);
  end if;
end;
$$;
revoke all on function kyc_private.save_send_backs(uuid, jsonb) from public, anon;
grant execute on function kyc_private.save_send_backs(uuid, jsonb) to authenticated;

-- p_codes is new; a staff page that is still open calls it without.
drop function core.review_kyc_person(uuid, uuid[], jsonb, boolean, boolean, boolean);
create function core.review_kyc_person(p_user uuid, p_documents uuid[], p_send_back jsonb,
  p_document_checked boolean, p_face_checked boolean, p_live_checked boolean, p_codes jsonb default null)
returns void language sql set search_path = '' as $$
  select kyc_private.review_person(p_user, p_documents, p_send_back,
    p_document_checked, p_face_checked, p_live_checked);
  select kyc_private.save_send_backs(p_user, p_codes);
$$;
revoke all on function core.review_kyc_person(uuid, uuid[], jsonb, boolean, boolean, boolean, jsonb) from public, anon;
grant execute on function core.review_kyc_person(uuid, uuid[], jsonb, boolean, boolean, boolean, jsonb) to authenticated;
