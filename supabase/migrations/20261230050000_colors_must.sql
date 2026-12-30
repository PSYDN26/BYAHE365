-- B365-086 (Sherwin, 2026-12-30, D58): the color test is mandatory. The server
-- never passed a selfie without it; now the selfie is also sent back at once
-- instead of waiting for staff. A person who can not do it (light sensitive,
-- or the camera page does not work) asks for our staff in the app. Staff can
-- approve a selfie without the colors only after a video call or meeting.

create function kyc_private.colors_seen(p_check jsonb)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce((p_check ->> 'face_follows')::boolean, false)
$$;
revoke all on function kyc_private.colors_seen(jsonb) from public, anon, authenticated;

-- The app sets this when the person taps "I can not do the color test".
create function kyc_private.asked_staff(p_selfie uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select c.hints @> '{"live":{"staff":true}}' from kyc_private.doc_checks c where c.doc_id = p_selfie), false)
$$;
revoke all on function kyc_private.asked_staff(uuid) from public, anon, authenticated;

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
  if kyc_private.asked_staff(p_selfie) then out := out || 'asked_staff'::text;
  elsif (p_check ->> 'face_follows')::boolean is not true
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
  -- The color test is a must (D58). Not seen: only the selfie goes back. Who
  -- can not do it asks for staff, and staff must see that person live.
  if why = '{}' and cfg.enabled and not kyc_private.colors_seen(p_check) and not kyc_private.asked_staff(p_selfie_doc) then
    why := array['no_colors'];
  end if;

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
        when 'no_colors' = any (why) then 'The light of your screen did not show on your face. Take the live selfie again indoors, away from sunlight, with a bright screen, and do the color step.'
        when d.id = p_id_doc then 'We could not see a face on this photo. Send the side of your ID with your picture, close and clear.'
        else 'We could not see your face well. Take the live selfie again in good light, alone in the picture.' end
    where d.status = 'submitted' and (
      (d.id = p_id_doc and ('mismatch' = any (why) or 'no_face_id' = any (why)))
      or (d.id = p_selfie_doc and ('mismatch' = any (why) or 'no_face_selfie' = any (why) or 'no_colors' = any (why))));
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (null, 'kyc.face_check', 'profile', p_user::text,
    jsonb_build_object('result', res, 'reasons', why, 'score', v_score, 'evidence', jsonb_build_array(p_id_doc, p_selfie_doc)));
  return res;
end;
$$;

-- Staff: a video call or meeting also when our server did not see the colors.
create or replace function kyc_private.live_need(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'rider', not met and 'delivery_rider' in (select r.role from kyc_private.ready_roles(p_user) r(role))
      and kyc_private.role_complete(p_user, 'delivery_rider'),
    'doubtful', not met and not (kyc_private.live_step(selfie, 'closer') and kyc_private.live_step(selfie, 'turn')
      and exists (select 1 from kyc_private.face_checks f where f.selfie_doc = x.selfie and kyc_private.colors_seen(f.detail))))
  from (select l.selfie, exists (select 1 from kyc_private.live_checks c where c.doc_id = l.selfie) as met
    from (select (select d.id from kyc_private.latest_evidence(p_user, 'customer') d where d.doc_type = 'selfie') as selfie) l) x
$$;

create or replace function kyc_private.check_table(f kyc_private.face_checks)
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
      'r', case when (d ->> 'face_follows')::boolean then 'pass'
        when kyc_private.asked_staff(f.selfie_doc) then 'staff' else 'fail' end),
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
