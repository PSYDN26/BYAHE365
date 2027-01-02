-- B365-089: the Apple check needs a team id, and that waits for Sherwin's DUNS
-- number (2026-12-30). Until the secret APPLE_TEAM_ID is set, our server marks
-- an iPhone "setup": false, and the phone check holds no iPhone back, also when
-- the phone check is a must. New state: not_set_up.
--
-- Known gap until then: a changed app can say that it is an iPhone. The live
-- steps, the colors and the face score still count for everybody.

create or replace function kyc_private.phone_state(p_check jsonb)
returns text language sql immutable set search_path = '' as $$
  select case
    when d ->> 'real' = 'true' and d ->> 'app' in ('store', 'ours', 'test') then 'ok'
    when d ->> 'os' = 'ios' and d ->> 'setup' = 'false' then 'not_set_up'
    when d ->> 'real' = 'false' then 'not_real'
    when d ->> 'app' = 'other' then 'other_app'
    when d ->> 'real' = 'true' then 'app_unknown'
    when d ->> 'os' = 'web' then 'web'
    when coalesce(d ->> 'os', 'none') = 'none' then 'old_app'
    else 'no_answer' end
  from (select p_check -> 'device' as d) x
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
  if cfg.need_phone and kyc_private.phone_state(p_check) not in ('ok', 'not_set_up') then out := out || 'phone'::text; end if;
  return out;
end;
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
    jsonb_build_object('k', 'phone', 'v', kyc_private.phone_state(d), 'os', d #> '{device,os}', 'app', d #> '{device,app}',
      'why', d #> '{device,why}',
      'r', case when kyc_private.phone_state(d) = 'ok' then 'pass'
        when cfg.need_phone and kyc_private.phone_state(d) <> 'not_set_up' then 'staff' else 'info' end),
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
